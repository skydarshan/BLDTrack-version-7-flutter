import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';

class AppUpdateRequiredScreen extends StatelessWidget {
  const AppUpdateRequiredScreen({
    super.key,
    required this.info,
    this.message,
  });

  final AppUpdateRequiredInfo info;
  final String? message;

  Future<void> _openStore() async {
    final uri = Uri.tryParse(info.storeUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: AppTheme.pagePadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Icon(Icons.system_update_alt_rounded, size: 72, color: AppTheme.primary),
                const SizedBox(height: 24),
                Text(
                  'Update required',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                Text(
                  message ??
                      'A newer version of the app is required. Please update to continue.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.muted, height: 1.4),
                ),
                if (info.minVersion != null || info.latestVersion != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    [
                      if (info.minVersion != null) 'Minimum: ${info.minVersion}',
                      if (info.latestVersion != null) 'Latest: ${info.latestVersion}',
                    ].join(' · '),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: AppTheme.muted),
                  ),
                ],
                const Spacer(),
                FilledButton(
                  onPressed: _openStore,
                  child: const Text('Open app store'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}