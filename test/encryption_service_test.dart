import 'dart:io';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as encrypt_pkg;
import 'package:flutter_test/flutter_test.dart';

/// Regression guards for the AES-256-GCM migration in [EncryptionService].
///
/// Two layers of coverage:
///  1. Static check: confirm the service file still references GCM and the
///     v2 wire format prefix, so future edits cannot silently drop the
///     authenticated-encryption mode.
///  2. Cryptographic smoke test: run an end-to-end encrypt/decrypt cycle
///     against the underlying `encrypt` package using the exact mode the
///     service uses, so we know the primitive itself works in this build.
///
/// We deliberately avoid driving `EncryptionService.initialize()` here
/// because it talks to `flutter_secure_storage` over a platform channel,
/// which requires extra harness setup that isn't worth the complexity.
void main() {
  group('EncryptionService AES-GCM migration', () {
    test('source still uses AES-GCM and the v2 wire format', () {
      final content =
          File('lib/services/encryption_service.dart').readAsStringSync();

      expect(
        content,
        contains('AESMode.gcm'),
        reason: 'EncryptionService must use AES-GCM for new ciphertexts.',
      );
      expect(
        content,
        contains("'v2:"),
        reason: 'New ciphertexts must be tagged with the v2 wire-format prefix.',
      );
      expect(
        content,
        contains('IV.fromSecureRandom(12)'),
        reason: 'GCM expects a 96-bit (12-byte) IV per NIST SP 800-38D.',
      );
    });

    test('AES-256-GCM round-trip succeeds with a 12-byte IV', () {
      final key = encrypt_pkg.Key.fromSecureRandom(32);
      final iv = encrypt_pkg.IV.fromSecureRandom(12);
      final encrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(key, mode: encrypt_pkg.AESMode.gcm));

      final cipher = encrypter.encrypt('Halla FYP — GCM round-trip', iv: iv);
      final plain = encrypter.decrypt(cipher, iv: iv);

      expect(plain, equals('Halla FYP — GCM round-trip'));
    });

    test('GCM rejects tampered ciphertext (authenticated encryption)', () {
      final key = encrypt_pkg.Key.fromSecureRandom(32);
      final iv = encrypt_pkg.IV.fromSecureRandom(12);
      final encrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(key, mode: encrypt_pkg.AESMode.gcm));

      final cipher = encrypter.encrypt('integrity check', iv: iv);
      final tampered = encrypt_pkg.Encrypted(
        // Flip the first byte to simulate in-flight tampering.
        Uint8List.fromList([cipher.bytes.first ^ 0x01, ...cipher.bytes.skip(1)]),
      );

      expect(
        () => encrypter.decrypt(tampered, iv: iv),
        throwsA(anything),
        reason:
            'GCM must throw on tag mismatch — this is what makes it immune to '
            'the padding-oracle attack class that affects raw CBC.',
      );
    });
  });
}
