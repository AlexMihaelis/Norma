import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Profile? _profile;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final profile = await AppScope.of(context).api.profile();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _loading = false;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me;
    final profile = _profile;

    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Column(
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  color: NormaColors.violetSoft,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFD9D2FF), width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  (me?.displayName ?? '?').trim().isEmpty
                      ? '?'
                      : me!.displayName[0].toUpperCase(),
                  style: const TextStyle(
                    color: NormaColors.violetDark,
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                me?.displayName ?? 'Профиль',
                style: titleStyle(context, size: 24),
              ),
              const SizedBox(height: 4),
              Text(me?.email ?? '', style: mutedStyle(context, size: 13)),
            ],
          ),
          const SizedBox(height: 22),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            )
          else ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'О себе',
                          style: titleStyle(context, size: 17),
                        ),
                      ),
                      if (profile != null && !profile.isFilled)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF352C1C)
                                : const Color(0xFFFFF8EB),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Заполнен не до конца',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _row(context, 'Пол', _sexTitle(profile?.sex)),
                  _row(
                    context,
                    'Дата рождения',
                    profile?.birthDate == null
                        ? '—'
                        : prettyDate(profile!.birthDate!),
                  ),
                  _row(
                    context,
                    'Рост',
                    profile?.heightCm == null
                        ? '—'
                        : '${number0(profile!.heightCm!)} см',
                  ),
                  _row(
                    context,
                    'Активность',
                    _activityTitle(profile?.activity),
                  ),
                  _row(context, 'Цель', _goalTitle(profile?.goal)),
                  _row(
                    context,
                    'Желаемый вес',
                    profile?.targetWeightKg == null
                        ? '—'
                        : '${number1(profile!.targetWeightKg!)} кг',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Настройки', style: titleStyle(context, size: 17)),
                  const SizedBox(height: 4),
                  Text('Тема приложения', style: mutedStyle(context, size: 12)),
                  const SizedBox(height: 10),
                  SegmentedButton<AppThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: AppThemeMode.system,
                        label: Text('Система'),
                      ),
                      ButtonSegment(
                        value: AppThemeMode.light,
                        label: Text('Светлая'),
                      ),
                      ButtonSegment(
                        value: AppThemeMode.dark,
                        label: Text('Тёмная'),
                      ),
                    ],
                    selected: {app.themeMode},
                    onSelectionChanged: (value) =>
                        app.setThemeMode(value.first),
                    showSelectedIcon: false,
                    expandedInsets: EdgeInsets.zero,
                    style: ButtonStyle(
                      textStyle: WidgetStateProperty.all(
                        const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Часовой пояс: ${DateTime.now().timeZoneName}',
                    style: mutedStyle(context, size: 12),
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: _logout,
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Выйти из аккаунта'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Выйти?'),
        content: const Text('Токен на этом устройстве будет удален.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    await AppScope.of(context).logout();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Widget _row(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(label, style: mutedStyle(context, size: 13))),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  String _sexTitle(String? value) => switch (value) {
    'Female' => 'Женский',
    'Male' => 'Мужской',
    _ => '—',
  };

  String _activityTitle(String? value) => switch (value) {
    'Sedentary' => 'Сидячий',
    'Light' => 'Лёгкий',
    'Moderate' => 'Средний',
    'Active' => 'Активный',
    'VeryActive' => 'Очень активный',
    _ => '—',
  };

  String _goalTitle(String? value) => switch (value) {
    'Lose' => 'Похудение',
    'Maintain' => 'Поддержание',
    'Gain' => 'Набор',
    _ => '—',
  };
}
