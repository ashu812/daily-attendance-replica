import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:staff_book/cashbook.dart';
import 'package:staff_book/main.dart';
import 'package:staff_book/model.dart';
import 'package:staff_book/settings.dart';
import 'package:staff_book/store.dart';
import 'package:staff_book/ui.dart';

class _NavigationStore extends ChangeNotifier implements BookStore {
  @override
  Business selected = const Business(1, 'First business');
  int staffReads = 0;
  int cashReads = 0;

  @override
  List<Worker> get staff {
    staffReads++;
    return const [];
  }

  @override
  List<CashEntry> get cash {
    cashReads++;
    return const [];
  }

  @override
  List<DbRow> get snapshots => const [];

  @override
  String preference(String key, String fallback) => fallback;

  void refresh() => notifyListeners();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _openHome(WidgetTester tester, _NavigationStore store) async {
  await initializeDateFormatting('en');
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(430, 780);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: bookTheme(),
      home: BookHome(
        store: store,
        onSignOut: () async {},
        showTrialAfterSignIn: false,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _navigationTab(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.selected != null,
  ),
);

Future<void> _selectTab(WidgetTester tester, String label) async {
  await tester.tap(_navigationTab(label));
  await tester.pumpAndSettle();
}

Color _indicatorColor(WidgetTester tester, String label) {
  final decoration =
      tester
              .widget<DecoratedBox>(
                find.descendant(
                  of: _navigationTab(label),
                  matching: find.byType(DecoratedBox),
                ),
              )
              .decoration
          as BoxDecoration;
  return decoration.color!;
}

void main() {
  testWidgets('tabs mount on demand and only the active tab refreshes data', (
    tester,
  ) async {
    final store = _NavigationStore();
    await _openHome(tester, store);

    expect(find.byType(CashbookPage, skipOffstage: false), findsNothing);
    expect(find.byType(SettingsPage, skipOffstage: false), findsNothing);
    final initialStaffReads = store.staffReads;
    await _selectTab(tester, 'Staff');
    expect(store.staffReads, initialStaffReads);

    await _selectTab(tester, 'Cashbook');
    final staffReads = store.staffReads;
    final cashReads = store.cashReads;
    expect(cashReads, greaterThan(0));
    store.refresh();
    await tester.pumpAndSettle();
    expect(store.cashReads, greaterThan(cashReads));
    expect(store.staffReads, staffReads);

    await _selectTab(tester, 'Staff');
    expect(store.staffReads, greaterThan(staffReads));
  });

  testWidgets(
    'tab scroll survives switching and a new business resets Cashbook',
    (tester) async {
      final store = _NavigationStore();
      await _openHome(tester, store);

      await _selectTab(tester, 'Settings');
      final settings = find.byType(SettingsPage);
      final scrollable = find.descendant(
        of: settings,
        matching: find.byType(Scrollable),
      );
      await tester.drag(scrollable, const Offset(0, -430));
      await tester.pumpAndSettle();
      final offset = tester.state<ScrollableState>(scrollable).position.pixels;
      expect(offset, greaterThan(0));

      await _selectTab(tester, 'Cashbook');
      final now = DateTime.now();
      final format = DateFormat('MMMM yyyy');
      final currentMonth = format.format(now);
      final earlierMonth = format.format(DateTime(now.year, now.month - 1));
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text(earlierMonth), findsOneWidget);

      await _selectTab(tester, 'Settings');
      expect(tester.state<ScrollableState>(scrollable).position.pixels, offset);
      store.selected = const Business(2, 'Second business');
      store.refresh();
      await tester.pumpAndSettle();

      await _selectTab(tester, 'Cashbook');
      expect(find.text(currentMonth), findsOneWidget);
      expect(find.text(earlierMonth), findsNothing);
    },
  );

  testWidgets('tab content switches immediately through a pale crossfade', (
    tester,
  ) async {
    await _openHome(tester, _NavigationStore());

    await tester.tap(_navigationTab('Cashbook'));
    await tester.pump();
    expect(find.byType(CashbookPage), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_indicatorColor(tester, 'Staff'), pale.withValues(alpha: 0.5));
    expect(_indicatorColor(tester, 'Cashbook'), pale.withValues(alpha: 0.5));

    await tester.tap(_navigationTab('Settings'));
    await tester.pump();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byType(CashbookPage), findsNothing);
    await tester.pumpAndSettle();

    expect(_indicatorColor(tester, 'Staff'), pale.withValues(alpha: 0));
    expect(_indicatorColor(tester, 'Cashbook'), pale.withValues(alpha: 0));
    expect(_indicatorColor(tester, 'Settings'), pale);
  });
}
