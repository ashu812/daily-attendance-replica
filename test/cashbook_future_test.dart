import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:staff_book/cashbook.dart';
import 'package:staff_book/model.dart';
import 'package:staff_book/store.dart';
import 'package:staff_book/ui.dart';

class _CashStore extends ChangeNotifier implements BookStore {
  @override
  List<CashEntry> cash = [];

  @override
  Business get selected => const Business(1, 'QA business');

  @override
  Future<void> saveCash(CashEntry entry) async {
    cash.removeWhere((saved) => saved.id == entry.id);
    cash.add(entry);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final dateFormat = DateFormat('dd MMM yyyy');
  final monthFormat = DateFormat('MMMM yyyy');
  final nextMonth = find.byWidgetPredicate(
    (widget) => widget is IconButton && widget.tooltip == 'Next month',
  );
  final picker = find.byType(CalendarDatePicker);
  final fields = find.byType(TextFormField);

  Future<void> openCashbook(WidgetTester tester, _CashStore store) async {
    await initializeDateFormatting('en');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 950);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: bookTheme(),
        home: Scaffold(body: CashbookPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new Cashbook entries stop at today and retain exact paise', (
    tester,
  ) async {
    final today = calendarDay(DateTime.now());
    final store = _CashStore()
      ..cash.add(
        CashEntry(
          id: 7,
          businessId: 2,
          date: DateTime(today.year, today.month + 1, 15),
          description: 'Different business',
          amount: 900,
          kind: CashKind.income,
        ),
      );
    await openCashbook(tester, store);
    expect(tester.widget<IconButton>(nextMonth).onPressed, isNull);

    await tester.tap(find.widgetWithText(BookButton, 'Income'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(0), 'Receipt');
    await tester.enterText(fields.at(1), '1000.50');
    await tester.tap(find.text(dateFormat.format(today)));
    await tester.pumpAndSettle();

    expect(tester.widget<CalendarDatePicker>(picker).lastDate, today);
    final pickerNextMonth = find.descendant(
      of: picker,
      matching: find.widgetWithIcon(IconButton, Icons.chevron_right),
    );
    expect(tester.widget<IconButton>(pickerNextMonth).onPressed, isNull);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(BookButton, 'Add Transaction'));
    await tester.pumpAndSettle();
    final receipt = store.cash.singleWhere((entry) => entry.businessId == 1);
    expect(receipt.date, today);
    expect(receipt.amount, 100050);
  });

  testWidgets('saved future entries can be reopened and corrected', (
    tester,
  ) async {
    final today = calendarDay(DateTime.now());
    final future = DateTime(today.year, today.month + 1, 15);
    final store = _CashStore()
      ..cash.add(
        CashEntry(
          id: 6,
          businessId: 1,
          date: future,
          description: 'Previously saved receipt',
          amount: 12345,
          kind: CashKind.income,
        ),
      );
    await openCashbook(tester, store);

    expect(find.text(monthFormat.format(today)), findsOneWidget);
    expect(tester.widget<IconButton>(nextMonth).onPressed, isNotNull);
    await tester.tap(nextMonth);
    await tester.pumpAndSettle();
    expect(find.text(monthFormat.format(future)), findsOneWidget);
    expect(tester.widget<IconButton>(nextMonth).onPressed, isNull);

    await tester.tap(find.text('Previously saved receipt'));
    await tester.pumpAndSettle();
    expect(find.text('123.45'), findsOneWidget);
    await tester.enterText(fields.at(0), 'Edited receipt');
    await tester.tap(find.widgetWithText(BookButton, 'Update Transaction'));
    await tester.pumpAndSettle();
    expect(store.cash.single.date, future);
    expect(store.cash.single.amount, 12345);

    await tester.tap(find.text('Edited receipt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(dateFormat.format(future)));
    await tester.pumpAndSettle();
    expect(tester.widget<CalendarDatePicker>(picker).initialDate, today);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(BookButton, 'Update Transaction'));
    await tester.pumpAndSettle();

    expect(store.cash.single.date, today);
    expect(store.cash.single.amount, 12345);
    expect(find.text('Edited receipt'), findsOneWidget);
    expect(tester.widget<IconButton>(nextMonth).onPressed, isNull);
  });
}
