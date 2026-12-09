import 'package:flutter/services.dart';

import 'form_validators.dart';

/// Digits only, max 10 (Indian mobile).
final List<TextInputFormatter> indiaPhoneInputFormatters = [
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(10),
];

/// Comma-separated list: each segment capped at 10 digits.
class IndiaPhoneListInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final segments = newValue.text.split(',');
    final normalized = segments
        .map((part) {
          final digits = part.replaceAll(RegExp(r'\D'), '');
          if (digits.length <= 10) return digits;
          return digits.substring(0, 10);
        })
        .join(',');
    return TextEditingValue(
      text: normalized,
      selection: TextSelection.collapsed(offset: normalized.length),
    );
  }
}

String? validateIndiaPhoneList(String? value, {bool required = true}) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty) {
    return required ? 'At least one phone number is required' : null;
  }
  final parts = raw.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty);
  for (final part in parts) {
    final err = FormValidators.indiaPhone(part, 'Phone number');
    if (err != null) return err;
  }
  return null;
}