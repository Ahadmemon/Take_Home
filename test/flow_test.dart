import 'package:field_visits/visits.dart';
import 'package:field_visits/visits_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'visits_test.dart' show MemoryStore, FlakyEndpoint;

void main() {
  testWidgets('log a visit and see its pending status', (tester) async {
    final controller = VisitController(MemoryStore(), FlakyEndpoint());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: VisitsPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Today’s visits'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('No visits yet'), 250);
    expect(find.text('No visits yet'), findsOneWidget);

    await tester.tap(find.text('Log a visit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Riverside Market',
    );
    await tester.tap(find.text('Follow-up'));
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'Return on Friday',
    );
    final formList = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      find.text('Save visit'),
      250,
      scrollable: formList,
    );
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Riverside Market'), 250);
    expect(find.text('Riverside Market'), findsOneWidget);
    expect(find.text('Return on Friday'), findsOneWidget);
    expect(find.text('Pending sync'), findsOneWidget);
    expect(controller.visits.single.outcome, VisitOutcome.followUp);
  });

  testWidgets('validates required fields before saving a visit', (
    tester,
  ) async {
    final store = MemoryStore();
    final controller = VisitController(store, FlakyEndpoint());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: VisitsPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Log a visit'));
    await tester.pumpAndSettle();
    final formList = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      find.text('Save visit'),
      250,
      scrollable: formList,
    );
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Enter a shop name'),
      -250,
      scrollable: formList,
    );
    expect(find.text('Enter a shop name'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Add a short note'),
      250,
      scrollable: formList,
    );
    expect(find.text('Add a short note'), findsOneWidget);
    expect(store.rows, isEmpty);
  });

  testWidgets('retry transitions a pending visit to synced', (tester) async {
    final store = MemoryStore();
    final endpoint = FlakyEndpoint();
    final controller = VisitController(store, endpoint);
    addTearDown(controller.dispose);
    await controller.log(
      'Corner Bakery',
      VisitOutcome.completed,
      'Delivered order',
    );

    await tester.pumpWidget(
      MaterialApp(home: VisitsPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 awaiting sync'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    endpoint.failing = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('All changes synced'), findsOneWidget);
    expect(find.text('Synced'), findsOneWidget);
    expect(endpoint.attempts, hasLength(2));
    expect(endpoint.attempts.first, endpoint.attempts.last);
  });

  testWidgets('renders injected clock date and lazily scrolls large lists', (
    tester,
  ) async {
    final store = MemoryStore();
    final day = DateTime(2025, 6, 10, 9, 30);
    for (var i = 0; i < 40; i++) {
      await store.insert(
        Visit(
          id: 'visit-$i',
          shop: 'Shop $i',
          outcome: VisitOutcome.completed,
          note: 'Checked shelf $i',
          createdAt: day.add(Duration(minutes: i)),
          synced: true,
        ),
      );
    }
    final controller = VisitController(
      store,
      FlakyEndpoint(),
      clock: () => day,
    );
    addTearDown(controller.dispose);
    await controller.refresh();

    await tester.pumpWidget(
      MaterialApp(home: VisitsPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tuesday, June 10, 2025'), findsOneWidget);
    expect(find.text('40 visits logged'), findsOneWidget);
    expect(find.text('Shop 39'), findsNothing);

    await tester.scrollUntilVisible(find.text('Shop 39'), 350);
    expect(find.text('Shop 39'), findsOneWidget);
  });
}
