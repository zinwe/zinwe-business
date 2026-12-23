import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';

/// The owner's `PushSettings` (core §5.1) with the v2.0 `quiet.ring` list
/// (specs/v20.md V10). Read and written as raw JSON here: zinwe_api's
/// `PushSettings` (core-v0.3.0) has no `ring` yet.
@immutable
final class OwnerPushSettings {
  const OwnerPushSettings({
    this.enabled = true,
    this.chat = true,
    this.task = true,
    this.approval = true,
    this.alert = true,
    this.quietMode = 'off',
    this.quietStart,
    this.quietEnd,
    this.ring = ownerRingDefault,
    this.preview = true,
  });

  factory OwnerPushSettings.fromJson(Object? json) {
    final m = json is Map ? json : const <String, Object?>{};
    final kinds = m['kinds'] is Map
        ? m['kinds']! as Map
        : const <String, Object?>{};
    final quiet = m['quiet'] is Map
        ? m['quiet']! as Map
        : const <String, Object?>{};
    bool flag(Map<Object?, Object?> from, String key, bool fallback) =>
        from[key] is bool ? from[key]! as bool : fallback;
    final rawRing = quiet['ring'];
    return OwnerPushSettings(
      enabled: flag(m, 'enabled', true),
      chat: flag(kinds, 'chat', true),
      task: flag(kinds, 'task', true),
      approval: flag(kinds, 'approval', true),
      alert: flag(kinds, 'alert', true),
      quietMode: quiet['mode'] is String ? quiet['mode']! as String : 'off',
      quietStart: quiet['start'] is String ? quiet['start']! as String : null,
      quietEnd: quiet['end'] is String ? quiet['end']! as String : null,
      // Missing or empty = the owner default (V10: `db_default []` means
      // the actor's default).
      ring: rawRing is List && rawRing.isNotEmpty
          ? {...rawRing.whereType<String>(), 'alert'}
          : ownerRingDefault,
      preview: flag(m, 'preview', true),
    );
  }

  /// False when the server has no Firebase set up.
  final bool enabled;
  final bool chat;
  final bool task;

  /// "Break and log-out requests".
  final bool approval;

  /// "PC alerts".
  final bool alert;

  /// `work_hours`, `custom` or `off`.
  final String quietMode;
  final String? quietStart;
  final String? quietEnd;

  /// Kinds that still ring in quiet hours. `alert` is always there and
  /// read-only for owners (core §5.3).
  final Set<String> ring;
  final bool preview;

  bool get quiet => quietMode != 'off';

  /// "Requests are urgent".
  bool get urgent => ring.contains('approval');
}

/// V10 owner default: critical alerts ring, nothing else.
const Set<String> ownerRingDefault = {'alert'};

/// `GET` / `PATCH /api/push/settings/` for the owner token.
final class OwnerPushSettingsApi {
  const OwnerPushSettingsApi(this._http);

  final ZinweHttp _http;

  static const String _path = '/api/push/settings/';

  Future<OwnerPushSettings> read() async =>
      OwnerPushSettings.fromJson((await _http.get(_path)).data);

  /// Sends only [changes] (a PushSettings fragment).
  Future<OwnerPushSettings> change(Map<String, Object?> changes) async =>
      OwnerPushSettings.fromJson(
        (await _http.patch(_path, body: changes)).data,
      );
}

final ownerPushSettingsApiProvider = Provider<OwnerPushSettingsApi>(
  (ref) => OwnerPushSettingsApi(ref.watch(zinweHttpProvider)),
);

/// What the Settings screen shows for notifications.
@immutable
final class PushSettingsView {
  const PushSettingsView({
    this.settings,
    this.loading = false,
    this.failed = false,
    this.offline = false,
    this.saving = const {},
    this.message,
  });

  final OwnerPushSettings? settings;
  final bool loading;

  /// The first load failed: nothing to show yet.
  final bool failed;
  final bool offline;

  /// Switches whose change is on its way (drawn in their new position).
  final Set<String> saving;

  /// One line after a change that did not go through.
  final String? message;
}

final ownerPushSettingsProvider =
    NotifierProvider<OwnerPushSettingsController, PushSettingsView>(
      OwnerPushSettingsController.new,
    );

/// The notification switches on Settings (MB30). A switch moves at once;
/// changes go to the server one at a time, in order, and a change the
/// server refuses (or drops) moves back with one short line.
class OwnerPushSettingsController extends Notifier<PushSettingsView> {
  /// The last settings the server answered with.
  OwnerPushSettings? _confirmed;

  /// Changes sent but not answered yet, drawn over [_confirmed] in order.
  final Map<String, OwnerPushSettings Function(OwnerPushSettings)> _pending =
      {};

  Future<void> _chain = Future<void>.value();
  int _epoch = 0;

