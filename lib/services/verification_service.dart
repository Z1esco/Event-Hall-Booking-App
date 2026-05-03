class VerificationService {
  static int levelFromFlags({
    required bool emailVerified,
    required bool phoneVerified,
  }) {
    int level = 0;
    if (emailVerified) level++;
    if (phoneVerified) level++;
    return level;
  }

  static int levelFromMap(Map<String, dynamic>? map) {
    if (map == null) return 0;
    final dynamic raw = map['verificationLevel'];
    if (raw is int) return raw.clamp(0, 2);
    if (raw is num) return raw.toInt().clamp(0, 2);

    final bool emailVerified = map['emailVerified'] == true;
    final bool phoneVerified = map['phoneVerified'] == true;
    return levelFromFlags(
      emailVerified: emailVerified,
      phoneVerified: phoneVerified,
    );
  }
}
