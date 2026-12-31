import 'package:example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
  });

  Finder tooltip(String text) => find.byTooltip(text);

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(const TodoApp());
    await tester.pumpAndSettle();
  }

  /// Closes the app and forgets everything held in memory.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    SharedPreferences.resetStatic();
  }

  Future<void> add(WidgetTester tester, String title) async {
    await tester.enterText(find.byType(TextField), title);
    await tester.tap(tooltip('Add'));
    await tester.pumpAndSettle();
  }

  testWidgets('a todo is still there after a restart', (tester) async {
    await open(tester);
    await add(tester, 'Buy milk');
    // Closes before the 500 ms auto-save has run.
    await close(tester);
    await open(tester);
    expect(find.text('Buy milk'), findsOneWidget);
  });

  testWidgets('a todo is stored right away, even if the app is then killed', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.tap(tooltip('Add'));
    await tester.pump(const Duration(milliseconds: 10));
    // A killed app disposes nothing, so look at the storage itself.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('todos'), contains('Buy milk'));
  });

  testWidgets('toggled and deleted todos stay that way after a restart', (
    tester,
  ) async {
    await open(tester);
    await add(tester, 'Buy milk');
    await add(tester, 'Call mum');
    expect(find.text('2 open'), findsOneWidget);

    await tester.tap(find.text('Buy milk'));
    await tester.pumpAndSettle();
    expect(find.text('1 open'), findsOneWidget);

    await tester.tap(tooltip('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('Call mum'), findsNothing);
    expect(find.text('0 open'), findsOneWidget);

    await close(tester);
    await open(tester);
    expect(find.text('Call mum'), findsNothing);
    final tile = tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
    expect(tile.value, isTrue);
  });

  testWidgets('blank input adds nothing', (tester) async {
    await open(tester);
    await add(tester, '   ');
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('0 open'), findsOneWidget);
  });

  testWidgets('adding is disabled until loading has finished', (tester) async {
    await tester.pumpWidget(const TodoApp());
    IconButton button() => tester.widget(
      find.ancestor(
        of: find.byIcon(Icons.add),
        matching: find.byType(IconButton),
      ),
    );
    expect(button().onPressed, isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

    await tester.pumpAndSettle();
    expect(button().onPressed, isNotNull);
  });

  testWidgets(
    'unreadable stored data shows a message and the app still works',
    (tester) async {
      SharedPreferences.setMockInitialValues({'todos': 'not json'});
      await open(tester);
      expect(find.text('Saved todos could not be read.'), findsOneWidget);

      await add(tester, 'New');
      expect(find.text('New'), findsOneWidget);
      expect(find.text('Saved todos could not be read.'), findsNothing);
    },
  );
}
