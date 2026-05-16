import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('App Check and hosting security configuration', () {
    test('main.dart initializes Firebase App Check before runApp', () {
      final content = File('lib/main.dart').readAsStringSync();

      expect(
        content.indexOf('FirebaseAppCheck.instance.activate'),
        lessThan(content.indexOf('runApp(')),
      );
      expect(content, contains('AndroidPlayIntegrityProvider'));
      expect(content, contains('AndroidDebugProvider'));
      expect(
          content, contains('AppleAppAttestWithDeviceCheckFallbackProvider'));
    });

    test('critical callable functions enforce App Check', () {
      final content = File('functions/index.js').readAsStringSync();

      for (final functionName in [
        'finalizeHostVerification',
        'promoteToHost',
        'claimBookingSlot',
        'cancelBookingRequest',
        'getEncryptionSeed',
        'backfillBookingContactInfo',
      ]) {
        final functionIndex = content.indexOf('exports.$functionName');
        expect(functionIndex, isNonNegative, reason: '$functionName missing');

        final nextFunctionIndex =
            content.indexOf('exports.', functionIndex + 1);
        final block = nextFunctionIndex == -1
            ? content.substring(functionIndex)
            : content.substring(functionIndex, nextFunctionIndex);

        expect(
          block,
          contains('enforceAppCheck: true'),
          reason: '$functionName should enforce App Check',
        );
      }
    });

    test('Firebase Hosting has security headers', () {
      final content = File('firebase.json').readAsStringSync();

      expect(content, contains('Strict-Transport-Security'));
      expect(content, contains('X-Frame-Options'));
      expect(content, contains('Content-Security-Policy'));
      expect(content, contains('X-Content-Type-Options'));
    });

    test('Storage rules validate upload type and size', () {
      final content = File('storage.rules').readAsStringSync();

      expect(content, contains('request.resource.contentType'));
      expect(content, contains('request.resource.size'));
      expect(content, contains('maxImageBytes'));
      expect(content, contains('maxPdfBytes'));
    });

    test('web entry points include CSP meta tags', () {
      expect(
        File('web/index.html').readAsStringSync(),
        contains('Content-Security-Policy'),
      );
      expect(
        File('public/index.html').readAsStringSync(),
        contains('Content-Security-Policy'),
      );
    });
  });
}
