import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_manager/data/mock/mock_garage_repository.dart';
import 'package:garage_manager/main.dart';

void main() {
  testWidgets('NT Garage App loads the home screen', (WidgetTester tester) async {
    // Repository seam: boot the mock shell directly so the test never touches
    // ApiClient, AuthProvider.init or secure storage (no network).
    await tester.pumpWidget(NTGarageApp(repository: MockGarageRepository()));
    await tester.pumpAndSettle();

    expect(find.text('NT Garage & Body Shop'), findsWidgets);

    // Home leads with search and the BookServiceCard (single start-work entry).
    expect(find.text('Search plate, phone or customer'), findsOneWidget);
    expect(find.text('Quick bill'), findsOneWidget);
    expect(find.text('New job'), findsOneWidget);
    expect(find.text('Start bill'), findsOneWidget);
    // Premium Home stacks hero + Start work above the fold; money tiles and
    // workshop sit below the default test viewport — scroll before asserting.
    await tester.scrollUntilVisible(
      find.text('Collected today'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Collected today'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('In the workshop'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('In the workshop'), findsOneWidget);
    // Bring the search field back into view for the search flow below.
    await tester.scrollUntilVisible(
      find.byType(TextField),
      -300,
      scrollable: find.byType(Scrollable).first,
    );

    // Template sections stay deleted; duplicate Home CTAs stay deleted.
    expect(find.text('Workshop Modules'), findsNothing);
    expect(find.text('Book a Service'), findsNothing);
    expect(find.text('New job card'), findsNothing);

    // Searching a plate lists the vehicle.
    await tester.enterText(find.byType(TextField).first, 'MH 02');
    await tester.pumpAndSettle();
    expect(find.text('MH 02 CZ 4421'), findsOneWidget);
    expect(find.text('Quick bill'), findsNothing);
  });
}
