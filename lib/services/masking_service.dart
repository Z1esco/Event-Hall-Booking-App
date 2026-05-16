class MaskingService {
  static String maskName(String name) {
    final String value = name.trim();
    if (value.isEmpty) return value;

    final parts =
        value.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return value;

    final maskedParts = parts.map((part) {
      if (part.length <= 1) return '*';
      if (part.length == 2) return '${part[0]}*';
      return '${part[0]}${List.filled(part.length - 1, '*').join()}';
    }).toList();

    return maskedParts.join(' ');
  }

  static String maskEmail(String email) {
    final String value = email.trim();
    if (value.isEmpty) return value;

    final int atIndex = value.indexOf('@');
    if (atIndex <= 0 || atIndex == value.length - 1) {
      return maskId(value);
    }

    final String local = value.substring(0, atIndex);
    final String domain = value.substring(atIndex + 1);
    final String maskedLocal = _maskMiddle(local, keepStart: 2, keepEnd: 1);

    return '$maskedLocal@$domain';
  }

  static String maskPhone(String phone) {
    final String value = phone.trim();
    if (value.isEmpty) return value;

    final String normalized = value.replaceAll(RegExp(r'\s+'), '');
    final String prefix = normalized.startsWith('+') ? '+' : '';
    final String digits = normalized.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) return value;

    final String maskedDigits = _maskMiddle(digits, keepStart: 2, keepEnd: 4);
    return '$prefix$maskedDigits';
  }

  static String maskId(String idValue) {
    final String value = idValue.trim();
    if (value.isEmpty) return value;
    return _maskMiddle(value, keepStart: 2, keepEnd: 2);
  }

  static String _maskMiddle(
    String value, {
    required int keepStart,
    required int keepEnd,
  }) {
    if (value.length <= keepStart + keepEnd) {
      return List.filled(value.length, '*').join();
    }

    final int maskedLength = value.length - keepStart - keepEnd;
    final String start = value.substring(0, keepStart);
    final String end = value.substring(value.length - keepEnd);

    return '$start${List.filled(maskedLength, '*').join()}$end';
  }
}
