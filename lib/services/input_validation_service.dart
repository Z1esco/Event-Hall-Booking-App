import 'package:flutter/foundation.dart';

/// Service for input validation and sanitization
/// Prevents XSS, NoSQL injection, and other security vulnerabilities
class InputValidationService {
  // Singleton pattern
  static final InputValidationService _instance =
      InputValidationService._internal();
  factory InputValidationService() => _instance;
  InputValidationService._internal();

  /// Sanitize user input to prevent XSS attacks
  String sanitizeInput(String input) {
    if (input.isEmpty) return input;

    String sanitized = input;

    // Remove HTML tags
    sanitized = sanitized.replaceAll(RegExp(r'<[^>]*>'), '');

    // Escape special characters
    sanitized = sanitized
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#x27;')
        .replaceAll('/', '&#x2F;');

    // Remove potential script injections
    sanitized =
        sanitized.replaceAll(RegExp(r'javascript:', caseSensitive: false), '');
    sanitized =
        sanitized.replaceAll(RegExp(r'on\w+\s*=', caseSensitive: false), '');

    return sanitized.trim();
  }

  /// Sanitize for NoSQL injection prevention
  String sanitizeForDatabase(String input) {
    if (input.isEmpty) return input;

    String sanitized = input;

    // Remove NoSQL operators
    final List<String> nosqlOperators = [
      r'\$gt',
      r'\$gte',
      r'\$lt',
      r'\$lte',
      r'\$ne',
      r'\$in',
      r'\$nin',
      r'\$or',
      r'\$and',
      r'\$not',
      r'\$nor',
      r'\$exists',
      r'\$type',
      r'\$expr',
      r'\$where',
      r'\$regex',
      r'\$text',
    ];

    for (String operator in nosqlOperators) {
      sanitized =
          sanitized.replaceAll(RegExp(operator, caseSensitive: false), '');
    }

    // Remove special MongoDB characters
    sanitized = sanitized.replaceAll(RegExp(r'[\{\}\[\]\$]'), '');

    return sanitized.trim();
  }

  /// Validate email format
  bool isValidEmail(String email) {
    if (email.isEmpty) return false;

    final RegExp emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );

