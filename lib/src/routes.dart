import 'package:zinwe_core/zinwe_core.dart';

/// The Business app's paths (MB23). The five tabs share the bottom bar;
/// the rest open above it with a Back button.
abstract final class BizRoutes {
  /// Home: Team today (MB24).
  static const String home = ZinweRoutes.home;
  static const String team = '/team';
  static const String chats = '/chats';
  static const String tasks = '/tasks';
  static const String more = '/more';

  /// The bell: break and log-out requests (MB25).
  static const String approvals = '/approvals';

  /// The orange +: assign a task (MB27).
  static const String newTask = '/new-task';

  /// The + on the Chat tab: a new chat or group (MB26).
  static const String newChat = '/new-chat';

  /// MB30.
  static const String settings = '/settings';
}

/// Where a tapped notification opens in Zinwe Business (specs/v20.md §3.2).
///
/// Requests open the Requests page (its list is MB25). The rest open Team
/// today until their screens are built: ChatThreadTarget and
/// AdminChatTarget (MB26), TaskTarget and TasksTodayTarget = Day board
/// (MB27), MemberDayTarget (MB28), AlertsTarget = the `/app/alerts` web
/// view (MB29). Nothing from push data is ever opened as a URL.
String pushLocation(PushTarget target) => switch (target) {
  ApprovalsTarget() => BizRoutes.approvals,
  _ => BizRoutes.home,
};
