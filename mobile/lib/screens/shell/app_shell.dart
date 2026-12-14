import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../widgets/app_avatar.dart';
import '../diary/diary_tab.dart';
import '../home/home_tab.dart';
import '../menu/menu_tab.dart';
import '../profile/profile_form_screen.dart';
import '../profile/profile_screen.dart';
import '../progress/progress_tab.dart';
import '../recipes/recipes_tab.dart';
import '../stats/stats_tab.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _tabs = [
    ('Главная', Icons.home_rounded),
    ('Питание', Icons.restaurant_rounded),
    ('Меню', Icons.restaurant_menu_rounded),
    ('Рецепты', Icons.menu_book_rounded),
    ('Статистика', Icons.insights_rounded),
    ('Прогресс', Icons.monitor_weight_rounded),
  ];

  Future<void> _showNotifications() async {
    final app = AppScope.of(context);
    final action = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'Уведомления',
                  style: titleStyle(context, size: 19),
                ),
              ),
              if (app.profileIncomplete)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: NormaColors.violetSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.person_outline_rounded,
                      color: NormaColors.violet,
                    ),
                  ),
                  title: const Text('Профиль заполнен не до конца'),
                  subtitle: const Text(
                    'Пол, дата рождения, рост, активность и цель нужны для нормы.',
                  ),
                  trailing: TextButton(
                    onPressed: () => Navigator.pop(sheetContext, 1),
                    child: const Text('Заполнить'),
                  ),
                ),
              if (!app.hasWeight)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8EFFD),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.monitor_weight_outlined,
                      color: NormaColors.water,
                    ),
                  ),
                  title: const Text('Нет замера веса'),
                  subtitle: const Text(
                    'Запиши вес, чтобы посчитать норму калорий.',
                  ),
                  trailing: TextButton(
                    onPressed: () => Navigator.pop(sheetContext, 2),
                    child: const Text('Записать'),
                  ),
                ),
              if (!app.profileIncomplete && app.hasWeight)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Пока всё в порядке: профиль заполнен, вес записан.',
                    style: mutedStyle(context),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (!mounted) return;

    if (action == 1) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ProfileFormScreen()),
      );
      if (mounted) await app.refreshStatus();
    } else if (action == 2) {
      setState(() => _index = 5);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final title = switch (_index) {
      5 => 'Мой прогресс',
      _ => _tabs[_index].$1,
    };

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [NormaColors.violet, NormaColors.leaf],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: const Text(
                'N',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _showNotifications,
            tooltip: 'Уведомления',
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_none_rounded),
                if (app.profileIncomplete || !app.hasWeight)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE25555),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ProfileScreen(),
                  ),
                );
                if (mounted) await app.refreshStatus();
              },
              child: AppAvatar(
                name: app.me?.displayName ?? '',
                dataUrl: app.me?.avatarDataUrl,
                size: 40,
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const [
          HomeTab(),
          DiaryTab(),
          MenuTab(),
          RecipesTab(),
          StatsTab(),
          ProgressTab(),
        ],
      ),
      bottomNavigationBar: _BottomBar(
        index: _index,
        onChanged: (value) => setState(() => _index = value),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final muted = dark ? const Color(0xFFA6A1BF) : const Color(0xFF6B6B85);

    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1F1C2B) : Colors.white,
        border: Border(
          top: BorderSide(
            color: dark ? const Color(0xFF2F2B45) : const Color(0xFFEDE9F9),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              for (var i = 0; i < _AppShellTabs.labels.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onChanged(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _AppShellTabs.icons[i],
                          size: 22,
                          color: i == index ? primary : muted,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _AppShellTabs.labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: i == index
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i == index ? primary : muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppShellTabs {
  static const labels = [
    'Главная',
    'Питание',
    'Меню',
    'Рецепты',
    'Статистика',
    'Прогресс',
  ];
  static const icons = [
    Icons.home_rounded,
    Icons.restaurant_rounded,
    Icons.restaurant_menu_rounded,
    Icons.menu_book_rounded,
    Icons.insights_rounded,
    Icons.monitor_weight_rounded,
  ];
}
