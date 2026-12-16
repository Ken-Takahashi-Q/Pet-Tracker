import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/theme_provider.dart';
import '../data/remote/firestore_sync_service.dart';
import 'router.dart';

/// Root Material 3 application widget for the local-first pet care journal.
class PetTrackerApp extends ConsumerWidget {
  const PetTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(firestoreSyncProvider);
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final language = ref.watch(languageProvider);
    final use24Hour = ref.watch(use24HourFormatProvider);
    final isThai = language == AppLanguage.th;

    return MaterialApp.router(
      title: 'Pet Tracker',
      debugShowCheckedModeBanner: false,
      locale: language.locale,
      supportedLocales: const [Locale('en'), Locale('th')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.lightTheme(isThai: isThai),
      darkTheme: AppTheme.darkTheme(isThai: isThai),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return BackdropGroup(
          child: MediaQuery(
            data: mq.copyWith(alwaysUse24HourFormat: use24Hour),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}
