import 'package:zinwe_core/zinwe_core.dart';

/// Where a tapped notification opens in Zinwe Business (specs/v20.md §3.2).
///
/// Only Team today (Home) is built so far, so every target opens it. A3
/// adds the screens and their rows here: ChatThreadTarget and
/// AdminChatTarget (MB26), TaskTarget and TasksTodayTarget = Day board
/// (MB27), ApprovalsTarget (MB25), MemberDayTarget (MB28), AlertsTarget =
/// the `/app/alerts` web view (MB29). Nothing from push data is ever opened
/// as a URL.
String pushLocation(PushTarget target) => switch (target) {
  _ => ZinweRoutes.home,
};
