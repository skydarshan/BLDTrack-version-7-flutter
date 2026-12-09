class FormValidators {
  FormValidators._();

  static String? requiredField(String? value, String label) {
    if (value == null || value.trim().isEmpty) return '$label is required';
    return null;
  }

  static String? emailOptional(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return email(value);
  }

  static String? email(String? value) {
    final required = requiredField(value, 'Email');
    if (required != null) return required;
    final email = value!.trim();
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    if (!ok) return 'Enter a valid email';
    if (email.length > 254) return 'Email is too long';
    return null;
  }

  static String? indiaPhone(String? value, [String label = 'Phone number']) {
    final required = requiredField(value, label);
    if (required != null) return required;
    final digits = _normalizeIndiaPhoneDigits(value!);
    if (digits.length != 10) {
      return 'Enter a valid 10-digit ${label.toLowerCase()}';
    }
    if (!RegExp(r'^[6-9]').hasMatch(digits)) {
      return 'Enter a valid ${label.toLowerCase()}';
    }
    return null;
  }

  static String? indiaPhoneOptional(String? value, [String label = 'Phone number']) {
    if (value == null || value.trim().isEmpty) return null;
    return indiaPhone(value, label);
  }

  static String _normalizeIndiaPhoneDigits(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return digits;
  }

  /// Raw digits for API payloads (max 10 after normalize).
  static String? indiaPhoneDigitsOrNull(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final digits = _normalizeIndiaPhoneDigits(value);
    return digits.length == 10 ? digits : null;
  }

  static String? password(String? value) {
    final required = requiredField(value, 'Password');
    if (required != null) return required;
    if (value!.length > 128) return 'Password is too long';
    return null;
  }

  static String? strongPassword(String? value) {
    final required = requiredField(value, 'Password');
    if (required != null) return required;
    if (value!.length < 8) return 'Password must be at least 8 characters';
    if (value.length > 128) return 'Password is too long';
    final ok = RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)').hasMatch(value);
    if (!ok) {
      return 'Use upper, lower, and a number';
    }
    return null;
  }

  static String? minLength(String? value, int min, String label) {
    final required = requiredField(value, label);
    if (required != null) return required;
    if (value!.trim().length < min) {
      return '$label must be at least $min characters';
    }
    return null;
  }

  static String? maxLength(String? value, int max, String label) {
    if (value == null) return null;
    if (value.trim().length > max) {
      return '$label must be at most $max characters';
    }
    return null;
  }
}
