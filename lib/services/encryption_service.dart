import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:encrypt/encrypt.dart' as encrypt_pkg;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Centralized encryption service for securing sensitive data.
///
/// Encryption: AES-256 in GCM mode (authenticated encryption / AEAD). GCM is
/// the modern standard — it provides both confidentiality AND integrity in a
/// single primitive, and is immune to padding-oracle attacks that affect CBC.
///
/// The 256-bit key is derived from a server-held master secret via HMAC-SHA256
/// and stored only inside the device's hardware-backed Keystore (Android) or
/// Keychain (iOS) via [FlutterSecureStorage].
///
/// Backward compatibility: [decrypt] still understands two legacy formats so
/// existing CBC-encrypted Firestore data keeps working during the migration.
/// New writes always use the v2 GCM format.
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
        await _loadLegacyIv();
        return;
      }

      // Priority 2: Existing random device-local key (backward compat).
      String? storedKey = await _secureStorage.read(key: 'encryption_key');
      if (storedKey != null) {
        _key = encrypt_pkg.Key(base64.decode(storedKey));
        debugPrint('[EncryptionService] Loaded existing device-local key');
        _isInitialized = true;
        await _loadLegacyIv();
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

  Future<void> _loadLegacyIv() async {
    // Attempt to load a legacy IV for backward-compatible decryption.
    // If absent, only new-format decryption works.
    try {
      final iv = await _secureStorage.read(key: 'encryption_iv');
      if (iv != null && iv.isNotEmpty) {
        _legacyIv = encrypt_pkg.IV(base64.decode(iv));
      }
    } catch (_) {
      // Ignore: legacy IV is optional.
    }
  }

  /// Encrypt sensitive data using AES-256 in GCM mode (authenticated).
  ///
  /// Output format: `v2:<base64 12-byte IV>:<base64 ciphertext+tag>`.
  /// The 96-bit IV follows the NIST SP 800-38D recommendation for GCM, and
  /// the 128-bit GCM auth tag is appended to the ciphertext so any tampering
  /// is detected at decrypt time.
  String encrypt(String plainText) {
    if (!_isInitialized) {
      throw StateError(
          'EncryptionService not initialized. Call initialize() first.');
    }
    if (plainText.isEmpty) return '';

    try {
      // 96-bit IV is the NIST-recommended size for AES-GCM.
      final iv = encrypt_pkg.IV.fromSecureRandom(12);
      final encrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(_key, mode: encrypt_pkg.AESMode.gcm));
      final encrypted = encrypter.encrypt(plainText, iv: iv);
      return 'v2:${base64.encode(iv.bytes)}:${encrypted.base64}';
    } catch (e) {
      debugPrint('[EncryptionService] Encryption error: $e');
      return '';
    }
  }

  /// Decrypt encrypted data. Supports three historical wire formats:
  ///
  ///  - **v2** (current): `v2:<b64 iv12>:<b64 cipher+tag>` — AES-256-GCM
  ///  - **v1** (legacy):  `<b64 iv16>:<b64 cipher>` — AES-256-CBC with embedded IV
  ///  - **v0** (oldest):  `<b64 cipher>` — AES-256-CBC with stored `_legacyIv`
  ///
  /// Returns the original plaintext, or an empty string when decryption fails
  /// for every format. Once a v0/v1 value is read by the app it should be
  /// re-encrypted via [encrypt] so subsequent reads are authenticated.
  String decrypt(String encryptedText) {
    if (!_isInitialized) {
      throw StateError(
          'EncryptionService not initialized. Call initialize() first.');
    }
    if (encryptedText.isEmpty) return '';

    try {
      // ── v2: AES-256-GCM (authenticated; current format) ────────────────
      if (encryptedText.startsWith('v2:')) {
        try {
          final parts = encryptedText.substring(3).split(':');
          if (parts.length == 2) {
            final iv = encrypt_pkg.IV(base64.decode(parts[0]));
            final encrypter = encrypt_pkg.Encrypter(
                encrypt_pkg.AES(_key, mode: encrypt_pkg.AESMode.gcm));
            return encrypter.decrypt64(parts[1], iv: iv);
          }
        } catch (e) {
          debugPrint('[EncryptionService] Failed to decrypt v2/GCM: $e');
          // Fall through to legacy attempts.
        }
      }

      // Legacy formats use AES-256-CBC.
      final cbcEncrypter = encrypt_pkg.Encrypter(
          encrypt_pkg.AES(_key, mode: encrypt_pkg.AESMode.cbc));

      // ── v1: CBC with embedded IV ───────────────────────────────────────
      if (encryptedText.contains(':')) {
        try {
          final parts = encryptedText.split(':');
          if (parts.length == 2) {
            final iv = encrypt_pkg.IV(base64.decode(parts[0]));
            return cbcEncrypter.decrypt64(parts[1], iv: iv);
          }
        } catch (e) {
          debugPrint('[EncryptionService] Failed to decrypt v1/CBC: $e');
        }
      }

      // ── v0: Legacy CBC with stored IV ──────────────────────────────────
      if (_legacyIv != null) {
        try {
          return cbcEncrypter.decrypt64(encryptedText, iv: _legacyIv!);
        } catch (e) {
          debugPrint('[EncryptionService] Failed to decrypt v0/legacy CBC: $e');
        }
      }

      debugPrint(
          '[EncryptionService] Decryption failed for all formats. Data may be corrupted or in an unknown format.');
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

  /// Wipe per-user key material so a different user on this device cannot
  /// reach the previous user's encrypted data.
  ///
  /// The service stays **initialised** with a fresh random session key so the
  /// app keeps working immediately after sign-out. The next successful sign-in
  /// should call [syncKeyFromServer] to replace this temporary key with a
  /// deterministic server-derived seed for the new user.
  Future<void> clearKeys() async {
    try {
      // Remove every persisted key/seed/IV so the previous user's identity
      // cannot be reconstructed from device storage.
      await _secureStorage.delete(key: 'encryption_seed');
      await _secureStorage.delete(key: 'encryption_iv');
      _legacyIv = null;

      // Regenerate a fresh random session key and persist it. encrypt() /
      // decrypt() therefore keep functioning across the sign-out boundary;
      // only the previously-cached server seed is gone.
      _key = encrypt_pkg.Key.fromSecureRandom(32);
      await _secureStorage.write(
        key: 'encryption_key',
        value: base64.encode(_key.bytes),
      );
      _isInitialized = true;

      debugPrint(
          '[EncryptionService] Per-user keys cleared; fresh session key generated');
    } catch (e) {
      debugPrint('[EncryptionService] Error clearing keys: $e');
    }
  }
}
