import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/smtp_error_message.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/form_validation_helpers.dart';
import '../../../core/utils/form_validators.dart';
import '../../pms/widgets/pickers.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../services/settings_apis.dart';
import '../utils/notification_email_form.dart';
import '../screens/settings_form_widgets.dart';

/// Parity with web `NotificationEmailSettings.jsx` (embedded on SMTP tab).
class NotificationEmailSettings extends StatefulWidget {
  const NotificationEmailSettings({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<NotificationEmailSettings> createState() =>
      _NotificationEmailSettingsState();
}

class _NotificationEmailSettingsState extends State<NotificationEmailSettings> {
  final _senderEmailCtrl = TextEditingController();
  final _senderNameCtrl = TextEditingController();
  final _smtpUserCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _hostCtrl = TextEditingController();
  final _portCtrl = TextEditingController();
  final _recipientEmailCtrl = TextEditingController();

  String _smtpProvider = 'gmail';
  bool _smtpSecure = false;
  bool _isEnabled = true;
  bool _hasStoredPassword = false;
  bool _isConfigured = false;
  String? _verifiedAt;
  String _organisationName = '';

  bool _loading = true;
  String _busyAction = '';
  String? _loadError;
  final _fieldErrors = FieldErrors();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadConfig());
  }

  @override
  void dispose() {
    _senderEmailCtrl.dispose();
    _senderNameCtrl.dispose();
    _smtpUserCtrl.dispose();
    _passwordCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _recipientEmailCtrl.dispose();
    super.dispose();
  }

  bool get _busy => _busyAction.isNotEmpty;

  void _applyFormFromApi(Map<String, dynamic>? root) {
    final form = hydrateNotificationEmailForm(root: root);
    _organisationName = form['organisationName']?.toString() ?? '';
    _smtpProvider = form['smtpProvider']?.toString() ?? 'gmail';
    _smtpSecure = form['smtpSecure'] == true;
    _isEnabled = form['isEnabled'] != false;
    _hasStoredPassword = form['hasSmtpPassword'] == true;
    _verifiedAt = form['verifiedAt']?.toString();
    _senderEmailCtrl.text = form['senderEmail']?.toString() ?? '';
    _senderNameCtrl.text = form['senderName']?.toString() ?? '';
    _smtpUserCtrl.text = form['smtpUser']?.toString() ?? '';
    _hostCtrl.text = form['smtpHost']?.toString() ?? '';
    _portCtrl.text = '${form['smtpPort'] ?? 587}';
    _recipientEmailCtrl.text = form['recipientEmail']?.toString() ?? '';
    _passwordCtrl.clear();
    _isConfigured = isNotificationEmailConfigured(
      hasStoredPassword: _hasStoredPassword,
      verifiedAt: _verifiedAt,
      senderEmail: _senderEmailCtrl.text,
    );
  }

