import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/providers/auth_provider.dart';
import 'package:garage_manager/screens/settings/delete_account_dialog.dart';
import 'package:garage_manager/screens/settings/deletion_pending_screen.dart';
import 'package:garage_manager/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget home) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: MaterialApp(theme: AppTheme.lightTheme, home: home),
      ),
    );
  }

  testWidgets('delete account says that online charges stop', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDeleteAccountDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('subscription is cancelled when you ask'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    // Let the fonts finish loading, which schedules one more frame.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('pending deletion says the subscription does not restart', (
    tester,
  ) async {
    await pump(tester, DeletionPendingScreen(deleteAt: DateTime(2027, 1, 3)));
    expect(find.textContaining('does not restart'), findsOneWidget);
    expect(find.text('Cancel deletion'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Let the fonts finish loading, which schedules one more frame.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  });
}
