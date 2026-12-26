import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';

const String kPrivacyPolicyUrl = 'https://pettracker.highbridge.work/privacy/';

/// Opens the privacy policy in the system browser.
class PrivacyPolicyLink extends ConsumerWidget {
  const PrivacyPolicyLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    return Center(
      child: TextButton(
        onPressed: () async {
          final messenger = ScaffoldMessenger.maybeOf(context);
          var opened = false;
          try {
            opened = await launchUrl(
              Uri.parse(kPrivacyPolicyUrl),
              mode: LaunchMode.externalApplication,
            );
          } catch (_) {
            opened = false;
          }
          if (!opened) {
            messenger?.showSnackBar(
              const SnackBar(content: Text(kPrivacyPolicyUrl)),
            );
          }
        },
        child: Text(s.privacyPolicy),
      ),
    );
  }
}