    return emailRegex.hasMatch(email);
  }

  /// Validate phone number
  bool isValidPhone(String phone) {
    if (phone.isEmpty) return false;

    // Allow digits, spaces, dashes, parentheses, and plus sign
    final RegExp phoneRegex = RegExp(r'^[\d\s\-\+\(\)]+$');

    // Must contain at least 7 digits
    final String digitsOnly = phone.replaceAll(RegExp(r'\D'), '');

    return phoneRegex.hasMatch(phone) && digitsOnly.length >= 7;
  }

  /// Validate name (only letters, spaces, hyphens, apostrophes)
  bool isValidName(String name) {
    if (name.isEmpty) return false;

    final RegExp nameRegex = RegExp(r"^[a-zA-Z\s\-']+$");
    return nameRegex.hasMatch(name) && name.length >= 2 && name.length <= 100;
  }

  /// Validate alphanumeric text
  bool isValidAlphanumeric(String text) {
    if (text.isEmpty) return false;

    final RegExp alphanumericRegex = RegExp(r'^[a-zA-Z0-9\s]+$');
    return alphanumericRegex.hasMatch(text);
  }

  /// Validate URL
  bool isValidUrl(String url) {
    if (url.isEmpty) return false;

    try {
      final Uri uri = Uri.parse(url);
      return uri.hasScheme && uri.scheme == 'https';
    } catch (e) {
      return false;
    }
  }

  /// Sanitize and validate text input
  String sanitizeText(String input, {int maxLength = 500}) {
    String sanitized = sanitizeInput(input);
    sanitized = sanitizeForDatabase(sanitized);

    if (sanitized.length > maxLength) {
      sanitized = sanitized.substring(0, maxLength);
    }

    return sanitized;
  }

  /// Validate and sanitize user input for profile updates
  Map<String, String> sanitizeProfileData(Map<String, String> data) {
    Map<String, String> sanitized = {};

    data.forEach((key, value) {
      switch (key) {
        case 'name':
        case 'Name':
          if (isValidName(value)) {
            sanitized[key] = sanitizeText(value, maxLength: 100);
          } else {
            debugPrint('[InputValidation] Rejected $key: invalid name format');
          }
          break;
        case 'email':
        case 'Email':
          if (isValidEmail(value)) {
            sanitized[key] = sanitizeText(value, maxLength: 255);
          } else {
            // Never log the rejected value itself — it could be a real PII attempt.
            debugPrint('[InputValidation] Rejected $key: invalid email format');
          }
          break;
        case 'phone':
        case 'phoneNumber':
          if (isValidPhone(value)) {
            sanitized[key] = sanitizeText(value, maxLength: 20);
          } else {
            debugPrint('[InputValidation] Rejected $key: invalid phone format');
          }
          break;
        default:
          sanitized[key] = sanitizeText(value);
      }
    });

    return sanitized;
  }

  /// Validate and sanitize booking request data
  Map<String, dynamic> sanitizeBookingData(Map<String, dynamic> data) {
    Map<String, dynamic> sanitized = {};

    data.forEach((key, value) {
      if (value is String) {
        sanitized[key] = sanitizeText(value);
      } else if (value is int || value is double || value is bool) {
        sanitized[key] = value;
      } else if (value is List) {
        sanitized[key] = value.map((item) {
          return item is String ? sanitizeText(item) : item;
        }).toList();
      } else {
        sanitized[key] = value;
      }
    });

    return sanitized;
  }

  /// Check for SQL injection patterns (additional safety)
  bool containsSqlInjection(String input) {
    final List<String> sqlKeywords = [
      'SELECT',
      'INSERT',
      'UPDATE',
      'DELETE',
      'DROP',
      'CREATE',
      'ALTER',
      'EXEC',
      'UNION',
      '--',
      ';--',
      '/*',
      '*/',
      'xp_',
      'sp_',
    ];

    String upperInput = input.toUpperCase();

    for (String keyword in sqlKeywords) {
      if (upperInput.contains(keyword)) {
        debugPrint(
            '[InputValidation] Potential SQL injection detected: $keyword');
        return true;
      }
    }

    return false;
  }

  /// Validate file name
  bool isValidFileName(String fileName) {
    if (fileName.isEmpty) return false;

    // Prevent directory traversal
    if (fileName.contains('..') ||
        fileName.contains('/') ||
        fileName.contains('\\')) {
      return false;
    }

    // Only allow alphanumeric, dots, dashes, underscores
    final RegExp fileNameRegex = RegExp(r'^[a-zA-Z0-9._-]+$');
    return fileNameRegex.hasMatch(fileName);
  }

  /// Sanitize amount/price input
  double? sanitizeAmount(String amount) {
    // Remove all non-numeric characters except decimal point
    String sanitized = amount.replaceAll(RegExp(r'[^\d.]'), '');

    // Ensure only one decimal point
    final parts = sanitized.split('.');
    if (parts.length > 2) return null;

    if (parts.length == 2) {
      sanitized = '${parts[0]}.${parts[1]}';
    }

    return double.tryParse(sanitized);
  }

  /// Validate integer input
  int? sanitizeInteger(String value) {
    String sanitized = value.replaceAll(RegExp(r'\D'), '');
    return int.tryParse(sanitized);
  }

  /// Common password policy: min 8 chars, upper, lower, digit, special character.
  /// Returns `null` if valid, otherwise a short error message.
  String? validateStrongPassword(String password) {
    if (password.isEmpty) {
      return 'Please enter a password';
    }
    if (password.length < 8) {
      return 'Password must be at least 8 characters';
    }
    if (!RegExp(r'[A-Z]').hasMatch(password)) {
      return 'Include at least one uppercase letter';
    }
    if (!RegExp(r'[a-z]').hasMatch(password)) {
      return 'Include at least one lowercase letter';
    }
    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Include at least one number';
    }
    if (!RegExp(r'[^a-zA-Z0-9]').hasMatch(password)) {
      return 'Include at least one special character (e.g. !@#\$%)';
    }
    return null;
  }
}
