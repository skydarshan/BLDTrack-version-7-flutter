import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_legal_urls.dart';
import '../theme/app_theme.dart';

Future<void> openLegalUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) {
    await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
  }
}

Future<void> openSupportEmail() async {
  final uri = Uri(
    scheme: 'mailto',
    path: AppLegalUrls.supportEmail,
    queryParameters: const {'subject': 'BldTrack support'},
  );
  await launchUrl(uri);
}

/// Privacy / terms footer for auth screens (Play policy visibility).
class AuthLegalFooter extends StatelessWidget {
  const AuthLegalFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final muted = Colors.white.withValues(alpha: 0.88);
    final linkStyle = TextStyle(
      color: Colors.white,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      fontSize: 12,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Text(
            'By continuing you agree to our Terms and Privacy Policy.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: [
              TextButton(
                onPressed: () => openLegalUrl(AppLegalUrls.termsOfService),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: Colors.white,
                ),
                child: Text('Terms', style: linkStyle),
              ),
              Text('·', style: TextStyle(color: muted)),
              TextButton(
                onPressed: () => openLegalUrl(AppLegalUrls.privacyPolicy),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: Colors.white,
                ),
                child: Text('Privacy', style: linkStyle),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ProfileLegalSection extends StatelessWidget {
  const ProfileLegalSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openLegalUrl(AppLegalUrls.privacyPolicy),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of service'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openLegalUrl(AppLegalUrls.termsOfService),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.person_remove_outlined),
            title: const Text('Delete account'),
            subtitle: const Text('Request account and data deletion'),
            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
            onTap: () => openLegalUrl(AppLegalUrls.accountDeletion),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.mail_outline_rounded),
            title: const Text('Contact support'),
            subtitle: Text(AppLegalUrls.supportEmail),
            onTap: openSupportEmail,
          ),
        ],
      ),
    );
  }
}

/// Compact inline link for settings areas.
class LegalTextButton extends StatelessWidget {
  const LegalTextButton({
    super.key,
    required this.label,
    required this.url,
  });

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => openLegalUrl(url),
      child: Text(label, style: const TextStyle(color: AppTheme.brand)),
    );
  }
}