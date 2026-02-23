import 'package:encrypt/encrypt.dart' as encrypt_pkg;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Centralized encryption service for securing sensitive data
/// Uses AES-256 encryption with secure key storage
class EncryptionService {
  static final EncryptionService _instance = EncryptionService._internal();
  factory EncryptionService() => _instance;
  EncryptionService._internal();

  final _secureStorage = const FlutterSecureStorage();
  late encrypt_pkg.Key _key;
  late encrypt_pkg.IV _iv;
  bool _isInitialized = false;

  /// Initialize encryption keys (call once at app startup)
  /// Keys are stored securely and persisted across app sessions
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Try to get existing key, or generate new one
      String? storedKey = await _secureStorage.read(key: 'encryption_key');
      String? storedIV = await _secureStorage.read(key: 'encryption_iv');

      if (storedKey == null || storedIV == null) {
        // Generate new keys
        _key = encrypt_pkg.Key.fromSecureRandom(32); // 256 bits
        _iv = encrypt_pkg.IV.fromSecureRandom(16);

        // Store securely in platform-specific secure storage
        await _secureStorage.write(
            key: 'encryption_key', value: base64.encode(_key.bytes));
        await _secureStorage.write(
            key: 'encryption_iv', value: base64.encode(_iv.bytes));

        debugPrint('[EncryptionService] Generated new encryption keys');
      } else {
        _key = encrypt_pkg.Key(base64.decode(storedKey));
        _iv = encrypt_pkg.IV(base64.decode(storedIV));
        debugPrint('[EncryptionService] Loaded existing encryption keys');
      }

      _isInitialized = true;
    } catch (e) {
      debugPrint('[EncryptionService] Initialization error: $e');
      rethrow;
    }
  }

  /// Encrypt sensitive data using AES-256
  /// Returns base64-encoded encrypted string
  String encrypt(String plainText) {
    if (!_isInitialized) {
      throw StateError(
          'EncryptionService not initialized. Call initialize() first.');
    }
    if (plainText.isEmpty) return '';

    try {
      final encrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(_key, mode: encrypt_pkg.AESMode.cbc));
      final encrypted = encrypter.encrypt(plainText, iv: _iv);
      return encrypted.base64;
    } catch (e) {
      debugPrint('[EncryptionService] Encryption error: $e');
      return '';
    }
  }

  /// Decrypt encrypted data
  /// Returns original plaintext string
  String decrypt(String encryptedText) {
    if (!_isInitialized) {
      throw StateError(
          'EncryptionService not initialized. Call initialize() first.');
    }
    if (encryptedText.isEmpty) return '';

    try {
      final encrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(_key, mode: encrypt_pkg.AESMode.cbc));
      final decrypted = encrypter.decrypt64(encryptedText, iv: _iv);
      return decrypted;
    } catch (e) {
      debugPrint('[EncryptionService] Decryption error: $e');
      return '';
    }
  }

  /// Hash sensitive data using SHA-256 (one-way, for passwords)
  /// This is irreversible - use for password storage
  String hash(String input) {
    if (input.isEmpty) return '';

    try {
      var bytes = utf8.encode(input);
      var digest = sha256.convert(bytes);
      return digest.toString();
    } catch (e) {
      debugPrint('[EncryptionService] Hashing error: $e');
      return '';
    }
  }

  /// Clear encryption keys (use with caution - only for logout/account deletion)
  Future<void> clearKeys() async {
    try {
      await _secureStorage.delete(key: 'encryption_key');
      await _secureStorage.delete(key: 'encryption_iv');
      _isInitialized = false;
      debugPrint('[EncryptionService] Encryption keys cleared');
    } catch (e) {
      debugPrint('[EncryptionService] Error clearing keys: $e');
    }
  }
}
