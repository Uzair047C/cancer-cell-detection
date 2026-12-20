import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'services/auth_service.dart';
import 'services/report_store.dart';
import 'services/settings_store.dart';
import 'services/vlm_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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
