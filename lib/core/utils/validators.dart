class Validators {
  Validators._();

  /// Turns "+998 90 123-45-67" or "998901234567" into "+998901234567".
  static String normalizePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return '+$digits';
  }

  static final _e164 = RegExp(r'^\+[1-9]\d{7,14}$');

  static String? phone(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Enter your phone number';
    if (!_e164.hasMatch(normalizePhone(raw))) {
      return 'Enter a valid number with country code (8-15 digits)';
    }
    return null;
  }

  static final _username = RegExp(r'^[a-z0-9_]{3,32}$');

  static String? username(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.isEmpty) return 'Choose a username';
    if (v.length < 3) return 'At least 3 characters';
    if (v.length > 32) return 'At most 32 characters';
    if (!_username.hasMatch(v)) {
      return 'Use only letters, digits and underscores';
    }
    return null;
  }

  static String? displayName(String? raw) {
    final v = (raw ?? '').trim();
    if (v.isEmpty) return 'Enter your name';
    if (v.length > 64) return 'At most 64 characters';
    return null;
  }

  static String? bio(String? raw) =>
      (raw ?? '').length > 300 ? 'At most 300 characters' : null;
}
