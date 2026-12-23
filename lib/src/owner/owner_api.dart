import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_core/zinwe_core.dart';

/// The owner's Terms state (`User.terms`, zinwe-backend
/// `z_auth/serializers.py` UserSerializer).
@immutable
final class OwnerTerms {
  const OwnerTerms({
    this.version,
    this.currentVersion,
    this.needsAcceptance = false,
  });

  factory OwnerTerms.fromJson(Object? json) {
    final m = json is Map ? json : const <String, Object?>{};
    return OwnerTerms(
      version: _string(m['version']),
      currentVersion: _string(m['current_version']),
      needsAcceptance: m['needs_acceptance'] == true,
    );
  }

  /// The version they accepted; null = never accepted any.
  final String? version;
  final String? currentVersion;

  /// True until they accept [currentVersion].
  final bool needsAcceptance;
}

/// Who is signed in: `GET /api/auth/me/` or the `user` of an AuthResponse.
/// The token itself is never part of it.
@immutable
final class OwnerAccount {
  const OwnerAccount({
    required this.id,
    required this.email,
    this.fullName = '',
    this.companyName,
    this.terms = const OwnerTerms(),
  });

  /// Reads a `User` (AuthResponse `user`) or the whole `me` answer, which
  /// is the `User` plus `company`.
  factory OwnerAccount.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final email = json['email'];
    if (id is! num || email is! String) {
      throw const ResponseFormatError('Not an owner account.');
    }
    final company = json['company'];
    return OwnerAccount(
      id: id.toInt(),
      email: email,
      fullName: _string(json['full_name']) ?? '',
      companyName: company is Map ? _string(company['name']) : null,
      terms: OwnerTerms.fromJson(json['terms']),
    );
  }

  final int id;
  final String email;
  final String fullName;
  final String? companyName;
  final OwnerTerms terms;

  /// "Ananya" from "Ananya Rao"; the email's name part when no name is set.
  String get firstName {
    final name = fullName.trim();
    if (name.isNotEmpty) return name.split(RegExp(r'\s+')).first;
    final at = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : email;
  }

  /// The name the profile card shows.
  String get displayName => fullName.trim().isEmpty ? firstName : fullName;

  OwnerAccount copyWith({String? companyName, OwnerTerms? terms}) =>
      OwnerAccount(
        id: id,
        email: email,
        fullName: fullName,
        companyName: companyName ?? this.companyName,
        terms: terms ?? this.terms,
      );
}

/// A successful owner sign-in: the AuthResponse (`token`, `user`). The
/// token is a credential: never log it.
@immutable
final class OwnerSignedIn {
  const OwnerSignedIn({required this.token, required this.account});

  final String token;
  final OwnerAccount account;
}

/// The owner calls Zinwe Business makes itself (owner `Token`), the same
/// routes as the web dashboard (docs/15-api-reference.md, z_auth/urls.py).
/// Sign-in calls are public and send no token.
final class OwnerApi {
  const OwnerApi(this._http);

  final ZinweHttp _http;

  /// `POST /api/auth/login/`. 400 `non_field_errors` = wrong email or
  /// password; 403 `email_not_verified` / `account_paused`.
  Future<OwnerSignedIn> login(String email, String password) async {
    final res = await _http.post(
      '/api/auth/login/',
      body: {'email': email, 'password': password},
      authenticate: false,
    );
    return _signedIn(res.data);
  }

  /// `POST /api/auth/login/otp/request/`: the same answer for any email.
  /// Returns how long to wait before asking again (`resend_in`, seconds).
  Future<int?> requestCode(String email) async {
    final res = await _http.post(
      '/api/auth/login/otp/request/',
      body: {'email': email},
      authenticate: false,
    );
    final data = res.data;
    final wait = data is Map ? data['resend_in'] : null;
    return wait is num ? wait.toInt() : null;
  }

  /// `POST /api/auth/login/otp/verify/`. 400 `code` = wrong or expired.
  Future<OwnerSignedIn> verifyCode(String email, String code) async {
    final res = await _http.post(
      '/api/auth/login/otp/verify/',
      body: {'email': email, 'code': code},
      authenticate: false,
    );
    return _signedIn(res.data);
  }

  /// `GET /api/auth/me/`.
  Future<OwnerAccount> me() async {
    final res = await _http.get('/api/auth/me/');
    return OwnerAccount.fromJson(_map(res.data));
  }

  /// `POST /api/auth/terms/accept/`: records the current Terms version and
  /// answers the `User`.
  Future<OwnerAccount> acceptTerms() async {
    final res = await _http.post(
      '/api/auth/terms/accept/',
      body: {'accept_terms': true},
    );
    return OwnerAccount.fromJson(_map(res.data));
  }

  static OwnerSignedIn _signedIn(Object? data) {
    final m = _map(data);
    final token = m['token'];
    final user = m['user'];
    if (token is! String || token.isEmpty || user is! Map<String, Object?>) {
      throw const ResponseFormatError('Not a sign-in answer.');
    }
    return OwnerSignedIn(token: token, account: OwnerAccount.fromJson(user));
  }

  static Map<String, Object?> _map(Object? data) {
    if (data is Map<String, Object?>) return data;
    throw const ResponseFormatError('Expected a JSON object.');
  }
}

String? _string(Object? v) => v is String && v.isNotEmpty ? v : null;

final ownerApiProvider = Provider<OwnerApi>(
  (ref) => OwnerApi(ref.watch(zinweHttpProvider)),
);