  @override
  PushSettingsView build() {
    ref.listen<AsyncValue<SessionState>>(sessionControllerProvider, (_, next) {
      if (next.value is SessionSignedOut) {
        _epoch++;
        _confirmed = null;
        _pending.clear();
        state = const PushSettingsView();
      }
    });
    return const PushSettingsView();
  }

  OwnerPushSettings _shown(OwnerPushSettings base) =>
      _pending.values.fold(base, (s, apply) => apply(s));

  Future<void> load() async {
    final epoch = _epoch;
    state = PushSettingsView(
      settings: state.settings,
      loading: true,
      saving: {..._pending.keys},
    );
    try {
      final s = await ref.read(ownerPushSettingsApiProvider).read();
      if (!ref.mounted || epoch != _epoch) return;
      _confirmed = s;
      state = PushSettingsView(settings: _shown(s), saving: {..._pending.keys});
    } on ApiError catch (e) {
      if (!ref.mounted || epoch != _epoch) return;
      state = PushSettingsView(
        settings: state.settings,
        failed: state.settings == null,
        offline: e.problem == ApiProblem.offline,
        saving: {..._pending.keys},
      );
    }
  }

  /// One of `chat`, `task`, `approval`, `alert`.
  Future<void> setKind(String kind, bool on) => _change(kind, {
    'kinds': {kind: on},
  }, (s) => _copy(s, kind: kind, on: on));

  /// "Requests are urgent": `approval` joins or leaves `quiet.ring`
  /// (`alert` always stays).
  Future<void> setUrgent(bool on) {
    final ring = {...state.settings?.ring ?? ownerRingDefault, 'alert'};
    on ? ring.add('approval') : ring.remove('approval');
    final list = ring.toList()..sort();
    return _change(
      'urgent',
      {
        'quiet': {'ring': list},
      },
      (s) => _copy(s, ring: ring),
      // A server without V10 drops `ring` without an error: the answer
      // then disagrees with what was asked.
      check: (answer) => answer.urgent == on,
    );
  }

  /// "Quiet after working hours": `work_hours` or `off`.
  Future<void> setQuiet(bool on) {
    final mode = on ? 'work_hours' : 'off';
    return _change('quiet', {
      'quiet': {'mode': mode},
    }, (s) => _copy(s, quietMode: mode));
  }

  /// "Show message text".
  Future<void> setPreview(bool on) =>
      _change('preview', {'preview': on}, (s) => _copy(s, preview: on));

  Future<void> _change(
    String key,
    Map<String, Object?> body,
    OwnerPushSettings Function(OwnerPushSettings s) apply, {
    bool Function(OwnerPushSettings answer)? check,
  }) {
    final shown = state.settings;
    if (shown == null || _pending.containsKey(key)) return Future.value();
    _confirmed ??= shown;
    _pending[key] = apply;
    state = PushSettingsView(
      settings: _shown(_confirmed!),
      saving: {..._pending.keys},
    );
    final epoch = _epoch;
    return _chain = _chain.then((_) => _send(epoch, key, body, check));
  }

  Future<void> _send(
    int epoch,
    String key,
    Map<String, Object?> body,
    bool Function(OwnerPushSettings answer)? check,
  ) async {
    if (epoch != _epoch) return;
    String? message;
    try {
      final answer = await ref.read(ownerPushSettingsApiProvider).change(body);
      if (!ref.mounted || epoch != _epoch) return;
      _confirmed = answer;
      if (!(check?.call(answer) ?? true)) {
        message = 'Zinwe can’t change this yet. Try again later.';
      }
    } on ApiError catch (e) {
      if (!ref.mounted || epoch != _epoch) return;
      message = e.problem == ApiProblem.offline
          ? 'No connection. Your change was not saved.'
          : 'Couldn’t save that. Try again in a minute.';
    }
    _pending.remove(key);
    final confirmed = _confirmed;
    if (confirmed == null) return;
    state = PushSettingsView(
      settings: _shown(confirmed),
      saving: {..._pending.keys},
      message: message,
    );
  }

  static OwnerPushSettings _copy(
    OwnerPushSettings s, {
    String? kind,
    bool? on,
    Set<String>? ring,
    String? quietMode,
    bool? preview,
  }) => OwnerPushSettings(
    enabled: s.enabled,
    chat: kind == 'chat' ? on! : s.chat,
    task: kind == 'task' ? on! : s.task,
    approval: kind == 'approval' ? on! : s.approval,
    alert: kind == 'alert' ? on! : s.alert,
    quietMode: quietMode ?? s.quietMode,
    quietStart: s.quietStart,
    quietEnd: s.quietEnd,
    ring: ring ?? s.ring,
    preview: preview ?? s.preview,
  );
}
