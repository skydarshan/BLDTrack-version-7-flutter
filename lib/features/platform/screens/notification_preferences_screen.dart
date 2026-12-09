import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../app/app_services.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../../settings/utils/permissions.dart';
import 'platform_screens.dart';

/// Parity with web `/dashboard/notification-preferences`.
class NotificationPreferencesScreen extends StatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  State<NotificationPreferencesScreen> createState() => _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState extends State<NotificationPreferencesScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _types = [];
  String? _savingType;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }


  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await context.read<AppServices>().notifications.getPreferences();
      if (!mounted) return;
      setState(() {
        _types = rows;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _updateChannel(String type, String channel, bool value) async {
    final perms = Permissions(context.read<AuthProvider>().user);
    if (!perms.isSuperAdmin) return;
    final previous = _types;
    setState(() {
      _types = _types
          .map((row) => row['type'] == type ? {...row, channel: value} : row)
          .toList();
      _savingType = type;
    });
    try {
      final api = context.read<AppServices>().notifications;
      final next = await api.updatePreferences({
        type: {channel: value},
      });
      if (!mounted) return;
      setState(() {
        _types = next;
        _savingType = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _types = previous;
        _savingType = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _labelFor(String type) {
    return type
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final perms = Permissions(context.watch<AuthProvider>().user);
    final pmsEnabled =
        context.watch<OrgSession>().hasModule('project_management');

    return Scaffold(
      extendBody: true,
      appBar: const ModernAppBar(title: 'Notification preferences'),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: AppTheme.pagePadding,
          children: [
            const PushAlertsCard(),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              EmptyListBody(message: _error!)
            else ...[
              Text(
                'Project Management alerts',
                style: AppTheme.titleSmall.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                pmsEnabled
                    ? 'Event delivery for your organisation (in-app, email, mobile push).'
                    : 'Project Management must be enabled for your organisation to manage these rules.',
                style: const TextStyle(color: AppTheme.muted, fontSize: 13, height: 1.35),
              ),
              const SizedBox(height: 12),
              if (!pmsEnabled)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Notification preferences are available when Project Management is enabled for your organisation.',
                      style: TextStyle(color: AppTheme.muted, height: 1.35),
                    ),
                  ),
                )
              else if (!perms.isSuperAdmin)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Organisation notification rules are managed by Super Admin.',
                      style: TextStyle(color: AppTheme.muted, height: 1.35),
                    ),
                  ),
                )
              else if (_types.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No configurable notification types returned by the server.'),
                  ),
                )
              else
                ..._types.map((row) {
                  final type = row['type']?.toString() ?? '';
                  final saving = _savingType == type;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _labelFor(type),
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (saving)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (row['inApp'] is bool)
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('In-app'),
                              value: row['inApp'] as bool,
                              onChanged: saving ? null : (v) => _updateChannel(type, 'inApp', v),
                            ),
                          if (row['email'] is bool)
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Email'),
                              value: row['email'] as bool,
                              onChanged: saving ? null : (v) => _updateChannel(type, 'email', v),
                            ),
                          if (row['mobilePush'] is bool)
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Mobile Push'),
                              value: row['mobilePush'] as bool,
                              onChanged: saving ? null : (v) => _updateChannel(type, 'mobilePush', v),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }
}