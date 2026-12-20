import 'package:cancer_cells_app/app_scope.dart';
import 'package:cancer_cells_app/config/app_theme.dart';
import 'package:cancer_cells_app/screens/auth_screen.dart';
import 'package:cancer_cells_app/services/auth_service.dart';
import 'package:cancer_cells_app/services/report_store.dart';
import 'package:cancer_cells_app/services/settings_store.dart';
import 'package:cancer_cells_app/services/vlm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('auth screen shows offline setup card when Firebase is not '
      'configured', (tester) async {
    final auth = AuthService();
    await auth.init(); // placeholder config -> no Firebase call

    await tester.pumpWidget(
      AppScope(
        auth: auth,
        settings: SettingsStore(),
        reports: ReportStore(),
        vlm: VlmService(),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const AuthScreen(),
        ),
      ),
    );

    expect(find.text('Firebase sign-in not configured'), findsOneWidget);
    expect(find.text('Continue offline'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue offline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue offline'));
    await tester.pump();

    expect(auth.isSignedIn, isTrue);
    expect(auth.isOffline, isTrue);
    expect(auth.ownerId, 'local');
  });
}
