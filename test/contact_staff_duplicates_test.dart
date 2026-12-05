import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:staff_book/attendance.dart';
import 'package:staff_book/model.dart';
import 'package:staff_book/store.dart';
import 'package:staff_book/ui.dart';
import 'package:staff_book/worker_form.dart';

class _ContactStore extends ChangeNotifier implements BookStore {
  _ContactStore(this.workers);

  @override
  List<Worker> workers;
  var nextWorkerId = 3;
  int contactImports = 0;

  @override
  Future<int> saveWorker(Worker worker, {bool fromContact = false}) async {
    if (fromContact) contactImports++;
    final id = worker.id == 0 ? nextWorkerId++ : worker.id;
    workers.removeWhere((entry) => entry.id == id);
    workers.add(Worker.fromRow({...worker.toRow(), 'id': id}));
    notifyListeners();
    return id;
  }

  @override
  Worker? worker(int id) =>
      workers.where((entry) => entry.id == id).firstOrNull;

  @override
  DayRecord record(int workerId, DateTime date) =>
      DayRecord(workerId: workerId, date: date);

  @override
  Iterable<DayRecord> days(int workerId, DateTime start, DateTime end) => [];

  @override
  Future<void> removeWorker(Worker worker) async {
    workers.remove(worker);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'contacts open staff immediately and Salary edits the same staff',
    (tester) async {
      await initializeDateFormatting('en');
      const localWorker = Worker(
        id: 1,
        businessId: 1,
        name: 'Existing staff',
        phone: '0000000001',
      );
      const otherWorker = Worker(
        id: 2,
        businessId: 2,
        name: 'Other business staff',
        phone: '0000000003',
      );
      const contactName = 'Test contact';
      const existingPhone = '+91 00000-00001';
      const differentPhone = '0000000002';
      const otherBusinessPhone = '0000000003';
      final store = _ContactStore([localWorker, otherWorker]);
      addTearDown(store.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(430, 780);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(NativeActions.channel, (call) async {
        expect(call.method, 'contacts');
        return const [
          {'name': contactName, 'phone': existingPhone},
          {'name': contactName, 'phone': differentPhone},
          {'name': 'Other business contact', 'phone': otherBusinessPhone},
        ];
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(NativeActions.channel, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: bookTheme(),
          home: ContactStaffPage(
            store: store,
            businessId: 1,
            buildWorkerDetail: (id) => WorkerDetail(store: store, workerId: id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ListTile tile(String phone) =>
          tester.widget<ListTile>(find.widgetWithText(ListTile, phone));

      expect(find.text('Already Added'), findsOneWidget);
      expect(tile(existingPhone).enabled, isFalse);
      expect(tile(differentPhone).enabled, isTrue);
      expect(tile(otherBusinessPhone).enabled, isTrue);
      await tester.tap(find.text(existingPhone));
      await tester.pumpAndSettle();
      expect(find.byType(WorkerDetail), findsNothing);
      expect(store.contactImports, 0);

      await store.removeWorker(localWorker);
      await tester.pumpAndSettle();
      expect(find.text('Already Added'), findsNothing);
      expect(tile(existingPhone).enabled, isTrue);

      await tester.tap(find.text(existingPhone));
      await tester.pumpAndSettle();
      final detail = tester.widget<WorkerDetail>(find.byType(WorkerDetail));
      expect(store.contactImports, 1);
      expect(store.worker(detail.workerId)!.name, contactName);
      expect(store.worker(detail.workerId)!.phone, '910000000001');
      expect(store.worker(detail.workerId)!.salary, 0);
      expect(find.byType(WorkerForm), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Salary'));
      await tester.pumpAndSettle();
      final form = tester.widget<WorkerForm>(find.byType(WorkerForm));
      expect(form.worker!.id, detail.workerId);
      await tester.enterText(find.byType(TextFormField).at(2), '650');
      await tester.tap(find.widgetWithText(BookButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkerForm), findsNothing);
      expect(store.worker(detail.workerId)!.salary, 65000);
      expect(store.worker(detail.workerId)!.phone, '910000000001');
      expect(store.workers, hasLength(2));
    },
  );
}
