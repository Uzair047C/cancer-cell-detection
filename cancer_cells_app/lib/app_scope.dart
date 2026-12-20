import 'package:flutter/widgets.dart';

import 'services/auth_service.dart';
import 'services/report_store.dart';
import 'services/settings_store.dart';
import 'services/vlm_service.dart';

/// Provides the app-wide service instances to the widget tree.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.auth,
    required this.settings,
    required this.reports,
    required this.vlm,
    required super.child,
  });

  final AuthService auth;
  final SettingsStore settings;
  final ReportStore reports;
  final VlmService vlm;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in widget tree');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      auth != oldWidget.auth ||
      settings != oldWidget.settings ||
      reports != oldWidget.reports ||
      vlm != oldWidget.vlm;
}
