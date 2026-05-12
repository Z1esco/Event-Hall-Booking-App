import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SharedpreferenceHelper {
  static String userIdKey = 'USERKEY';
  static String userNameKey = 'USERNAMEKEY';
  static String userEmailKey = 'USEREMAILKEY';
  static String userImageKey = 'USERIMAGEKEY';
  static String userPhoneKey = 'USER_PHONE';
  static const String _readNotificationsPrefix = 'READ_NOTIFICATIONS_';

  static const String _secureUserIdKey = 'secure_user_id';
  static const String _secureUserNameKey = 'secure_user_name';
  static const String _secureUserEmailKey = 'secure_user_email';
  static const String _secureUserImageKey = 'secure_user_image';
  static const String _secureUserPhoneKey = 'secure_user_phone';

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  Future<bool> saveUserId(String getUserId) async {
    try {
      await _secureStorage.write(key: _secureUserIdKey, value: getUserId);
      debugPrint('[SecureStorage] Saved user id');
      return true;
    } catch (e) {
      debugPrint('[SecureStorage] Failed to save user id: $e');
      return false;
    }
  }

  Future<bool> saveUserName(String getUserName) async {
    try {
      await _secureStorage.write(key: _secureUserNameKey, value: getUserName);
      debugPrint('[SecureStorage] Saved user name');
      return true;
    } catch (e) {
      debugPrint('[SecureStorage] Failed to save user name: $e');
      return false;
    }
  }

  Future<bool> saveUserEmail(String getUserEmail) async {
    try {
      String encryptedEmail = EncryptionService().encrypt(getUserEmail);
      await _secureStorage.write(
        key: _secureUserEmailKey,
        value: encryptedEmail,
      );
      debugPrint('[SecureStorage] Saved encrypted user email');
      return true;
    } catch (e) {
      debugPrint('[SecureStorage] Failed to save user email: $e');
      return false;
    }
  }

  Future<bool> saveUserImage(String getUserImage) async {
    try {
      await _secureStorage.write(key: _secureUserImageKey, value: getUserImage);
      debugPrint('[SecureStorage] Saved user image');
      return true;
    } catch (e) {
      debugPrint('[SecureStorage] Failed to save user image: $e');
      return false;
    }
  }

  Future<String?> getUserId() async {
    return _readWithLegacyMigration(
      secureKey: _secureUserIdKey,
      legacyKey: userIdKey,
    );
  }

  Future<String?> getUserName() async {
    return _readWithLegacyMigration(
      secureKey: _secureUserNameKey,
      legacyKey: userNameKey,
    );
  }

  Future<String?> getUserEmail() async {
    String? encryptedEmail = await _readWithLegacyMigration(
      secureKey: _secureUserEmailKey,
      legacyKey: userEmailKey,
      decryptLegacyEmail: false,
    );

    if (encryptedEmail == null || encryptedEmail.isEmpty) {
      debugPrint('[SecureStorage] No encrypted user email found');
      return null;
    }

    String decryptedEmail = EncryptionService().decrypt(encryptedEmail);
    if (decryptedEmail.isEmpty && encryptedEmail.contains('@')) {
      // If decryption fails and it looks like an email, it might be an unencrypted plain text email due to legacy migration
      debugPrint('[SecureStorage] Returning unencrypted legacy email');
      return encryptedEmail;
    }
    debugPrint('[SecureStorage] Retrieved and decrypted user email');
    return decryptedEmail;
  }

  Future<String?> getUserImage() async {
    return _readWithLegacyMigration(
      secureKey: _secureUserImageKey,
      legacyKey: userImageKey,
    );
  }

  Future<void> clearUserData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint('[SecureStorage] Clearing user data...');

    await _secureStorage.delete(key: _secureUserIdKey);
    await _secureStorage.delete(key: _secureUserNameKey);
    await _secureStorage.delete(key: _secureUserEmailKey);
    await _secureStorage.delete(key: _secureUserImageKey);
    await _secureStorage.delete(key: _secureUserPhoneKey);

    // Remove any legacy values left in SharedPreferences.
    await prefs.remove(userIdKey);
    await prefs.remove(userNameKey);
    await prefs.remove(userEmailKey);
    await prefs.remove(userImageKey);
    await prefs.remove(userPhoneKey);

    debugPrint('[SecureStorage] User data cleared.');
  }

  // ── Notification & Privacy Preferences ──

  Future<bool> saveNotificationPref(String key, bool value) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint("[Prefs] Saving notification pref '$key': $value");
    return prefs.setBool(key, value);
  }

  Future<bool> getNotificationPref(String key,
      {bool defaultValue = true}) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    bool? value = prefs.getBool(key);
    debugPrint(
        "[Prefs] Retrieved notification pref '$key': ${value ?? defaultValue}");
    return value ?? defaultValue;
  }

  Future<Set<String>> getReadNotificationIds(String userId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String key = '$_readNotificationsPrefix$userId';
    final List<String> ids = prefs.getStringList(key) ?? const <String>[];
    return ids.toSet();
  }

  Future<bool> markNotificationRead(
      String userId, String notificationId) async {
    if (notificationId.isEmpty) return true;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String key = '$_readNotificationsPrefix$userId';
    final Set<String> ids = await getReadNotificationIds(userId);
    ids.add(notificationId);
    return prefs.setStringList(key, ids.toList());
  }

  Future<bool> markAllNotificationsRead(
    String userId,
    Iterable<String> notificationIds,
  ) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String key = '$_readNotificationsPrefix$userId';
    final Set<String> ids = await getReadNotificationIds(userId);
    ids.addAll(notificationIds.where((id) => id.isNotEmpty));
    return prefs.setStringList(key, ids.toList());
  }

  Future<bool> savePhoneNumber(String phone) async {
    try {
      await _secureStorage.write(key: _secureUserPhoneKey, value: phone);
      debugPrint('[SecureStorage] Saved phone number');
      return true;
    } catch (e) {
      debugPrint('[SecureStorage] Failed to save phone number: $e');
      return false;
    }
  }

  Future<String?> getPhoneNumber() async {
    return _readWithLegacyMigration(
      secureKey: _secureUserPhoneKey,
      legacyKey: userPhoneKey,
    );
  }

  Future<String?> _readWithLegacyMigration({
    required String secureKey,
    required String legacyKey,
    bool decryptLegacyEmail = false,
  }) async {
    try {
      final String? secureValue = await _secureStorage.read(key: secureKey);
      if (secureValue != null && secureValue.isNotEmpty) {
        return secureValue;
      }

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? legacyValue = prefs.getString(legacyKey);
      if (legacyValue == null || legacyValue.isEmpty) {
        return null;
      }

      final String valueToMigrate = decryptLegacyEmail
          ? EncryptionService().decrypt(legacyValue)
          : legacyValue;

      await _secureStorage.write(key: secureKey, value: valueToMigrate);
      await prefs.remove(legacyKey);
      debugPrint('[SecureStorage] Migrated legacy value for key $legacyKey');

      return valueToMigrate;
    } catch (e) {
      debugPrint('[SecureStorage] Read/migration error for $legacyKey: $e');
      return null;
    }
  }
}
