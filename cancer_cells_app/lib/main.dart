import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app.dart';
import 'app_scope.dart';
import 'services/auth_service.dart';
import 'services/report_store.dart';
import 'services/settings_store.dart';
import 'services/vlm_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load credentials and endpoints from the `.env` asset (see .env.example).
  // Fall back to `.env.example` if `.env` is missing so fresh clones still run.
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    try {
      await dotenv.load(fileName: '.env.example');
    } catch (_) {
      // Neither file is available — AppConfig falls back to its defaults.
    }
  }

  final auth = AuthService();
  final settings = SettingsStore();
  final reports = ReportStore();
  final vlm = VlmService();

  await Future.wait([settings.load(), reports.load()]);
  unawaited(auth.init());

  runApp(
    AppScope(
      auth: auth,
      settings: settings,
      reports: reports,
      vlm: vlm,
      child: const CancerCellsApp(),
    ),
  );
}
