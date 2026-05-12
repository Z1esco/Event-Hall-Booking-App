import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:encrypt/encrypt.dart' as encrypt_pkg;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Centralized encryption service for securing sensitive data
/// Uses AES-256 encryption with secure key storage
/// Data Encryption Strategy
/// PII (Personally Identifiable Information) such as emails and phone numbers
/// are encrypted at rest in Firestore using AES-256 in CBC mode. The encryption key
/// is securely stored in the device's hardware-backed keystore/keychain.
class EncryptionService {
  static final EncryptionService _instance = EncryptionService._internal();
  factory EncryptionService() => _instance;
  EncryptionService._internal();

  final _secureStorage = const FlutterSecureStorage();
  late encrypt_pkg.Key _key;
  encrypt_pkg.IV? _legacyIv;
  bool _isInitialized = false;

  /// Initialize encryption keys (call once at app startup)
  /// Keys are stored securely and persisted across app sessions
  /// Initialize encryption at app startup.
  ///
  /// Priority order for key source:
  /// 1. Cached server-derived seed → derive deterministic key (cross-device)
  /// 2. Existing random key → keep it (backward compat for existing installs)
  /// 3. Generate new random key (fresh install, offline)
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      // Priority 1: Check for a cached server-derived seed (cross-device key).
      final storedSeed = await _secureStorage.read(key: 'encryption_seed');
      if (storedSeed != null && storedSeed.isNotEmpty) {
        _key = _deriveKeyFromSeed(storedSeed);
        debugPrint('[EncryptionService] Key derived from cached server seed');
        _isInitialized = true;
        _loadLegacyIv();
        return;
      }

      // Priority 2: Existing random device-local key (backward compat).
      String? storedKey = await _secureStorage.read(key: 'encryption_key');
      if (storedKey != null) {
        _key = encrypt_pkg.Key(base64.decode(storedKey));
        debugPrint('[EncryptionService] Loaded existing device-local key');
        _isInitialized = true;
        _loadLegacyIv();
        return;
      }

      // Priority 3: Generate a new random key (fresh install or offline).
      _key = encrypt_pkg.Key.fromSecureRandom(32);
      await _secureStorage.write(
          key: 'encryption_key', value: base64.encode(_key.bytes));
      debugPrint(
          '[EncryptionService] Generated new device-local key (seed unavailable)');
      _isInitialized = true;
    } catch (e) {
      debugPrint('[EncryptionService] Initialization error: $e');
      rethrow;
    }
  }

  /// Fetch a deterministic seed from the server and derive the AES-256 key.
  ///
  /// Call this after a successful login so the key is reproducible on any
  /// device. Once a seed is cached, [initialize()] uses it on subsequent starts.
  ///
  /// Falls back silently if the function is unreachable (offline / first-launch).
  Future<void> syncKeyFromServer() async {
    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('getEncryptionSeed')
          .call();
      final seed = result.data['seed'] as String?;
      if (seed == null || seed.isEmpty) return;

      // Cache the seed and derive the key.
      await _secureStorage.write(key: 'encryption_seed', value: seed);
      _key = _deriveKeyFromSeed(seed);
      _isInitialized = true;

      // Clean up old random key — no longer needed.
      await _secureStorage.delete(key: 'encryption_key');
      await _secureStorage.delete(key: 'encryption_iv');
      _legacyIv = null;

      debugPrint('[EncryptionService] Key synced from server seed');
    } catch (e) {
      // Silent fallback — existing key (random or cached) continues to work.
      debugPrint('[EncryptionService] syncKeyFromServer failed (offline?): $e');
    }
  }

  /// Derive a 256-bit AES key from a hex seed using SHA-256.
  encrypt_pkg.Key _deriveKeyFromSeed(String seed) {
    final hash = sha256.convert(utf8.encode(seed));
    return encrypt_pkg.Key(Uint8List.fromList(hash.bytes));
  }

  void _loadLegacyIv() {
    // Attempt to load a legacy IV for backward-compatible decryption.
    // This is non-blocking — if absent, only new-format decryption works.
    try {
      // ignore: unused_local_variable
      final ivFuture = _secureStorage.read(key: 'encryption_iv').then((iv) {
        if (iv != null && iv.isNotEmpty) {
          _legacyIv = encrypt_pkg.IV(base64.decode(iv));
        }
      });
    } catch (_) {
      // Ignore — legacy IV is optional.
    }
  }

  /// Encrypt sensitive data using AES-256
  /// Returns a payload in iv:ciphertext format (both Base64).
  String encrypt(String plainText) {
    if (!_isInitialized) {
      throw StateError(
          'EncryptionService not initialized. Call initialize() first.');
    }
    if (plainText.isEmpty) return '';

    try {
      final iv = encrypt_pkg.IV.fromSecureRandom(16);
      final encrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(_key, mode: encrypt_pkg.AESMode.cbc));
      final encrypted = encrypter.encrypt(plainText, iv: iv);
      return '${base64.encode(iv.bytes)}:${encrypted.base64}';
    } catch (e) {
      debugPrint('[EncryptionService] Encryption error: $e');
      return '';
    }
  }

  /// Decrypt encrypted data
  /// Returns original plaintext string
  /// Supports both new format (iv:ciphertext) and legacy format
  String decrypt(String encryptedText) {
    if (!_isInitialized) {
      throw StateError(
          'EncryptionService not initialized. Call initialize() first.');
    }
    if (encryptedText.isEmpty) return '';

    try {
      final encrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(_key, mode: encrypt_pkg.AESMode.cbc));

      // New format: ivBase64:cipherBase64
      if (encryptedText.contains(':')) {
        try {
          final parts = encryptedText.split(':');
          if (parts.length == 2) {
            final iv = encrypt_pkg.IV(base64.decode(parts[0]));
            final decrypted = encrypter.decrypt64(parts[1], iv: iv);
            return decrypted;
          }
        } catch (e) {
          debugPrint('[EncryptionService] Failed to decrypt new format: $e');
          // Fall through to try legacy format
        }
      }

      // Backward compatibility for legacy encrypted values (no IV prefix)
      if (_legacyIv != null) {
        try {
          return encrypter.decrypt64(encryptedText, iv: _legacyIv!);
        } catch (e) {
          debugPrint(
              '[EncryptionService] Failed to decrypt with legacy IV: $e');
        }
      }

      // If all decryption attempts fail, return empty string
      // Caller should implement fallback (e.g., use Firebase Auth email or plain text)
      debugPrint(
          '[EncryptionService] Decryption failed for all formats. Data may be corrupted or in unknown format.');
      return '';
    } catch (e) {
      debugPrint('[EncryptionService] Unexpected decryption error: $e');
      return '';
    }
  }

  /// Hash sensitive data using SHA-256 (one-way, for passwords)
  /// This is irreversible - use for password storage
  /// Cryptographic Hashing
  /// Uses SHA-256 hashing for querying encrypted fields (like phone numbers)
  /// without exposing the plaintext data to the database or network.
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
      await _secureStorage.delete(key: 'encryption_seed');
      _isInitialized = false;
      _legacyIv = null;
      debugPrint('[EncryptionService] Encryption keys cleared');
    } catch (e) {
      debugPrint('[EncryptionService] Error clearing keys: $e');
    }
  }
}
