import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service for detecting rooted/jailbroken devices
/// Helps protect against security threats from compromised devices
class RootDetectionService {
  // Singleton pattern
  static final RootDetectionService _instance =
      RootDetectionService._internal();
  factory RootDetectionService() => _instance;
  RootDetectionService._internal();
  
  /// Defense Against Dynamic Analysis
  /// Runs a heuristic check for known root/jailbreak artifacts (like Magisk or Cydia).
  /// If detected, the application refuses to boot, preventing attackers from using 
  /// instrumentation tools (like Frida) to inspect runtime memory or bypass SSL pinning.
  /// Check if device is rooted (Android) or jailbroken (iOS)
  Future<bool> isDeviceRooted() async {
    if (Platform.isAndroid) {
      return await _checkAndroidRoot();
    } else if (Platform.isIOS) {
      return await _checkIOSJailbreak();
    }
    return false;
  }

  /// Check for Android root
  Future<bool> _checkAndroidRoot() async {
    try {
      // Check for common root files
      final List<String> rootFiles = [
        '/system/app/Superuser.apk',
        '/sbin/su',
        '/system/bin/su',
        '/system/xbin/su',
        '/data/local/xbin/su',
        '/data/local/bin/su',
        '/system/sd/xbin/su',
        '/system/bin/failsafe/su',
        '/data/local/su',
        '/su/bin/su',
      ];

      for (String path in rootFiles) {
        if (await File(path).exists()) {
          debugPrint('[RootDetection] Root file found: $path');
          return true;
        }
      }

      // Check for su binary in PATH
      if (await _checkSuBinary()) {
        debugPrint('[RootDetection] SU binary found in PATH');
        return true;
      }

      // Check for common root apps
      final List<String> rootApps = [
        'com.noshufou.android.su',
        'com.thirdparty.superuser',
        'eu.chainfire.supersu',
        'com.koushikdutta.superuser',
        'com.zachspong.temprootremovejb',
        'com.ramdroid.appquarantine',
        'com.topjohnwu.magisk',
      ];

      for (String packageName in rootApps) {
        if (await _isPackageInstalled(packageName)) {
          debugPrint('[RootDetection] Root app found: $packageName');
          return true;
        }
      }

      // Check build tags for test-keys
      if (await _checkBuildTags()) {
        debugPrint('[RootDetection] Suspicious build tags found');
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('[RootDetection] Error checking Android root: $e');
      return false;
    }
  }

  /// Check for iOS jailbreak
  Future<bool> _checkIOSJailbreak() async {
    try {
      // Check for common jailbreak files
      final List<String> jailbreakFiles = [
        '/Applications/Cydia.app',
        '/Library/MobileSubstrate/MobileSubstrate.dylib',
        '/bin/bash',
        '/usr/sbin/sshd',
        '/etc/apt',
        '/private/var/lib/apt/',
        '/private/var/lib/cydia',
        '/private/var/mobile/Library/SBSettings/Themes',
        '/Library/MobileSubstrate/DynamicLibraries/LiveClock.plist',
        '/System/Library/LaunchDaemons/com.ikey.bbot.plist',
        '/System/Library/LaunchDaemons/com.saurik.Cydia.Startup.plist',
        '/private/var/tmp/cydia.log',
        '/usr/libexec/cydia/',
        '/usr/bin/sshd',
        '/usr/libexec/sftp-server',
      ];

      for (String path in jailbreakFiles) {
        if (await File(path).exists()) {
          debugPrint('[RootDetection] Jailbreak file found: $path');
          return true;
        }
      }

      // Check if can write to system directory
      if (await _canWriteToSystemDirectory()) {
        debugPrint('[RootDetection] Can write to system directory');
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('[RootDetection] Error checking iOS jailbreak: $e');
      return false;
    }
  }

  /// Check if su binary exists in PATH
  Future<bool> _checkSuBinary() async {
    try {
      final result = await Process.run('which', ['su']);
      return result.exitCode == 0;
    } catch (e) {
      return false;
    }
  }

  /// Check if package is installed (Android)
  Future<bool> _isPackageInstalled(String packageName) async {
    if (!Platform.isAndroid) return false;

    try {
      const MethodChannel channel = MethodChannel('root_detection');
      final bool? result = await channel.invokeMethod('isPackageInstalled', {
        'packageName': packageName,
      });
      return result ?? false;
    } catch (e) {
      // If method channel not implemented, return false
      return false;
    }
  }

  /// Check build tags for test-keys (Android)
  Future<bool> _checkBuildTags() async {
    if (!Platform.isAndroid) return false;

    try {
      const MethodChannel channel = MethodChannel('root_detection');
      final String? tags = await channel.invokeMethod('getBuildTags');
      return tags?.contains('test-keys') ?? false;
    } catch (e) {
      return false;
    }
  }

  /// Check if can write to system directory (iOS)
  Future<bool> _canWriteToSystemDirectory() async {
    if (!Platform.isIOS) return false;

    try {
      const String testPath = '/private/jailbreak_test.txt';
      final File testFile = File(testPath);
      await testFile.writeAsString('test');
      await testFile.delete();
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Get detailed root/jailbreak information
  Future<Map<String, dynamic>> getRootInfo() async {
    final bool isRooted = await isDeviceRooted();

    return {
      'isRooted': isRooted,
      'platform': Platform.operatingSystem,
      'checkedAt': DateTime.now().toIso8601String(),
    };
  }

  /// Show warning to user if device is rooted
  String getRootWarningMessage() {
    if (Platform.isAndroid) {
      return 'This device appears to be rooted. Using rooted devices may compromise your security and data.';
    } else if (Platform.isIOS) {
      return 'This device appears to be jailbroken. Using jailbroken devices may compromise your security and data.';
    }
    return 'This device may be compromised. Please use caution.';
  }

  /// Check and warn about root status
  Future<bool> checkAndWarnIfRooted() async {
    final bool isRooted = await isDeviceRooted();

    if (isRooted) {
      debugPrint(
          '[RootDetection] ⚠️ SECURITY WARNING: Device is rooted/jailbroken');
    } else {
      debugPrint('[RootDetection] ✅ Device security check passed');
    }

    return isRooted;
  }

  /// Block access by closing the app on compromised devices.
  Future<void> blockAccessAndCloseApp() async {
    debugPrint('[RootDetection] Blocking app access on compromised device');

    if (Platform.isAndroid) {
      await SystemNavigator.pop();
      return;
    }

    if (Platform.isIOS) {
      // ignore: avoid_exit
      exit(0);
    }
  }
}
