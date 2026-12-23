import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_business/src/app.dart';
import 'package:zinwe_business/src/lock/app_lock.dart';
import 'package:zinwe_business/src/platform/device_auth.dart';
import 'package:zinwe_business/src/platform/outside.dart';
import 'package:zinwe_business/src/platform/web_data.dart';
import 'package:zinwe_core/testing.dart';
import 'package:zinwe_core/zinwe_core.dart';

final testEnvironment = AppEnvironment.resolve(
  kind: AppKind.business,
  flavorName: 'dev',
  appVersion: '0.1.0',
  buildNumber: '1',
);

/// Answers by `METHOD /path`, in order; anything unscripted gets [fallback]
/// (404 unless set).
final class ScriptAdapter implements HttpClientAdapter {
  final Map<String, List<(int, Object?)>> _answers = {};
  final List<RequestOptions> requests = [];

  /// Answers for unscripted calls, by `METHOD /path` (kept, not used up).
  final Map<String, (int, Object?)> always = {};

  /// The next `METHOD /path` call waits for this before it is answered.
  final Map<String, Completer<void>> holds = {};

  /// Holds the next `METHOD /path` call until the returned completer.
  Completer<void> hold(String method, String path) =>
      holds['$method $path'] = Completer<void>();

  void on(String method, String path, int status, [Object? json]) =>
      _answers.putIfAbsent('$method $path', () => []).add((status, json));

  List<RequestOptions> sent(String method, String path) =>
      requests.where((r) => r.method == method && r.path == path).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final key = '${options.method} ${options.path}';
    final held = holds.remove(key);
    if (held != null) await held.future;
    final queue = _answers[key];
    final (status, json) = queue != null && queue.isNotEmpty
        ? queue.removeAt(0)
        : always[key] ?? (404, {'detail': 'Not found.'});
    if (status == -1) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    return ResponseBody.fromString(
      json == null ? '' : jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> bodyOf(RequestOptions o) =>
    (o.data is String ? jsonDecode(o.data as String) : o.data)
        as Map<String, Object?>;

final class FakeDeviceDetails implements DeviceDetailsReader {
  const FakeDeviceDetails();

  @override
  Future<DeviceDetails> read() async =>
      const DeviceDetails(deviceName: 'Pixel 8', osVersion: 'Android 15');
}

final class FakeOpener implements LinkOpener {
  final List<Uri> opened = [];

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return true;
  }
}

final class FakeDeviceAuth implements DeviceAuth {
  bool isAvailable = true;
  final List<DeviceAuthResult> answers = [];
  final List<String> asked = [];

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<DeviceAuthResult> check(String reason) async {
    asked.add(reason);
    return answers.isEmpty ? DeviceAuthResult.passed : answers.removeAt(0);
  }
}

final class FakeWiper implements WebDataWiper {
  int wipes = 0;
  bool fail = false;

  /// The wipe never finishes (the app is killed during it).
  bool hang = false;

  @override
  Future<void> wipe() async {
    wipes++;
    if (hang) await Completer<void>().future;
    if (fail) throw StateError('no web view');
  }
}

/// A key store whose reads of some keys throw or never answer (a blocked or
/// stuck Keystore); everything else goes to [inner].
final class FlakyStore implements KeyValueStore {
  FlakyStore(this.inner);

  final KeyValueStore inner;
  final Set<String> throwOn = {};
  final Set<String> hangOn = {};

  @override
  Future<String?> read(String key) async {
    if (throwOn.contains(key)) throw StateError('keystore blocked');
    if (hangOn.contains(key)) await Completer<void>().future;
    return inner.read(key);
  }

  @override
  Future<void> write(String key, String value) => inner.write(key, value);

