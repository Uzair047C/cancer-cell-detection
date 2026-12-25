import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app.dart';
import 'app_scope.dart';
import 'services/auth_service.dart';
import 'services/chat_controller.dart';
import 'services/nvidia_service.dart';
import 'services/report_store.dart';
import 'services/tumor_classifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load Firebase / Google OAuth values from the `.env` asset (see
  // .env.example). Fall back to `.env.example` so fresh clones still run.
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
  final reports = ReportStore();
  final classifier = TfliteTumorClassifier();
  final chat = ChatController(nvidia: NvidiaService());

  await reports.load();
  unawaited(auth.init());

  runApp(
    AppScope(
      auth: auth,
      reports: reports,
      classifier: classifier,
      chat: chat,
      child: const CancerCellsApp(),
    ),
  );
}