  Future<void> _loadConfig() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final data = await context.read<SettingsApis>().getNotificationEmail();
      if (!mounted) return;
      setState(() {
        _applyFormFromApi(data);
        _fieldErrors.clear();
        _loadError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Map<String, dynamic>? _buildPayload({required bool requirePassword}) {
    _fieldErrors.clear();
    final validation = validateNotificationEmailForm(
      senderEmail: _senderEmailCtrl.text,
      smtpUser: _smtpUserCtrl.text,
      recipientEmail: _recipientEmailCtrl.text,
      smtpProvider: _smtpProvider,
      smtpPassword: _passwordCtrl.text,
      smtpHost: _hostCtrl.text,
      smtpPortText: _portCtrl.text,
      hasStoredPassword: _hasStoredPassword,
      requirePassword: requirePassword,
    );
    for (final entry in validation.entries) {
      _fieldErrors.set(entry.key, entry.value);
    }
    if (_fieldErrors.hasErrors) {
      setState(() {});
      showPmsSnack(context, _fieldErrors.messages.first, error: true);
      return null;
    }
    final port = int.tryParse(_portCtrl.text.trim());
    return buildNotificationEmailPayload(
      senderEmail: _senderEmailCtrl.text,
      senderName: _senderNameCtrl.text,
      smtpProvider: _smtpProvider,
      smtpUser: _smtpUserCtrl.text,
      smtpPassword: _passwordCtrl.text,
      recipientEmail: _recipientEmailCtrl.text,
      isEnabled: _isEnabled,
      smtpHost: _hostCtrl.text,
      smtpPort: port,
      smtpSecure: _smtpSecure,
    );
  }

  String _recipientFromResponse(Map<String, dynamic> data) {
    final recipient = data['recipient']?.toString().trim();
    if (recipient != null && recipient.isNotEmpty) return recipient;
    final testRecipient = data['testRecipient']?.toString().trim();
    if (testRecipient != null && testRecipient.isNotEmpty) return testRecipient;
    final fromForm = _recipientEmailCtrl.text.trim();
    if (fromForm.isNotEmpty) return fromForm;
    return _senderEmailCtrl.text.trim();
  }

  Future<void> _handleVerify() async {
    final payload = _buildPayload(requirePassword: !_hasStoredPassword);
    if (payload == null) return;
    setState(() => _busyAction = 'verify');
    try {
      final data =
          await context.read<SettingsApis>().verifyNotificationEmail(payload);
      if (!mounted) return;
      final recipient = _recipientFromResponse(data);
      showPmsSnack(
        context,
        'Connection verified. Test email sent to $recipient.',
      );
    } on ApiException catch (e) {
      if (mounted) {
        showPmsSnack(context, friendlySmtpErrorMessage(e.message), error: true);
      }
    } catch (e) {
      if (mounted) {
        showPmsSnack(context, friendlySmtpErrorMessage(e.toString()), error: true);
      }
    } finally {
      if (mounted) setState(() => _busyAction = '');
    }
  }

  Future<void> _handleSave() async {
    final payload = _buildPayload(requirePassword: !_hasStoredPassword);
    if (payload == null) return;
    setState(() => _busyAction = 'save');
    try {
      final data =
          await context.read<SettingsApis>().updateNotificationEmail(payload);
      if (!mounted) return;
      _applyFormFromApi(data);
      setState(() => _fieldErrors.clear());
      final recipient = _recipientFromResponse(data);
      showPmsSnack(
        context,
        'Settings saved. Verification email sent to $recipient.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      _fieldErrors.merge(apiFieldErrors(e));
      setState(() {});
      showPmsSnack(context, formatApiErrorSummary(e), error: true);
    } finally {
      if (mounted) setState(() => _busyAction = '');
    }
  }

  Future<void> _handleSendTest() async {
    final recipient = _recipientEmailCtrl.text.trim();
    final err = FormValidators.email(recipient);
    if (err != null) {
      _fieldErrors.set('recipientEmail', err);
      setState(() {});
      showPmsSnack(context, err, error: true);
      return;
    }
    setState(() => _busyAction = 'test');
    try {
      final data = await context.read<SettingsApis>().testNotificationEmail(
            recipientEmail: recipient,
          );
      if (!mounted) return;
      final to = _recipientFromResponse(data);
      showPmsSnack(context, 'Test email sent to $to.');
    } on ApiException catch (e) {
      if (mounted) {
        showPmsSnack(context, friendlySmtpErrorMessage(e.message), error: true);
      }
    } catch (e) {
      if (mounted) {
        showPmsSnack(context, friendlySmtpErrorMessage(e.toString()), error: true);
      }
    } finally {
      if (mounted) setState(() => _busyAction = '');
    }
  }

  void _onProviderChanged(String? value) {
    final provider = value ?? 'gmail';
    final next = applySmtpProviderPreset(
      provider,
      {
        'smtpHost': _hostCtrl.text,
        'smtpPort': int.tryParse(_portCtrl.text.trim()) ?? 587,
        'smtpSecure': _smtpSecure,
      },
    );
    setState(() {
      _smtpProvider = provider;
      _hostCtrl.text = next['smtpHost']?.toString() ?? '';
      _portCtrl.text = '${next['smtpPort'] ?? 587}';
      _smtpSecure = next['smtpSecure'] == true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final verifiedLabel = formatNotificationEmailVerifiedAt(_verifiedAt);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Notification Email',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Configure SMTP so site alerts (task assignments, approvals, revisions, and project updates) send from your company mailbox.',
                    style: TextStyle(color: AppTheme.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    verifiedLabel != null
                        ? 'Verified $verifiedLabel'
                        : 'Not verified',
                    style: const TextStyle(fontSize: 11),
                  ),
                  backgroundColor: verifiedLabel != null
                      ? AppTheme.success.withValues(alpha: 0.12)
                      : null,
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    _isEnabled ? 'Enabled' : 'Disabled',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loadError != null) ...[
          ErrorBanner(message: _loadError!, onRetry: _loadConfig),
          const SizedBox(height: 12),
        ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          Card(
            color: AppTheme.info.withValues(alpha: 0.08),
            margin: EdgeInsets.zero,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Saving always sends a verification test email to Send verification email to '
                'before storing settings. Use an SMTP app password (not your login password) for Gmail and Outlook.',
                style: TextStyle(fontSize: 13, height: 1.35),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_fieldErrors.hasErrors)
            ValidationSummaryBanner(messages: _fieldErrors.messages),
          TextFormField(
            controller: _senderEmailCtrl,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Notification sender email',
              errorText: _fieldErrors['senderEmail'],
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _senderNameCtrl,
            enabled: !_busy,
            decoration: InputDecoration(
              labelText: 'Sender display name',
              hintText: _organisationName.isNotEmpty ? _organisationName : null,
            ),
          ),
          const SizedBox(height: 8),
          AppDropdownFormField<String>(
            initialValue: ['gmail', 'outlook', 'custom'].contains(_smtpProvider)
                ? _smtpProvider
                : 'gmail',
            decoration: const InputDecoration(labelText: 'SMTP provider'),
            items: const [
              DropdownMenuItem(value: 'gmail', child: Text('Gmail')),
              DropdownMenuItem(
                value: 'outlook',
                child: Text('Outlook / Microsoft 365'),
              ),
              DropdownMenuItem(value: 'custom', child: Text('Custom SMTP')),
            ],
            onChanged: _busy ? null : _onProviderChanged,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _smtpUserCtrl,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'SMTP username',
              errorText: _fieldErrors['smtpUser'],
            ),
          ),
          if (_smtpProvider == 'custom') ...[
            const SizedBox(height: 8),
            TextFormField(
              controller: _hostCtrl,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'SMTP host',
                errorText: _fieldErrors['smtpHost'],
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _portCtrl,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'SMTP port',
                errorText: _fieldErrors['smtpPort'],
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('SSL (port 465)'),
              value: _smtpSecure,
              onChanged: _busy ? null : (v) => setState(() => _smtpSecure = v),
            ),
          ],
          const SizedBox(height: 8),
          PasswordTextField(
            key: ValueKey('smtp_password_$_hasStoredPassword'),
            controller: _passwordCtrl,
            enabled: !_busy,
            labelText: 'SMTP app password',
            hintText: _hasStoredPassword
                ? 'Leave blank to keep existing app password'
                : 'Paste Gmail/Outlook app password',
            errorText: _fieldErrors['smtpPassword'],
          ),
          if (_hasStoredPassword)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'A password is already stored. Leave blank unless changing it.',
                style: TextStyle(color: AppTheme.muted, fontSize: 12),
              ),
            ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _recipientEmailCtrl,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Send verification email to',
              errorText: _fieldErrors['recipientEmail'],
            ),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable notification email'),
            subtitle: Text(_isEnabled ? 'Sending enabled' : 'Sending disabled'),
            value: _isEnabled,
            onChanged: _busy ? null : (v) => setState(() => _isEnabled = v),
          ),
          if (_smtpProvider == 'gmail') ...[
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Gmail setup',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 8),
                    Text('1. Enable 2-Step Verification on the Gmail account.'),
                    Text(
                      '2. Go to Google Account → Security → App passwords.',
                    ),
                    Text(
                      '3. Generate an app password and paste it in SMTP app password.',
                    ),
                    Text(
                      '4. SMTP username and Notification sender email must match that Gmail address.',
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _busy ? null : _handleVerify,
            child: _busyAction == 'verify'
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Test connection'),
          ),
          if (_isConfigured) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _handleSendTest,
              child: _busyAction == 'test'
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Send test email'),
            ),
          ],
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _handleSave,
            child: _busyAction == 'save'
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Save & verify'),
          ),
        ],
      ],
    );

    if (widget.embedded) return body;
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(padding: const EdgeInsets.all(16), child: body),
    );
  }
}