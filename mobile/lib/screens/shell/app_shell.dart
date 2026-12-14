import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../diary/diary_tab.dart';
import '../home/home_tab.dart';
import '../menu/menu_tab.dart';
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
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _AvatarButton(
              name: app.me?.displayName ?? '',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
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

class _AvatarButton extends StatelessWidget {
  const _AvatarButton({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: NormaColors.violetSoft,
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFD9D2FF)),
        ),
        alignment: Alignment.center,
        child: Text(
          letter,
          style: const TextStyle(
            color: NormaColors.violetDark,
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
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
