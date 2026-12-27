import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/data/api/api_client.dart';
import 'package:garage_manager/data/api/token_store.dart';
import 'package:garage_manager/providers/auth_provider.dart';
import 'package:garage_manager/screens/billing/billing_screen.dart';
import 'package:garage_manager/theme/app_theme.dart';
import 'package:garage_manager/utils/date_formatter.dart';
import 'package:garage_manager/widgets/subscription_banner.dart';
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

  testWidgets('free period shows its last day and no plans to buy', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final end = DateTime.now().add(const Duration(days: 90));
    final api = ApiClient(
      baseUrl: 'http://example.com',
      httpClient: MockClient((req) async => req.url.path.contains('/billing')
          ? http.Response(
              '{"plan_tier":"trial","status":"trialing","trial_ends_at":"${end.toUtc().toIso8601String()}","free_until":"${end.toUtc().toIso8601String()}","subscription_status":"cancelled","provider":"razorpay","price_monthly":499,"price_yearly":4990}',
              200,
              headers: {'content-type': 'application/json'},
            )
          : http.Response('no', 404)),
    );
    final auth = AuthProvider(client: api, store: TokenStore());
    api.accessToken = 'tok';
    await auth.selectGarage('7b5b4b5a-4a91-400b-96dd-d8e8d260d1b1');
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Column(
              children: [
                SubscriptionBanner.pill(),
                SubscriptionBanner(),
                Expanded(child: BillingScreen()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('Status: Free'), findsOneWidget);
    expect(find.textContaining('There is nothing to pay'), findsOneWidget);
    expect(find.text('Subscribe'), findsNothing);
    expect(find.text('Free till ${AppDateFormatter.formatShortDate(end)}'), findsOneWidget);
    expect(find.textContaining('After that, choose a plan'), findsNothing); // strip: last 30 days
  });

  testWidgets('free offer without an end date shows no countdown', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final end = DateTime.now().add(const Duration(days: 30));
    final api = ApiClient(
      baseUrl: 'http://example.com',
      httpClient: MockClient((req) async => req.url.path.contains('/billing')
          ? http.Response(
              '{"plan_tier":"trial","status":"trialing","trial_ends_at":"${end.toUtc().toIso8601String()}","free_until":null,"free_open":true,"subscription_status":"cancelled","provider":"razorpay","price_monthly":499,"price_yearly":4990}',
              200,
              headers: {'content-type': 'application/json'},
            )
          : http.Response('no', 404)),
    );
    final auth = AuthProvider(client: api, store: TokenStore());
    api.accessToken = 'tok';
    await auth.selectGarage('7b5b4b5a-4a91-400b-96dd-d8e8d260d1b1');
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Column(
              children: [
                SubscriptionBanner.pill(),
                SubscriptionBanner(),
                Expanded(child: BillingScreen()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('Status: Free'), findsOneWidget);
    expect(find.textContaining('There is nothing to pay'), findsOneWidget);
    expect(find.text('Subscribe'), findsNothing);
    expect(find.text('Free'), findsOneWidget);
    expect(find.textContaining('at least 30 days before'), findsOneWidget);
    expect(find.textContaining('days left'), findsNothing);
  });

  testWidgets('cancelling says charges stop and paid access stays', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final end = DateTime.now().add(const Duration(days: 12));
    var cancelled = false, fail = true, posts = 0;
    final api = ApiClient(
      baseUrl: 'http://example.com',
      httpClient: MockClient((req) async {
        http.Response json(String body, [int code = 200]) =>
            http.Response(body, code, headers: {'content-type': 'application/json'});
        final until = '"${end.toUtc().toIso8601String()}"';
        if (req.url.path.endsWith('/billing/cancel')) {
          posts++;
          if (fail) return json('{"error":{"code":"internal","message":"down"}}', 502);
          cancelled = true;
          return json('{"status":"cancelled","access_until":$until}');
        }
        if (!req.url.path.contains('/billing')) return http.Response('no', 404);
        return json(
          '{"plan_tier":"monthly","status":"active","subscription_status":"${cancelled ? 'cancelled' : 'active'}",'
          '"access_until":${cancelled ? until : 'null'},"provider":"razorpay","price_monthly":499,"price_yearly":4990}',
        );
      }),
    );
    final auth = _OwnerAuth(client: api, store: TokenStore());
    api.accessToken = 'tok';
    await auth.selectGarage('7b5b4b5a-4a91-400b-96dd-d8e8d260d1b1');
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(theme: AppTheme.lightTheme, home: const BillingScreen()),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    Future<void> tapCancel() async {
      await tester.ensureVisible(find.text('Cancel subscription'));
      await tester.tap(find.text('Cancel subscription'));
      await tester.pumpAndSettle();
      expect(find.textContaining('You will not be charged again.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel subscription'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
    }

    await tapCancel();
    expect(posts, 1);
    expect(find.text('Status: Active'), findsOneWidget);
    expect(find.text('Cancel subscription'), findsOneWidget);

    fail = false;
    await tapCancel();
    expect(find.text('Status: Cancelled'), findsOneWidget);
    expect(find.textContaining('Full access until'), findsOneWidget);
    expect(find.text('Cancel subscription'), findsNothing);
  });
}

class _OwnerAuth extends AuthProvider {
  _OwnerAuth({required super.client, required super.store});
  @override
  bool get isOwner => true;
}
