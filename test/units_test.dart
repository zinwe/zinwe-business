// Pure pieces of A3: the owner's push settings JSON (V10 `quiet.ring`),
// the owner account JSON, and the Home and Settings words.
import 'package:flutter_test/flutter_test.dart';
import 'package:zinwe_api/zinwe_api.dart';
import 'package:zinwe_business/src/owner/owner_api.dart';
import 'package:zinwe_business/src/owner/push_settings.dart';
import 'package:zinwe_business/src/screens/settings_screen.dart';
import 'package:zinwe_business/src/screens/tabs.dart';

void main() {
  group('OwnerPushSettings (V10)', () {
    test('no ring, an empty ring → the owner default: alerts only', () {
      for (final quiet in [
        {'mode': 'work_hours'},
        {'mode': 'work_hours', 'ring': <String>[]},
      ]) {
        final s = OwnerPushSettings.fromJson({'quiet': quiet});
        expect(s.ring, {'alert'});
        expect(s.urgent, isFalse);
        expect(s.quiet, isTrue);
      }
    });

    test('alert is always in the ring, whatever came', () {
      final s = OwnerPushSettings.fromJson({
        'quiet': {
          'mode': 'off',
          'ring': ['approval'],
        },
      });
      expect(s.ring, {'approval', 'alert'});
      expect(s.urgent, isTrue);
      expect(s.quiet, isFalse);
    });

    test('a broken answer reads as the defaults', () {
      final s = OwnerPushSettings.fromJson('nonsense');
      expect(
        (s.enabled, s.chat, s.approval, s.preview),
        (true, true, true, true),
      );
      expect(s.quietMode, 'off');
    });
  });

  group('OwnerAccount', () {
    test('reads the dashboard User with its company', () {
      final a = OwnerAccount.fromJson({
        'id': 12,
        'email': 'asha@kitecrest.in',
        'full_name': 'Asha Verma',
        'terms': {
          'version': null,
          'current_version': '2026-12-01',
          'needs_acceptance': true,
        },
        'company': {'name': 'Kitecrest Digital'},
      });
      expect(
        (a.firstName, a.displayName, a.companyName),
        ('Asha', 'Asha Verma', 'Kitecrest Digital'),
      );
      expect(a.terms.needsAcceptance, isTrue);
      expect(a.terms.version, isNull);
    });

    test('no name: the email before the @', () {
      final a = OwnerAccount.fromJson({'id': 1, 'email': 'raj@x.in'});
      expect(a.firstName, 'raj');
    });

    test('no id or email is not an account', () {
      expect(
        () => OwnerAccount.fromJson({'email': 'a@b.in'}),
        throwsA(isA<ResponseFormatError>()),
      );
    });
  });

  test('Home words', () {
    final d = DateTime(2026, 12, 23, 9);
    expect(dayLine(d), 'Wednesday, 23 December');
    expect(greeting(d), 'Good morning');
    expect(greeting(DateTime(2026, 12, 23, 13)), 'Good afternoon');
    expect(greeting(DateTime(2026, 12, 23, 19)), 'Good evening');
  });

  test('clock labels', () {
    expect(clockLabel('18:30'), '6:30 PM');
    expect(clockLabel('09:30:00'), '9:30 AM');
    expect(clockLabel('00:05'), '12:05 AM');
    expect(clockLabel('12:00'), '12:00 PM');
    expect(clockLabel('later'), 'later');
  });
}
