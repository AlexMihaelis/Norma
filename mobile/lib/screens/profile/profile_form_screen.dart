import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../widgets/app_avatar.dart';

/// Знакомство после регистрации и редактирование профиля: три шага, но одни
/// и те же поля, поэтому форма общая.
class ProfileFormScreen extends StatefulWidget {
  const ProfileFormScreen({super.key, this.onboarding = false});

  final bool onboarding;

  @override
  State<ProfileFormScreen> createState() => _ProfileFormScreenState();
}

class _ProfileFormScreenState extends State<ProfileFormScreen> {
  final _page = PageController();
  final _nickname = TextEditingController();
  final _height = TextEditingController();
  final _targetWeight = TextEditingController();
  final _kgPerWeek = TextEditingController();
  final _currentWeight = TextEditingController();

  int _step = 0;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _avatarDataUrl;
  DateTime? _birthDate;
  int? _birthDay;
  int? _birthMonth;
  int? _birthYear;
  String _sex = 'Female';
  String _activity = 'Sedentary';
  String _goal = 'Maintain';

  static const _months = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _page.dispose();
    _nickname.dispose();
    _height.dispose();
    _targetWeight.dispose();
    _kgPerWeek.dispose();
    _currentWeight.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final app = AppScope.of(context);
    try {
      final profile = await app.api.profile();
      final weights = await app.api.weights();

      _nickname.text = app.me?.nickname ?? '';
      _avatarDataUrl = app.me?.avatarDataUrl;

      if (profile != null) {
        _sex = profile.sex ?? 'Female';
        _activity = profile.activity ?? 'Sedentary';
        _goal = profile.goal ?? 'Maintain';
        _birthDate = profile.birthDate == null
            ? null
            : parseIsoDate(profile.birthDate!);
        _birthDay = _birthDate?.day;
        _birthMonth = _birthDate?.month;
        _birthYear = _birthDate?.year;
        _height.text = _textNumber(profile.heightCm);
        _targetWeight.text = _textNumber(profile.targetWeightKg);
        _kgPerWeek.text = _textNumber(profile.kgPerWeek);
      }

      if (widget.onboarding && _kgPerWeek.text.isEmpty) {
        _kgPerWeek.text = '0,25';
      }

      if (weights.items.isNotEmpty) {
        _currentWeight.text = _textNumber(weights.items.first.kg);
      }

      if (!mounted) return;
      setState(() => _loading = false);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  String _textNumber(double? value) {
    if (value == null) return '';
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  double? _parse(TextEditingController controller) {
    final raw = controller.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return null;
    return double.tryParse(raw);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.onboarding ? 'Знакомство' : 'Редактировать профиль'),
        actions: [
          if (widget.onboarding)
            TextButton(
              onPressed: _busy ? null : () => app.finishOnboarding(),
              child: const Text('Пропустить'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        Expanded(
                          child: Container(
                            height: 5,
                            decoration: BoxDecoration(
                              color: i <= _step
                                  ? NormaColors.violet
                                  : const Color(0xFFE8E4F5),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        if (i < 2) const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _page,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [_stepIntro(), _stepBody(), _stepGoal()],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Row(
                      children: [
                        if (_step > 0)
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _busy ? null : () => _go(_step - 1),
                              child: const Text('Назад'),
                            ),
                          ),
                        if (_step > 0) const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _busy
                                ? null
                                : (_step == 2 ? _save : () => _go(_step + 1)),
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _step == 2
                                        ? (widget.onboarding
                                              ? 'Готово'
                                              : 'Сохранить')
                                        : 'Далее',
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _stepIntro() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Text('Давай познакомимся', style: titleStyle(context, size: 24)),
        const SizedBox(height: 6),
        Text(
          widget.onboarding
              ? 'Можно заполнить сейчас или пропустить и вернуться позже в профиле.'
              : 'Ник и фото видны в шапке и профиле.',
          style: mutedStyle(context, size: 13),
        ),
        const SizedBox(height: 24),
        Center(
          child: GestureDetector(
            onTap: _pickAvatar,
            child: Stack(
              children: [
                AppAvatar(
                  name: _nickname.text.isEmpty ? 'N' : _nickname.text,
                  dataUrl: _avatarDataUrl,
                  size: 96,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: NormaColors.violet,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(
                      Icons.photo_camera_outlined,
                      color: Colors.white,
                      size: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _pickAvatar,
            child: Text(
              _avatarDataUrl == null ? 'Добавить фото' : 'Изменить фото',
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nickname,
          textInputAction: TextInputAction.done,
          maxLength: 50,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Ник',
            hintText: 'Как к тебе обращаться',
          ),
        ),
      ],
    );
  }

  Widget _stepBody() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Text('Немного о тебе', style: titleStyle(context, size: 24)),
        const SizedBox(height: 16),
        Text(
          'Пол',
          style: mutedStyle(context, size: 12, weight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Female', label: Text('Женский')),
            ButtonSegment(value: 'Male', label: Text('Мужской')),
          ],
          selected: {_sex},
          onSelectionChanged: (value) => setState(() => _sex = value.first),
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
        ),
        const SizedBox(height: 16),
        Text(
          'Дата рождения',
          style: mutedStyle(context, size: 12, weight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 1,
              child: DropdownButtonFormField<int>(
                key: ValueKey('birth-day-${_daysInMonth()}-${_birthDay ?? 0}'),
                initialValue: _birthDay,
                isExpanded: true,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'День',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 14,
                  ),
                ),
                items: [
                  for (var day = 1; day <= _daysInMonth(); day++)
                    DropdownMenuItem(value: day, child: Text('$day')),
                ],
                onChanged: (value) {
                  setState(() {
                    _birthDay = value;
                    _applyBirthDate();
                  });
                },
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<int>(
                key: ValueKey('birth-month-${_birthMonth ?? 0}'),
                initialValue: _birthMonth,
                isExpanded: true,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Месяц',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 14,
                  ),
                ),
                items: [
                  for (var month = 1; month <= 12; month++)
                    DropdownMenuItem(
                      value: month,
                      child: Text(_months[month - 1]),
                    ),
                ],
                onChanged: (value) {
                  setState(() {
                    _birthMonth = value;
                    _applyBirthDate();
                  });
                },
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 1,
              child: DropdownButtonFormField<int>(
                key: ValueKey('birth-year-${_birthYear ?? 0}'),
                initialValue: _birthYear,
                isExpanded: true,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Год',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 14,
                  ),
                ),
                items: [
                  for (var year = DateTime.now().year; year >= 1900; year--)
                    DropdownMenuItem(value: year, child: Text('$year')),
                ],
                onChanged: (value) {
                  setState(() {
                    _birthYear = value;
                    _applyBirthDate();
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _height,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Рост, см',
            hintText: '170',
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _activity,
          decoration: const InputDecoration(labelText: 'Активность'),
          items: const [
            DropdownMenuItem(
              value: 'Sedentary',
              child: Text('Сидячий образ жизни'),
            ),
            DropdownMenuItem(value: 'Light', child: Text('Лёгкая активность')),
            DropdownMenuItem(
              value: 'Moderate',
              child: Text('Средняя активность'),
            ),
            DropdownMenuItem(value: 'Active', child: Text('Активный')),
            DropdownMenuItem(
              value: 'VeryActive',
              child: Text('Очень активный'),
            ),
          ],
          onChanged: (value) =>
              setState(() => _activity = value ?? 'Sedentary'),
        ),
      ],
    );
  }

  Widget _stepGoal() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Text('Какая цель?', style: titleStyle(context, size: 24)),
        const SizedBox(height: 16),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Lose', label: Text('Похудение')),
            ButtonSegment(value: 'Maintain', label: Text('Поддержание')),
            ButtonSegment(value: 'Gain', label: Text('Набор')),
          ],
          selected: {_goal},
          onSelectionChanged: (value) => setState(() => _goal = value.first),
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _targetWeight,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Желаемый вес, кг',
            hintText: '62,5',
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            IconButton(
              onPressed: (_parse(_kgPerWeek) ?? 0) <= 0
                  ? null
                  : () => _changePace(-1),
              icon: const Icon(Icons.remove_circle_outline_rounded),
              tooltip: 'Меньше на 0,05',
            ),
            Expanded(
              child: TextField(
                controller: _kgPerWeek,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textAlign: TextAlign.center,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Темп, кг в неделю',
                  hintText: '0,25',
                  suffixText: 'кг/нед',
                ),
              ),
            ),
            IconButton(
              onPressed: (_parse(_kgPerWeek) ?? 0) >= 1.5
                  ? null
                  : () => _changePace(1),
              icon: const Icon(Icons.add_circle_outline_rounded),
              tooltip: 'Больше на 0,05',
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _currentWeight,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Текущий вес, кг',
            hintText: '65',
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Текущий вес запишется отдельным замером на сегодня. Его можно пропустить и добавить позже в «Прогрессе».',
          style: mutedStyle(context, size: 12),
        ),
      ],
    );
  }

  void _go(int step) {
    // Проверяем тот шаг, с которого уходим: поля даты рождения и роста
    // находятся на шаге 1, поэтому проверять их на шаге 0 нельзя.
    if (_step == 1 && step == 2) {
      final height = _parse(_height);
      if (_birthDate == null ||
          height == null ||
          height < 100 ||
          height > 250) {
        setState(() => _error = 'Укажи дату рождения и рост от 100 до 250 см');
        return;
      }
    }

    setState(() {
      _error = null;
      _step = step;
    });
    _page.animateToPage(
      step,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  int _daysInMonth() {
    final year = _birthYear ?? DateTime.now().year;
    final month = _birthMonth ?? 1;
    return DateTime(year, month + 1, 0).day;
  }

  void _applyBirthDate() {
    if (_birthDay == null || _birthMonth == null || _birthYear == null) {
      _birthDate = null;
      return;
    }

    final maxDay = DateTime(_birthYear!, _birthMonth! + 1, 0).day;
    if (_birthDay! > maxDay) {
      _birthDay = maxDay;
    }

    _birthDate = DateTime(_birthYear!, _birthMonth!, _birthDay!);
  }

  void _changePace(int direction) {
    final current = _parse(_kgPerWeek) ?? 0;
    final next = (current + direction * 0.05).clamp(0.0, 1.5);
    final rounded = (next * 20).round() / 20;
    _kgPerWeek.text = rounded.toStringAsFixed(2).replaceAll('.', ',');
    setState(() {});
  }

  Future<void> _pickAvatar() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 82,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final name = file.name.toLowerCase();
    final mime = name.endsWith('.png') ? 'image/png' : 'image/jpeg';
    if (!mounted) return;
    setState(() => _avatarDataUrl = 'data:$mime;base64,${base64Encode(bytes)}');
  }

  Future<void> _save() async {
    final app = AppScope.of(context);
    final height = _parse(_height);
    final targetWeight = _parse(_targetWeight);
    final kgPerWeek = _parse(_kgPerWeek);
    final weight = _parse(_currentWeight);
    final target = targetWeight;

    if (_birthDate == null) {
      setState(() => _error = 'Укажи дату рождения');
      return;
    }

    if (height == null || height < 100 || height > 250) {
      setState(() => _error = 'Рост должен быть от 100 до 250 см');
      return;
    }

    if (target != null && (target < 20 || target > 500)) {
      setState(() => _error = 'Желаемый вес должен быть от 20 до 500 кг');
      return;
    }

    if (kgPerWeek != null && (kgPerWeek < 0 || kgPerWeek > 1.5)) {
      setState(() => _error = 'Темп должен быть от 0 до 1,5 кг в неделю');
      return;
    }

    if (weight != null && (weight < 20 || weight > 400)) {
      setState(() => _error = 'Текущий вес должен быть от 20 до 400 кг');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final nickname = _nickname.text.trim();
      if (nickname.isNotEmpty && nickname != app.me?.nickname) {
        await app.api.updateNickname(nickname);
      }

      if (_avatarDataUrl != null && _avatarDataUrl != app.me?.avatarDataUrl) {
        await app.api.uploadAvatar(_avatarDataUrl!);
      }

      await app.api.saveProfile(
        sex: _sex,
        birthDate: _birthDate == null ? null : isoDate(_birthDate!),
        heightCm: height,
        activity: _activity,
        goal: _goal,
        targetWeightKg: target,
        kgPerWeek: kgPerWeek,
      );

      if (weight != null) {
        await app.api.addWeight(weight, todayIso());
      }

      await app.reloadMe();
      await app.refreshStatus();

      if (!mounted) return;

      if (widget.onboarding) {
        app.finishOnboarding();
      } else {
        Navigator.of(context).pop();
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не получилось сохранить: $error';
      });
    }
  }
}
