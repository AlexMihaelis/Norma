import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import 'body_measurements_screen.dart';
import '../../widgets/app_avatar.dart';
import 'profile_form_screen.dart';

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
      appBar: AppBar(
        title: const Text('Профиль'),
        actions: [
          IconButton(
            onPressed: _edit,
            tooltip: 'Редактировать',
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Column(
            children: [
              GestureDetector(
                onTap: _openAvatarOptions,
                child: AppAvatar(
                  name: me?.displayName ?? '?',
                  dataUrl: me?.avatarDataUrl,
                  size: 92,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                me?.displayName ?? 'Профиль',
                style: titleStyle(context, size: 24),
              ),
              const SizedBox(height: 4),
              Text(me?.email ?? '', style: mutedStyle(context, size: 13)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _openAvatarOptions,
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: Text(
                      me?.avatarDataUrl == null
                          ? 'Добавить фото'
                          : 'Изменить фото',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _edit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Редактировать'),
                  ),
                ],
              ),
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
                    onPressed: _openBodyMeasurements,
                    icon: const Icon(Icons.straighten_rounded),
                    label: const Text('Обхваты'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _exportData,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Скачать данные'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _deleteAccount,
                    icon: const Icon(Icons.delete_forever_rounded, size: 18),
                    label: const Text('Удалить аккаунт'),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      minimumSize: const Size.fromHeight(40),
                    ),
                  ),
                  const SizedBox(height: 10),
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

  Future<void> _edit() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ProfileFormScreen()));
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    await AppScope.of(context).refreshStatus();
  }

  Future<void> _openAvatarOptions() async {
    final app = AppScope.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(
                  app.me?.avatarDataUrl == null
                      ? 'Выбрать фото'
                      : 'Изменить фото',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _chooseAvatar();
                },
              ),
              if (app.me?.avatarDataUrl != null)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    'Удалить фото',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _removeAvatar();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseAvatar() async {
    final app = AppScope.of(context);
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 82,
    );
    if (file == null || !mounted) return;

    final bytes = await file.readAsBytes();
    final name = file.name.toLowerCase();
    final mime = name.endsWith('.png') ? 'image/png' : 'image/jpeg';
    final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';

    try {
      await app.api.uploadAvatar(dataUrl);
      await app.reloadMe();
      await app.refreshStatus();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _removeAvatar() async {
    try {
      final app = AppScope.of(context);
      await app.api.removeAvatar();
      await app.reloadMe();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _openBodyMeasurements() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const BodyMeasurementsScreen()),
    );
  }

  /// Выгрузка: сервер отдает один JSON, в мобильном кладем его в буфер обмена -
  /// так данные можно сохранить в заметки или отправить себе.
  Future<void> _exportData() async {
    try {
      final json = await AppScope.of(context).api.exportData();
      await Clipboard.setData(ClipboardData(text: json));

      if (!mounted) return;
      final size = (json.length / 1024).round();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Данные скопированы в буфер (~$size КБ)')),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  /// Удаление аккаунта: подтверждение словом УДАЛИТЬ, как в вебе.
  Future<void> _deleteAccount() async {
    final controller = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить аккаунт?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Профиль, дневник, вес, меню и рецепты удалятся без возможности '
              'восстановления. Напиши УДАЛИТЬ, чтобы подтвердить.',
              style: mutedStyle(context, size: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'УДАЛИТЬ'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(
              dialogContext,
              controller.text.trim().toUpperCase() == 'УДАЛИТЬ',
            ),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final app = AppScope.of(context);
      await app.api.deleteAccount();
      await app.logout();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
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