  @override
  Future<void> delete(String key) => inner.delete(key);
}

/// The owner as `/api/auth/login/`, `/api/auth/me/` and the terms route
/// answer (`UserSerializer`).
Map<String, Object?> userJson({
  bool needsTerms = false,
  String? acceptedVersion = '2026-10-01',
  String? company = 'Kitecrest Digital',
}) => {
  'id': 12,
  'email': 'asha@kitecrest.in',
  'full_name': 'Asha Verma',
  'terms': {
    'version': acceptedVersion,
    'accepted_at': acceptedVersion == null ? null : '2026-10-01T10:00:00Z',
    'current_version': '2026-12-01',
    'needs_acceptance': needsTerms,
  },
  if (company != null) 'company': {'id': 3, 'name': company},
};

/// The `AuthResponse` of password and code sign-in.
Map<String, Object?> authJson({bool needsTerms = false}) => {
  'token': 'owner-new',
  'user': userJson(needsTerms: needsTerms),
  'onboarding': {'completed': true},
};

/// The owner's push settings (core §5.1, with V10 `quiet.ring`).
Map<String, Object?> pushSettingsJson({
  bool approval = true,
  List<String>? ring,
  String mode = 'work_hours',
  bool enabled = true,
}) => {
  'enabled': enabled,
  'kinds': {'chat': true, 'task': true, 'approval': approval, 'alert': true},
  'quiet': {'mode': mode, 'start': null, 'end': null, 'ring': ?ring},
  'preview': true,
};

/// Everything a widget test needs to drive the app offline.
final class Rig {
  Rig({String? token, this.kv})
    : tokens = MemoryTokenStore(token),
      server = FakeLiveServer(subject: 'o12');

  final MemoryTokenStore tokens;
  final ScriptAdapter adapter = ScriptAdapter()
    ..always['PUT /api/push/device/'] = (200, {'id': 5})
    ..always['DELETE /api/push/device/'] = (204, null)
    ..always['GET /api/auth/me/'] = (200, userJson());
  final FakeLiveServer server;
  final FakeOpener opener = FakeOpener();
  final FakeDeviceAuth auth = FakeDeviceAuth();
  final FakeWiper wiper = FakeWiper();
  FakePushMessaging push = FakePushMessaging();
  final FakeNotifyBridge notify = FakeNotifyBridge();
  MemoryKeyValueStore? kv;
  DateTime now = DateTime(2026, 12, 23, 9, 30);

  /// The monotonic clock (time since the app started), moved by tests.
  Duration uptime = Duration.zero;

  /// Set to make some reads fail; wraps [store].
  FlakyStore? flaky;

  MemoryKeyValueStore get store => kv ??= MemoryKeyValueStore();

  Future<void> pump(WidgetTester tester, {bool settle = true}) async {
    final env = testEnvironment;
    final http = ZinweHttp(
      baseUrl: env.apiBaseUrl,
      identity: env.identity,
      scheme: env.kind.authScheme,
      readToken: tokens.read,
      retryPolicy: RetryPolicy.none,
      adapter: adapter,
    );
    addTearDown(http.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvironmentProvider.overrideWithValue(env),
          tokenStoreProvider.overrideWithValue(tokens),
          zinweHttpProvider.overrideWithValue(http),
          keyValueStoreProvider.overrideWithValue(flaky ?? store),
          storeKeeperProvider.overrideWithValue(memoryStoreKeeper(store)),
          networkChangesProvider.overrideWithValue(const Stream.empty()),
          deviceDetailsReaderProvider.overrideWithValue(
            const FakeDeviceDetails(),
          ),
          liveDepsProvider.overrideWithValue(server.deps()),
          clockProvider.overrideWithValue(() => now),
          monotonicClockProvider.overrideWithValue(() => uptime),
          linkOpenerProvider.overrideWithValue(opener),
          deviceAuthProvider.overrideWithValue(auth),
          webDataWiperProvider.overrideWithValue(wiper),
          pushMessagingProvider.overrideWithValue(push),
          notifyBridgeProvider.overrideWithValue(notify),
          notifyDispatcherHandleProvider.overrideWithValue(null),
        ],
        child: const ZinweBusinessApp(),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }
}

/// Taps the widget with [text] (scrolled into view first) and settles.
Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}
