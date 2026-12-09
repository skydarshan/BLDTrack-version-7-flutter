import 'package:avidus_product/core/network/smtp_error_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps Gmail 535 auth errors to friendly copy', () {
    const raw =
        'Invalid login: 535-5.7.8 Username and Password not accepted. https://support.google.com/mail/?p=BadCredentials gsmtp';
    final msg = friendlySmtpErrorMessage(raw);
    expect(msg.toLowerCase(), contains('smtp login failed'));
    expect(msg.contains('gsmtp'), isFalse);
  });

  test('leaves short non-smtp messages unchanged', () {
    expect(
      friendlySmtpErrorMessage('Recipient email is required'),
      'Recipient email is required',
    );
  });

  test('does not treat user email conflict copy as SMTP failure', () {
    const raw =
        'User with email "hiimanisharma@gmail.com" already exists in this organization';
    expect(
      friendlySmtpErrorMessage(raw),
      raw,
    );
  });
}