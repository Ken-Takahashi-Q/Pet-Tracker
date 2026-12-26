import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/billing/revenuecat_service.dart';
import 'core/widgets/home_widget_sync_service.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
  ]);
  await Future.wait([
    RevenueCatConfig.initialize(
      initialUserId: FirebaseAuth.instance.currentUser?.uid,
    ),
    registerHomeWidgetCallback(),
  ]);
  runApp(const ProviderScope(child: PetTrackerApp()));
}
