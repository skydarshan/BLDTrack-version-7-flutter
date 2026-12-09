import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../app/app_services.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../utils/permissions.dart';
import '../widgets/notification_email_settings.dart';

/// Mobile parity: web `NotificationSetupPage` SMTP tab + PMS notification preferences.
class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  bool _loading = true;
  String? _prefError;
  String _savingType = '';
  List<Map<String, dynamic>> _prefTypes = const [];

  Permissions get _perms => Permissions(context.read<AuthProvider>().user);

  bool get _isSuperAdmin => _perms.isSuperAdmin;

  bool _pmsNotificationsEnabled(OrgSession org) =>
      org.hasModule('project_management');

  String _preferenceLabel(Map<String, dynamic> item) {
    final label = item['label']?.toString().trim();
    if (label != null && label.isNotEmpty) return label;
    final type = item['type']?.toString() ?? '';
    return type
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final org = context.read<OrgSession>();
    final loadPrefs = _pmsNotificationsEnabled(org) && _isSuperAdmin;
    setState(() {
      _loading = true;
      _prefError = null;
    });
    if (loadPrefs) await _loadPreferences();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _loadPreferences() async {
    try {
      final types =
          await context.read<AppServices>().notifications.getPreferences();
      if (!mounted) return;
      setState(() {
        _prefTypes = types;
        _prefError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _prefError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _prefError = e.toString());
    }
  }

  Map<String, dynamic> _withChannel(
    Map<String, dynamic> row,
    String channel,
    bool value,
  ) {
    final next = Map<String, dynamic>.from(row);
    next[channel] = value;
    return next;
  }

  Future<void> _updateChannel(String type, String channel, bool value) async {
    if (!_isSuperAdmin || type.isEmpty || _savingType.isNotEmpty) return;
    final previous = _prefTypes
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
    setState(() {
      _savingType = type;
      _prefTypes = [
        for (final row in _prefTypes)
          if (row['type']?.toString() == type)
            _withChannel(row, channel, value)
          else
            row,
      ];
    });
    try {
      final channelUpdate = <String, dynamic>{channel: value};
      final next = await context.read<AppServices>().notifications.updatePreferences(
        <String, dynamic>{type: channelUpdate},
      );
      if (!mounted) return;
      setState(() {
        if (next.isNotEmpty) _prefTypes = next;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _prefTypes = previous);
      showPmsSnack(context, e.message, error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _prefTypes = previous);
      showPmsSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _savingType = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();

    if (!_isSuperAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Notification settings')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Organization notification setup is available to Super Admin only, '
              'same as the web dashboard.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Notification settings')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: AppTheme.formPadding,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const Text(
              'Organization notification setup',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'SMTP is organisation-wide and used by every module. Changing it here '
              'updates the shared sender for all products.',
              style: TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.mark_email_read_outlined, color: AppTheme.brand),
                title: const Text('Email templates'),
                subtitle: const Text(
                  'Procurement and inventory copy (web Templates tab)',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/pms/settings/email-templates'),
              ),
            ),
            const SizedBox(height: 20),
            const NotificationEmailSettings(embedded: true),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              _preferencesBody(org),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _preferencesBody(OrgSession org) {
    final pmsOn = _pmsNotificationsEnabled(org);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Notification preferences',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (!pmsOn)
          const Text(
            'Notification preferences are available when Project Management is enabled for your organisation.',
            style: TextStyle(color: AppTheme.muted, height: 1.4),
          )
        else ...[
          const Text(
            'Organization-wide notification events (web Channels tab for PMS). '
            'Email still needs SMTP configured above.',
            style: TextStyle(color: AppTheme.muted, height: 1.4),
          ),
          const SizedBox(height: 6),
          const Text(
            'Channels per event: In-app, Email, Mobile Push.',
            style: TextStyle(
              color: AppTheme.muted,
              fontSize: 12,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          if (_prefError != null) ...[
            ErrorBanner(message: _prefError!, onRetry: _load),
            const SizedBox(height: 12),
          ],
          if (_prefTypes.isEmpty && _prefError == null)
            const Text(
              'No notification types available.',
              style: TextStyle(color: AppTheme.muted),
            )
          else
            for (final item in _prefTypes) _preferenceRow(item),
        ],
      ],
    );
  }

  Widget _preferenceRow(Map<String, dynamic> item) {
    final type = item['type']?.toString() ?? '';
    final busy = _savingType == type;
    final title = _preferenceLabel(item);
    final description = item['description']?.toString().trim() ?? '';
    return Opacity(
      opacity: busy ? 0.72 : 1,
      child: Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (busy)
                    const Padding(
                      padding: EdgeInsets.only(left: 8, top: 2),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                ],
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  description,
                  style: const TextStyle(
                    color: AppTheme.muted,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
              if (item['inApp'] is bool)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('In-app'),
                  value: item['inApp'] as bool,
                  onChanged: busy || type.isEmpty
                      ? null
                      : (value) => _updateChannel(type, 'inApp', value),
                ),
              if (item['email'] is bool)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Email'),
                  value: item['email'] as bool,
                  onChanged: busy || type.isEmpty
                      ? null
                      : (value) => _updateChannel(type, 'email', value),
                ),
              if (item['mobilePush'] is bool)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mobile Push'),
                  value: item['mobilePush'] as bool,
                  onChanged: busy || type.isEmpty
                      ? null
                      : (value) => _updateChannel(type, 'mobilePush', value),
                ),
            ],
          ),
        ),
      ),
    );
  }
}