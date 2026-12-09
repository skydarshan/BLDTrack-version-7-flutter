/// Short user-facing copy for raw SMTP / Nodemailer failures (Verify / Test).
String friendlySmtpErrorMessage(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return 'SMTP verification failed. Check your email address and app password.';
  }

  final lower = trimmed.toLowerCase();
  final looksLikeSmtp = lower.contains('smtp') ||
      lower.contains('gsmtp') ||
      lower.contains('eauth') ||
      lower.contains('535') ||
      lower.contains('5.7.8') ||
      lower.contains('nodemailer');

  if (!looksLikeSmtp && trimmed.length <= 140 && !trimmed.contains('\n')) {
    return trimmed;
  }

  if (lower.contains('535') ||
      lower.contains('5.7.8') ||
      lower.contains('invalid login') ||
      lower.contains('username and password') ||
      lower.contains('authentication') ||
      lower.contains('eauth')) {
    return 'SMTP login failed. Use the correct email and Gmail/Outlook app password, then tap Verify again.';
  }

  if (lower.contains('certificate') || lower.contains('tls') || lower.contains('ssl')) {
    return 'Secure connection to the mail server failed. Check SMTP host, port, and TLS settings.';
  }

  if (lower.contains('etimedout') ||
      lower.contains('econnrefused') ||
      lower.contains('enotfound') ||
      lower.contains('getaddrinfo')) {
    return 'Could not reach the mail server. Check SMTP host, port, and your network.';
  }

  if (looksLikeSmtp || trimmed.length > 120) {
    return 'SMTP verification failed. Check your credentials and app password.';
  }

  return trimmed;
}