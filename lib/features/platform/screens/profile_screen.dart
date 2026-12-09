import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/ui/legal_links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../../core/utils/form_validators.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../settings/services/settings_apis.dart';
import '../../settings/utils/permissions.dart';
import '../../settings/utils/user_management.dart';
import '../services/push_notification_service.dart';

/// Parity with web `/dashboard/profile` — account summary, password change, shortcuts.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _refreshing = false;

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      await context.read<AuthProvider>().refreshMe();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not refresh profile. Try again.')),
        );
      }
    }
    if (mounted) setState(() => _refreshing = false);
  }

  Future<void> _changePassword() async {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    if (user == null) return;
    final passwordCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;

  final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('Change password'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: passwordCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'New password',
                      errorText: error,
                    ),
                    onChanged: (_) => setLocal(() => error = null),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Confirm password'),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                FilledButton(
                  onPressed: () {
                    final pwdErr = FormValidators.strongPassword(passwordCtrl.text);
                    if (pwdErr != null) {
                      setLocal(() => error = pwdErr);
                      return;
                    }
                    if (passwordCtrl.text != confirmCtrl.text) {
                      setLocal(() => error = 'Passwords do not match');
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Update'),
                ),
              ],
            );
          },
        );
      },
    );

    final newPassword = passwordCtrl.text;
    passwordCtrl.dispose();
    confirmCtrl.dispose();
    if (ok != true || !mounted) return;

    try {
      final apis = context.read<SettingsApis>();
      await apis.users.update(user.id, {'password': newPassword});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update password. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final org = context.watch<OrgSession>();
    final perms = Permissions(user);
    final name = (user?.name ?? '').trim();
    final email = (user?.email ?? '').trim();
    final role = displayRoleLabelForUi(
      roleName: user?.roleName,
      role: user?.role,
    );
    final initial = name.isEmpty ? 'U' : name.characters.first.toUpperCase();

    return Scaffold(
      extendBody: true,
      appBar: ModernAppBar(
        title: 'Profile',
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refreshing ? null : _refresh,
            icon: _refreshing
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: AppTheme.pagePadding,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppTheme.brandGradient,
                borderRadius: BorderRadius.circular(20),
                boxShadow: AppTheme.softShadow,
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: Colors.white.withValues(alpha: 0.25),
                      child: Text(
                        initial,
                        style: AppTheme.headlineSmall.copyWith(color: Colors.white, fontSize: 28),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty ? 'User' : name,
                            style: AppTheme.titleMedium.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            role,
                            style: AppTheme.bodySmall.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                          ),
                          if (email.isNotEmpty)
                            Text(
                              email,
                              style: AppTheme.bodySmall.copyWith(color: Colors.white.withValues(alpha: 0.75)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _LinkCard(
              icon: Icons.vpn_key_rounded,
              title: 'Change password',
              subtitle: 'Update your sign-in password',
              onTap: _changePassword,
            ),
            _LinkCard(
              icon: Icons.notifications_rounded,
              title: 'Notification preferences',
              subtitle: 'Push alerts and PMS event rules',
              onTap: () => context.push('/notification-preferences'),
            ),
            if (perms.can('organization', 'read') || perms.isSuperAdmin)
              _LinkCard(
                icon: Icons.business_rounded,
                title: 'Organization',
                subtitle: org.organization?['name']?.toString() ?? 'Organisation settings',
                onTap: () => context.push('/pms/settings/organization'),
              ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text('Account status'),
                    subtitle: const Text('Active'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.phone_android_rounded),
                    title: const Text('Device push'),
                    subtitle: Text(
                      context.watch<PushNotificationService>().enabled
                          ? 'Enabled on this device'
                          : 'Off on this device',
                    ),
                    onTap: () => context.push('/notification-preferences'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const ProfileLegalSection(),
          ],
        ),
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: AppIconBadge(icon: icon, color: AppTheme.brand, size: 40, iconSize: 20),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }
}