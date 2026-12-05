import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:staff_book/model.dart';
import 'package:staff_book/store.dart';
import 'package:staff_book/ui.dart';
import 'package:staff_book/worker_form.dart';

class _ContactStore extends ChangeNotifier implements BookStore {
  _ContactStore(this.workers);

  @override
  List<Worker> workers;

  @override
  Future<void> removeWorker(Worker worker) async {
    workers.remove(worker);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('only matching phones in this business are marked added', (
    tester,
  ) async {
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
        home: ContactStaffPage(store: store, businessId: 1),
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
    expect(find.byType(WorkerForm), findsNothing);

    await store.removeWorker(localWorker);
    await tester.pumpAndSettle();
    expect(find.text('Already Added'), findsNothing);
    expect(tile(existingPhone).enabled, isTrue);

    await tester.tap(find.text(existingPhone));
    await tester.pumpAndSettle();
    final form = tester.widget<WorkerForm>(find.byType(WorkerForm));
    expect(form.pickedName, contactName);
    expect(form.pickedPhone, existingPhone);
  });
}
