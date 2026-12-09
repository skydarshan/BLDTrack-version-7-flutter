import '../../../core/utils/form_validators.dart';

/// Parity with web `NotificationEmailSettings.jsx` (SMTP presets + payload).
abstract final class NotificationEmailSmtpPresets {
  static const gmail = (
    smtpHost: 'smtp.gmail.com',
    smtpPort: 587,
    smtpSecure: false,
  );

  static const outlook = (
    smtpHost: 'smtp.office365.com',
    smtpPort: 587,
    smtpSecure: false,
  );

  static Map<String, dynamic> forProvider(String provider) {
    switch (provider) {
      case 'outlook':
        return const {
          'smtpHost': 'smtp.office365.com',
          'smtpPort': 587,
          'smtpSecure': false,
        };
      case 'custom':
        return const {
          'smtpHost': '',
          'smtpPort': 587,
          'smtpSecure': false,
        };
      case 'gmail':
      default:
        return const {
          'smtpHost': 'smtp.gmail.com',
          'smtpPort': 587,
          'smtpSecure': false,
        };
    }
  }
}

Map<String, dynamic> hydrateNotificationEmailForm({
  required Map<String, dynamic>? root,
  String organisationName = '',
}) {
  final cfg = root?['notificationEmail'] is Map
      ? Map<String, dynamic>.from(root!['notificationEmail'] as Map)
      : Map<String, dynamic>.from(root ?? const {});
  final provider = cfg['smtpProvider']?.toString() ?? 'gmail';
  final preset = NotificationEmailSmtpPresets.forProvider(provider);
  final senderEmail = cfg['senderEmail']?.toString() ?? '';
  return {
    'organisationName': root?['organisationName']?.toString() ?? organisationName,
    'senderEmail': senderEmail,
    'senderName': cfg['senderName']?.toString().trim().isNotEmpty == true
        ? cfg['senderName'].toString()
        : (root?['organisationName']?.toString() ?? organisationName),
    'smtpProvider': provider,
    'smtpHost': cfg['smtpHost']?.toString() ?? preset['smtpHost'],
    'smtpPort': cfg['smtpPort'] ?? preset['smtpPort'],
    'smtpSecure': cfg['smtpSecure'] ?? preset['smtpSecure'],
    'smtpUser': cfg['smtpUser']?.toString().isNotEmpty == true
        ? cfg['smtpUser'].toString()
        : senderEmail,
    'recipientEmail': senderEmail,
    'isEnabled': cfg['isEnabled'] != false,
    'hasSmtpPassword': cfg['hasSmtpPassword'] == true,
    'verifiedAt': cfg['verifiedAt'],
  };
}

Map<String, dynamic> applySmtpProviderPreset(
  String provider,
  Map<String, dynamic> prev,
) {
  if (provider == 'custom') {
    return {
      ...prev,
      'smtpProvider': 'custom',
      'smtpHost': prev['smtpHost']?.toString() ?? '',
      'smtpPort': prev['smtpPort'] ?? 587,
      'smtpSecure': prev['smtpSecure'] == true,
    };
  }
  final preset = NotificationEmailSmtpPresets.forProvider(provider);
  return {
    ...prev,
    'smtpProvider': provider,
    'smtpHost': preset['smtpHost'],
    'smtpPort': preset['smtpPort'],
    'smtpSecure': preset['smtpSecure'],
  };
}

Map<String, dynamic> buildNotificationEmailPayload({
  required String senderEmail,
  required String senderName,
  required String smtpProvider,
  required String smtpUser,
  required String smtpPassword,
  required String recipientEmail,
  required bool isEnabled,
  String? smtpHost,
  int? smtpPort,
  bool? smtpSecure,
}) {
  final payload = <String, dynamic>{
    'senderEmail': senderEmail.trim().toLowerCase(),
    'senderName': senderName.trim(),
    'smtpProvider': smtpProvider,
    'smtpUser': smtpUser.trim().toLowerCase(),
    'recipientEmail': recipientEmail.trim().toLowerCase(),
    'isEnabled': isEnabled,
  };
  if (smtpProvider == 'custom') {
    payload['smtpHost'] = (smtpHost ?? '').trim();
    payload['smtpPort'] = smtpPort ?? 587;
    if (smtpSecure != null) payload['smtpSecure'] = smtpSecure;
  }
  final pwd = smtpPassword.trim();
  if (pwd.isNotEmpty) payload['smtpPassword'] = pwd;
  return payload;
}

Map<String, String> validateNotificationEmailForm({
  required String senderEmail,
  required String smtpUser,
  required String recipientEmail,
  required String smtpProvider,
  required String smtpPassword,
  required String smtpHost,
  required String smtpPortText,
  required bool hasStoredPassword,
  required bool requirePassword,
}) {
  final errors = <String, String>{};
  final senderErr = FormValidators.email(senderEmail);
  if (senderErr != null) errors['senderEmail'] = senderErr;
  final userErr = FormValidators.email(smtpUser);
  if (userErr != null) errors['smtpUser'] = userErr;
  final recipientErr = FormValidators.email(recipientEmail);
  if (recipientErr != null) errors['recipientEmail'] = recipientErr;
  if (requirePassword && !hasStoredPassword && smtpPassword.trim().isEmpty) {
    errors['smtpPassword'] = 'SMTP app password is required';
  }
  if (smtpProvider == 'custom') {
    final hostErr = FormValidators.requiredField(smtpHost, 'SMTP host');
    if (hostErr != null) errors['smtpHost'] = hostErr;
    final port = int.tryParse(smtpPortText.trim());
    if (port == null || port < 1 || port > 65535) {
      errors['smtpPort'] = 'Enter a valid port (1–65535)';
    }
  }
  return errors;
}

/// Same as web `isConfigured` after load.
bool isNotificationEmailConfigured({
  required bool hasStoredPassword,
  String? verifiedAt,
  String? senderEmail,
}) {
  if (hasStoredPassword) return true;
  if (verifiedAt != null && verifiedAt.trim().isNotEmpty) return true;
  return senderEmail != null && senderEmail.trim().isNotEmpty;
}

String? formatNotificationEmailVerifiedAt(String? verifiedAt) {
  if (verifiedAt == null || verifiedAt.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(verifiedAt);
  if (parsed == null) return verifiedAt;
  return parsed.toLocal().toString();
}