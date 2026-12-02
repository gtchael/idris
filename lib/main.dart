import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final options = DefaultFirebaseOptions.currentPlatformOrNull;
  if (options != null) {
    try {
      await Firebase.initializeApp(options: options);
    } catch (e) {
      debugPrint('Firebase init error: $e');
    }
  }
  runApp(
    const ProviderScope(
      child: IdrisApp(),
    ),
  );
}
