import 'package:flutter/widgets.dart';

import 'services/auth_service.dart';
import 'services/chat_controller.dart';
import 'services/report_store.dart';
import 'services/tumor_classifier.dart';

/// Provides the app-wide service instances to the widget tree.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.auth,
    required this.reports,
    required this.classifier,
    required this.chat,
    required super.child,
  });

  final AuthService auth;
  final ReportStore reports;
  final TumorClassifier classifier;
  final ChatController chat;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in widget tree');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      auth != oldWidget.auth ||
      reports != oldWidget.reports ||
      classifier != oldWidget.classifier ||
      chat != oldWidget.chat;
}
