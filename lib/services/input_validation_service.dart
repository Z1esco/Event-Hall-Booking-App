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



  /// Sanitize and validate text input
  String sanitizeText(String input, {int maxLength = 500}) {
    String sanitized = sanitizeInput(input);
    sanitized = sanitizeForDatabase(sanitized);

    if (sanitized.length > maxLength) {
      sanitized = sanitized.substring(0, maxLength);
    }

    return sanitized;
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
