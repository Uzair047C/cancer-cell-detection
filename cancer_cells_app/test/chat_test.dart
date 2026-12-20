import 'package:cancer_cells_app/app_scope.dart';
import 'package:cancer_cells_app/config/app_theme.dart';
import 'package:cancer_cells_app/screens/home_screen.dart';
import 'package:cancer_cells_app/services/auth_service.dart';
import 'package:cancer_cells_app/services/chat_controller.dart';
import 'package:cancer_cells_app/services/report_store.dart';
import 'package:cancer_cells_app/services/tumor_classifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('chat tab answers suggestion chips and typed questions',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final auth = AuthService();
    await auth.init();
    auth.continueOffline();

    final chat = ChatController();
    await tester.pumpWidget(
      AppScope(
        auth: auth,
        reports: ReportStore(),
        classifier: TfliteTumorClassifier(),
        chat: chat,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();

    // Open the Chat tab.
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text('medAI Assistant'), findsOneWidget);
    expect(find.text('How can I help?'), findsOneWidget);

    // Tap a suggested prompt.
    await tester.tap(find.text('How does the detection model work?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('128 × 128 RGB'), findsOneWidget);

    // Type a question and send it.
    await tester.enterText(find.byType(TextField), 'Is my data private?');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('never leaves the phone'), findsOneWidget);

    // Clear resets the conversation.
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('How can I help?'), findsOneWidget);
  });
}
