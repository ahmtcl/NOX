import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/crash/crash_reports.dart';
import 'core/firebase/firebase_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.initialize();
  final reports = await CrashReports.start();
  runApp(ProviderScope(
      observers: [if (reports != null) reports], child: const NoxApp()));
}
