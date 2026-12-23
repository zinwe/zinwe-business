import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import '../routes.dart';
import '../ui/parts.dart';

/// One bottom-bar tab (MB23): its label and icon on the bar, its title in
/// the top bar.
@immutable
final class BizTab {
  const BizTab({
    required this.label,
    required this.title,
    required this.icon,
    required this.path,
  });

  final String label;
  final String title;
  final IconData icon;
  final String path;
}

/// Home · Team · Chat · Tasks · More, in the boards' order.
const List<BizTab> bizTabs = [
  BizTab(
    label: 'Home',
    title: 'Today',
    icon: Icons.home_outlined,
    path: BizRoutes.home,
  ),
  BizTab(
    label: 'Team',
    title: 'Team',
    icon: Icons.group_outlined,
    path: BizRoutes.team,
  ),
  BizTab(
    label: 'Chat',
    title: 'Chat',
    icon: Icons.chat_bubble_outline,
    path: BizRoutes.chats,
  ),
  BizTab(
    label: 'Tasks',
    title: 'Tasks',
    icon: Icons.task_alt,
    path: BizRoutes.tasks,
  ),
  BizTab(
    label: 'More',
    title: 'More',
    icon: Icons.more_horiz,
    path: BizRoutes.more,
  ),
];

/// The signed-in frame (MB23, every tab board): the 56 px top bar with the
/// mark, the tab title, the bell (→ Requests) and the orange + (→ assign a
/// task; on Chat, a new chat or group), and the 64 px bottom bar.
class BizShell extends StatelessWidget {
  const BizShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final index = shell.currentIndex;
    final tab = bizTabs[index];
    final onChat = tab.path == BizRoutes.chats;
    return Scaffold(
      backgroundColor: ZinweColors.surface,
      appBar: BizTopBar(
        title: tab.title,
        leading: const Padding(
          padding: EdgeInsets.only(left: 8, right: 6),
          child: BusinessMark(),
        ),
        actions: [
          IconButton(
            tooltip: 'Requests',
            onPressed: () => context.push(BizRoutes.approvals),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(ZinweSpacing.touchTarget),
              foregroundColor: ZinweColors.ink,
            ),
            icon: const Icon(Icons.notifications_none, size: 24),
          ),
          _PlusButton(
            label: onChat ? 'New chat or group' : 'Assign a task',
            onPressed: () =>
                context.push(onChat ? BizRoutes.newChat : BizRoutes.newTask),
          ),
        ],
      ),
      body: shell,
      bottomNavigationBar: _BottomBar(
        index: index,
        onTap: (i) => shell.goBranch(i, initialLocation: i == index),
      ),
    );
  }
}

class _PlusButton extends StatelessWidget {
  const _PlusButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: Tooltip(
      message: label,
      child: InkResponse(
        onTap: onPressed,
        radius: 24,
        child: SizedBox.square(
          dimension: ZinweSpacing.touchTarget,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: ZinweColors.accent,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.add, size: 22, color: ZinweColors.ink),
            ),
          ),
        ),
      ),
    ),
  );
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: ZinweColors.surface,
    child: SafeArea(
      top: false,
      child: Container(
        height: 64,
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFEEEEEE))),
        ),
        child: Row(
          children: [
            for (final (i, tab) in bizTabs.indexed)
              Expanded(
                child: _TabButton(
                  tab: tab,
                  active: i == index,
                  onTap: () => onTap(i),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  final BizTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? ZinweColors.accentText : ZinweColors.ink;
    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            if (active)
              Align(
                alignment: Alignment.topCenter,
                child: Container(
                  width: 28,
                  height: 3,
                  decoration: const BoxDecoration(
                    color: ZinweColors.accent,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(3),
                    ),
                  ),
                ),
              ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(tab.icon, size: 22, color: color),
                  const SizedBox(height: 3),
                  Text(
                    tab.label,
                    style: TextStyle(
                      fontFamily: ZinweType.fontFamily,
                      fontSize: 11.5,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: color,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
