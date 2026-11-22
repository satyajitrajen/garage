import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/data/api/api_client.dart';
import 'package:garage_manager/data/api/token_store.dart';
import 'package:garage_manager/providers/auth_provider.dart';
import 'package:garage_manager/screens/billing/billing_screen.dart';
import 'package:garage_manager/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('BillingScreen renders after fetch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var billingHits = 0;
    final api = ApiClient(
      baseUrl: 'http://example.com',
      httpClient: MockClient((req) async {
        // ignore: avoid_print
        print('REQ ${req.method} ${req.url}');
        if (req.url.path.contains('/billing')) {
          billingHits++;
          return http.Response(
            '{"plan_tier":"trial","status":"trialing","trial_ends_at":"2026-12-06T15:31:32.405291+05:30","current_period_end":null,"subscription_status":"trialing","provider_subscription_id":"","provider":"razorpay","apple_product_monthly":"m","apple_product_yearly":"y","razorpay_key_id":"","price_monthly":499,"price_yearly":4999}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('no', 404);
      }),
    );

    final auth = AuthProvider(client: api, store: TokenStore());
    api.accessToken = 'tok';
    await auth.selectGarage('7b5b4b5a-4a91-400b-96dd-d8e8d260d1b1');

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const BillingScreen(),
        ),
      ),
    );
    await tester.pump();
    // Allow futures
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    final texts = tester.allWidgets.whereType<Text>().map((t) => t.data).whereType<String>().toList();
    // ignore: avoid_print
    print('billingHits=$billingHits texts=$texts');
    // ignore: avoid_print
    print('loading indicator: ${find.byType(CircularProgressIndicator).evaluate().length}');
    // ignore: avoid_print
    print('Subscription title: ${find.text('Subscription').evaluate().length}');

    expect(billingHits, greaterThan(0));
    expect(find.textContaining('Status'), findsWidgets);
  });
}
