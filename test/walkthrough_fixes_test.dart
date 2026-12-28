import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/data/api/api_client.dart';
import 'package:garage_manager/data/api/token_store.dart';
import 'package:garage_manager/providers/auth_provider.dart';
import 'package:garage_manager/screens/billing/billing_screen.dart';
import 'package:garage_manager/screens/team/members_screen.dart';
import 'package:garage_manager/theme/app_theme.dart';
import 'package:garage_manager/utils/permissions.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a paid garage is never offered a second plan', () {
    Map<String, dynamic> plan(
      String status,
      String id, [
      String provider = 'razorpay',
    ]) => {
      'subscription_status': status,
      'provider_subscription_id': id,
      'provider': provider,
    };
    expect(hasLivePlan(plan('active', 'sub_1')), isTrue);
    expect(hasLivePlan(plan('active', 'tx-1', 'apple')), isTrue);
    expect(hasLivePlan(plan('past_due', 'tx-1', 'apple')), isTrue);
    expect(hasLivePlan(plan('trialing', 'sub_1')), isFalse);
    expect(hasLivePlan(plan('cancelled', 'sub_1')), isFalse);
    expect(hasLivePlan(plan('active', '')), isFalse);
    expect(hasLivePlan(null), isFalse);

    // A failed Razorpay renewal can be replaced from the iPhone app.
    expect(hasLivePlan(plan('past_due', 'sub_1')), isFalse);
    expect(outsidePaymentFailed(plan('past_due', 'sub_1')), isTrue);
    expect(outsidePaymentFailed(plan('past_due', 'tx-1', 'apple')), isFalse);
    expect(outsidePaymentFailed(plan('active', 'sub_1')), isFalse);
    expect(outsidePaymentFailed(plan('past_due', '')), isFalse);
    expect(outsidePaymentFailed(null), isFalse);
  });

  test('email and name fields switch autocorrect off', () {
    for (final f in Directory('lib/screens').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i].trim();
        if (l != 'keyboardType: TextInputType.emailAddress,' &&
            l != 'textCapitalization: TextCapitalization.words,') {
          continue;
        }
        final near = lines
            .sublist((i - 6).clamp(0, i), (i + 8).clamp(0, lines.length))
            .join('\n');
        expect(near, contains('autocorrect: false'), reason: '${f.path}:$i');
      }
    }
  });

  testWidgets('team member sheet stays below the notch and can be closed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    const gid = '7b5b4b5a-4a91-400b-96dd-d8e8d260d1b1';
    var patches = 0;
    var fail = false;
    final member = {
      'user_id': 'u2',
      'name': 'Meena',
      'email': 'meena@garage.test',
      'role': 'staff',
      'is_active': true,
      'permissions': Permissions.defaultStaff,
    };
    final api = ApiClient(
      baseUrl: 'http://example.com',
      httpClient: MockClient((req) async {
        if (req.method == 'PATCH' && fail) {
          return http.Response(
            jsonEncode({
              'error': {'code': 'conflict', 'message': 'not now'},
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.method == 'PATCH') patches++;
        final body = req.method == 'PATCH'
            ? member
            : {
                'items': req.url.path.endsWith('/members') ? [member] : [],
              };
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    )..accessToken = 'tok';
    final auth = AuthProvider(client: api, store: TokenStore());
    await auth.selectGarage(gid);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MembersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> open() async {
      await tester.tap(find.text('Meena'));
      await tester.pumpAndSettle();
      expect(find.text('Save permissions'), findsOneWidget);
    }

    await open();
    expect(
      tester.getTopLeft(find.byType(BottomSheet)).dy,
      greaterThanOrEqualTo(59),
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Save permissions'), findsNothing);

    await open();
    await tester.ensureVisible(find.text('Save permissions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save permissions'));
    await tester.pumpAndSettle();
    expect(patches, 1);
    expect(find.text('Save permissions'), findsNothing);

    // Any failed action is explained in the sheet, where it can be seen.
    fail = true;
    await open();
    await tester.ensureVisible(find.text('Deactivate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate'));
    await tester.pumpAndSettle();
    expect(find.text('Not now'), findsOneWidget); // not in a snack bar too
    expect(find.text('Deactivate'), findsOneWidget);
    final message = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Not now'),
    );
    expect(message.hitTestable(), findsOneWidget);
  });
}
