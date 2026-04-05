import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:eventbookingapp/services/encryption_service.dart';

class SharedpreferenceHelper {
  static String userIdKey = "USERKEY";
  static String userNameKey = "USERNAMEKEY";
  static String userEmailKey = "USEREMAILKEY";
  static String userImageKey = "USERIMAGEKEY";

  Future<bool> saveUserId(String getUserId) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint(
        "[SharedPrefs] Saving User ID: '$getUserId' with key: '$userIdKey'"); // Added debugPrint
    return prefs.setString(userIdKey, getUserId);
  }

  Future<bool> saveUserName(String getUserName) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint(
        "[SharedPrefs] Saving User Name: '$getUserName' with key: '$userNameKey'"); // Added debugPrint
    return prefs.setString(userNameKey, getUserName);
  }

  Future<bool> saveUserEmail(String getUserEmail) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    // Encrypt email before storing
    String encryptedEmail = EncryptionService().encrypt(getUserEmail);
    debugPrint(
        "[SharedPrefs] Saving encrypted User Email with key: '$userEmailKey'");
    return prefs.setString(userEmailKey, encryptedEmail);
  }

  Future<bool> saveUserImage(String getUserImage) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint(
        "[SharedPrefs] Saving User Image: '$getUserImage' with key: '$userImageKey'"); // Added debugPrint
    return prefs.setString(userImageKey, getUserImage);
  }

  Future<String?> getUserId() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? userId = prefs.getString(userIdKey); // Added debugPrint
    debugPrint(
        "[SharedPrefs] Retrieved User ID: '$userId' with key: '$userIdKey'");
    return userId;
  }

  Future<String?> getUserName() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? userName = prefs.getString(userNameKey); // Added debugPrint
    debugPrint(
        "[SharedPrefs] Retrieved User Name: '$userName' with key: '$userNameKey'");
    return userName;
  }

  Future<String?> getUserEmail() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? encryptedEmail = prefs.getString(userEmailKey);
    if (encryptedEmail == null || encryptedEmail.isEmpty) {
      debugPrint(
          "[SharedPrefs] No encrypted email found with key: '$userEmailKey'");
      return null;
    }
    // Decrypt email before returning
    String decryptedEmail = EncryptionService().decrypt(encryptedEmail);
    debugPrint(
        "[SharedPrefs] Retrieved and decrypted User Email with key: '$userEmailKey'");
    return decryptedEmail;
  }

  Future<String?> getUserImage() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? userImage = prefs.getString(userImageKey); // Added debugPrint
    debugPrint(
        "[SharedPrefs] Retrieved User Image: '$userImage' with key: '$userImageKey'");
    return userImage;
  }

  // !!! ADD THIS METHOD BELOW !!!
  Future<void> clearUserData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint("[SharedPrefs] Clearing user data...");
    await prefs.remove(userIdKey);
    await prefs.remove(userNameKey);
    await prefs.remove(userEmailKey);
    await prefs.remove(userImageKey);
    // Alternatively, to clear everything:
    // await prefs.clear();
    debugPrint("[SharedPrefs] User data cleared.");
  }

  // ── Notification & Privacy Preferences ──

  Future<bool> saveNotificationPref(String key, bool value) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint("[SharedPrefs] Saving notification pref '$key': $value");
    return prefs.setBool(key, value);
  }

  Future<bool> getNotificationPref(String key, {bool defaultValue = true}) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    bool? value = prefs.getBool(key);
    debugPrint("[SharedPrefs] Retrieved notification pref '$key': ${value ?? defaultValue}");
    return value ?? defaultValue;
  }

  Future<bool> savePhoneNumber(String phone) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    debugPrint("[SharedPrefs] Saving phone number");
    return prefs.setString('USER_PHONE', phone);
  }

  Future<String?> getPhoneNumber() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString('USER_PHONE');
  }
}
