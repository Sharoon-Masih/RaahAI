import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme_extension.dart';

/// Tap-to-call phone link widget with optional WhatsApp direct action.
class PhoneLink extends StatelessWidget {
  const PhoneLink({
    super.key,
    required this.phoneNumber,
    this.label,
    this.showWhatsApp = false,
  });

  final String phoneNumber;
  final String? label;
  final bool showWhatsApp;

  Future<void> _makePhoneCall(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: cleanPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse('https://wa.me/$cleanPhone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final primary = theme.colorScheme.primary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Call phone number $phoneNumber',
          child: InkWell(
            onTap: () => _makePhoneCall(phoneNumber),
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.phone_outlined, size: 16, color: primary),
                    const SizedBox(width: 6),
                    Text(
                      label != null ? '$label: $phoneNumber' : phoneNumber,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: primary,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: primary.withOpacity(0.5),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showWhatsApp) ...[
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            color: appTheme.statusApproved,
            tooltip: 'WhatsApp $phoneNumber',
            visualDensity: VisualDensity.standard,
            onPressed: () => _openWhatsApp(phoneNumber),
          ),
        ],
      ],
    );
  }
}
