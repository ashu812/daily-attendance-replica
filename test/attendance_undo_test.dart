import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:staff_book/attendance.dart';
import 'package:staff_book/model.dart';
import 'package:staff_book/store.dart';
import 'package:staff_book/ui.dart';

class _AttendanceStore extends ChangeNotifier implements BookStore {
  _AttendanceStore(this.saved);

  static const staffMember = Worker(
    id: 1,
    businessId: 1,
    name: 'Attendance QA',
    phone: '',
    salary: 100000,
  );

  DayRecord? saved;

  @override
  Worker? worker(int id) => id == staffMember.id ? staffMember : null;

  @override
  DayRecord record(int workerId, DateTime date) {
    final day = saved;
    if (day?.workerId == workerId && day?.date == date) return day!;
    return DayRecord(workerId: workerId, date: date);
  }

  @override
  Iterable<DayRecord> days(int workerId, DateTime start, DateTime end) {
    final day = saved;
    return day != null &&
            day.workerId == workerId &&
            inRange(day.date, start, end)
        ? [day]
        : const [];
  }

  @override
  Future<void> saveDay(DayRecord day) async {
    saved = day.isEmpty ? null : day;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('clearing a half-day offers Undo and restores the exact record', (
    tester,
  ) async {
    await initializeDateFormatting('en');
    final original = DayRecord(
      workerId: _AttendanceStore.staffMember.id,
      date: shiftMonth(DateTime.now(), 0),
      status: Attendance.present,
      units: 0.5,
      checkIn: '09:00',
      checkOut: '13:00',
      note: 'Half-day fixture',
    );
    final store = _AttendanceStore(original);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 780);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: bookTheme(),
        home: WorkerDetail(store: store, workerId: original.workerId),
      ),
    );
    await tester.pumpAndSettle();

    final halfDay = find.text('0.5P');
    expect(halfDay, findsOneWidget);
    await tester.tap(halfDay);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(store.saved, isNull);
    expect(halfDay, findsNothing);
    expect(find.textContaining('Attendance cleared'), findsOneWidget);
    final undo = find.widgetWithText(SnackBarAction, 'Undo');
    expect(undo.hitTestable(), findsOneWidget);

    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(store.saved?.toRow(), original.toRow());
    expect(halfDay, findsOneWidget);
  });
}
