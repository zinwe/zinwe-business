import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zinwe_core/zinwe_core.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

import '../owner/owner_account.dart';
import '../ui/parts.dart';

/// The five tabs' first content (MB23). Each tab's real screen is a later
/// requirement; until then a tab says what it will hold.

const List<String> _days = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Wednesday, 23 December".
String dayLine(DateTime local) =>
    '${_days[local.weekday - 1]}, ${local.day} ${_months[local.month - 1]}';

/// "Good morning" before noon, "Good afternoon" until 5 PM, then evening.
String greeting(DateTime local) => local.hour < 12
    ? 'Good morning'
    : local.hour < 17
    ? 'Good afternoon'
    : 'Good evening';

/// Home: Team today (MB24 fills it).
class HomeTab extends ConsumerWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)().toLocal();
    final name = ref.watch(ownerAccountProvider).account?.firstName;
    return BizPage(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(dayLine(now), style: ZinweType.small.copyWith(fontSize: 13)),
            const SizedBox(height: 2),
            Text(
              name == null || name.isEmpty
                  ? greeting(now)
                  : '${greeting(now)}, $name',
              style: ZinweType.phoneTitle.copyWith(fontSize: 22),
            ),
          ],
        ),
        const ComingCard(
          icon: Icons.groups_outlined,
          title: 'Team today',
          message:
              'Who is working, on a break or away, and what needs you, '
              'arrives in the next build.',
        ),
      ],
    );
  }
}

class TeamTab extends StatelessWidget {
  const TeamTab({super.key});

  @override
  Widget build(BuildContext context) => const BizPage(
    children: [
      ComingCard(
        icon: Icons.group_outlined,
        title: 'Your team',
        message:
            'Everyone in your company and their day arrive in the next '
            'build.',
      ),
    ],
  );
}

class ChatTab extends StatelessWidget {
  const ChatTab({super.key});

  @override
  Widget build(BuildContext context) => const BizPage(
    children: [
      ComingCard(
        icon: Icons.chat_bubble_outline,
        title: 'Chats',
        message:
            'Your chats and groups with the team arrive in the next '
            'build.',
      ),
    ],
  );
}

class TasksTab extends StatelessWidget {
  const TasksTab({super.key});

  @override
  Widget build(BuildContext context) => const BizPage(
    children: [
      ComingCard(
        icon: Icons.task_alt,
        title: 'Tasks',
        message: 'Tasks you gave and their progress arrive in the next build.',
      ),
    ],
  );
}

/// A bordered card naming what a screen will hold.
class ComingCard extends StatelessWidget {
  const ComingCard({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: ZinweColors.surface,
      border: Border.all(color: ZinweColors.line),
      borderRadius: BorderRadius.circular(ZinweRadii.sheet),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: ZinweColors.surface2,
              borderRadius: BorderRadius.circular(ZinweRadii.button),
            ),
            child: Icon(icon, size: 20, color: ZinweColors.ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ZinweType.body.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ZinweColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(message, style: ZinweType.small.copyWith(fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// A page above the tabs (Back in the top bar) that a later requirement
/// fills: Requests (MB25), Assign a task (MB27), New chat (MB26).
class ComingPage extends StatelessWidget {
  const ComingPage({
    required this.title,
    required this.icon,
    required this.message,
    super.key,
  });

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ZinweColors.surface,
    appBar: BizTopBar(title: title, leading: const BizBackButton()),
    body: BizPage(
      children: [ComingCard(icon: icon, title: title, message: message)],
    ),
  );
}
