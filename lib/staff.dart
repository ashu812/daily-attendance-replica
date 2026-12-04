import 'package:material_ui/material_ui.dart';

import 'attendance.dart';
import 'model.dart';
import 'settings.dart';
import 'store.dart';
import 'ui.dart';
import 'worker_form.dart';

Future<void> chooseBusiness(BuildContext context, BookStore store) async {
  final edit = await sheet<({Business? account})>(
    context,
    Builder(
      builder: (pickerContext) {
        void edit([Business? business]) =>
            Navigator.pop(pickerContext, (account: business));

        return ListenableBuilder(
          listenable: store,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: title(context.tr('Select Account'), color: ink)),
              const SizedBox(height: 16),
              for (final business in store.businesses) ...[
                InkWell(
                  onTap: () async {
                    await store.setPreference('business', '${business.id}');
                    if (pickerContext.mounted) Navigator.pop(pickerContext);
                  },
                  child: SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 48,
                          child: Icon(
                            business.id == store.selected.id
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: const Color(0xff425b90),
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            business.name == 'Business Name'
                                ? context.tr(business.name)
                                : business.name,
                            style: TextStyle(
                              color: business.id == store.selected.id
                                  ? blue
                                  : ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 16),
                          child: SizedBox(
                            width: 40,
                            height: 32,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0xfff5f5f5),
                                side: const BorderSide(
                                  color: Color(0xffdddddd),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(7),
                                ),
                              ),
                              icon: const Icon(Icons.edit, size: 15),
                              tooltip: context.tr('Edit Account'),
                              onPressed: () => edit(business),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xffe8e8e8),
                ),
              ],
              InkWell(
                onTap: edit,
                child: SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Icon(
                          Icons.add_circle_outline,
                          color: blue,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        context.tr('Add Account'),
                        style: const TextStyle(
                          color: blue,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
    padding: const EdgeInsets.fromLTRB(16, 11, 16, 24),
    motion: referenceSheetMotion,
  );
  if (edit == null || !context.mounted) return;

  final name = await showDialog<String>(
    context: context,
    barrierColor: const Color(0xca000000),
    builder: (_) => _BusinessNameDialog(business: edit.account),
  );
  if (name == null || !context.mounted) return;
  try {
    await store.businessName(name, id: edit.account?.id);
  } catch (error) {
    if (context.mounted) notice(context, friendlyError(error));
  }
}

class _BusinessNameDialog extends StatefulWidget {
  const _BusinessNameDialog({this.business});

  final Business? business;

  @override
  State<_BusinessNameDialog> createState() => _BusinessNameDialogState();
}

class _BusinessNameDialogState extends State<_BusinessNameDialog> {
  final form = GlobalKey<FormState>();
  late String name = widget.business?.name ?? '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
    constraints: BoxConstraints(
      minWidth: MediaQuery.sizeOf(context).width - 64,
    ),
    backgroundColor: const Color(0xffe8e7ee),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    titlePadding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
    contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
    actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
    title: Text(
      context.tr(widget.business == null ? 'Add Account' : 'Edit Account'),
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: ink,
      ),
    ),
    content: Theme(
      data: Theme.of(context).copyWith(
        inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
          hintStyle: const TextStyle(color: Color(0xffbdbdbd)),
          floatingLabelStyle: const TextStyle(color: Color(0xff425b90)),
        ),
      ),
      child: Form(
        key: form,
        child: Input(
          'Account Name',
          initial: name,
          change: (value) => name = value,
          autoFocus: true,
          maxLength: 60,
          icon: Icons.person_outline,
          hint: 'Enter account name',
          validate: (value) => value!.trim().isEmpty
              ? context.tr('Please enter a business name')
              : null,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          context.tr('Cancel'),
          style: const TextStyle(color: Color(0xff425b90)),
        ),
      ),
      BookButton(
        'Save',
        () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, name.trim());
          }
        },
        fontSize: 13,
        padding: 25.5,
      ),
    ],
  );
}

class StaffHome extends StatelessWidget {
  const StaffHome({super.key, required this.store});
  final BookStore store;
  void _add(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          ContactStaffPage(store: store, businessId: store.selected.id),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final workers = store.staff;
    if (workers.isEmpty) {
      return LayoutBuilder(
        builder: (context, space) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: space.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 150,
                      height: 150,
                      decoration: const BoxDecoration(
                        color: Color(0xffe8ecf0),
                        shape: BoxShape.circle,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const Icon(
                            Icons.people_rounded,
                            size: 78,
                            color: Color(0xffa2bcd9),
                          ),
                          Positioned(
                            right: 30,
                            bottom: 30,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(
                                color: blue,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x500751aa),
                                    blurRadius: 12,
                                    offset: Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 26,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    Text(
                      context.tr('Start Managing Your Workforce'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: blue,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        height: 1.43,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.tr(
                        'Add your first staff to begin tracking\nattendance and managing payments',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: muted,
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 32),
                    BookButton(
                      'Add Your First Staff',
                      () => _add(context),
                      icon: Icons.person_add_rounded,
                      fontSize: 16,
                      height: 51,
                      padding: 25,
                      elevated: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final needsBackup = store.snapshots.isEmpty;
    final firstWorkerIndex = needsBackup ? 1 : 0;
    final workerPositions = <int, int>{
      for (var index = 0; index < workers.length; index++)
        workers[index].id: index + firstWorkerIndex,
    };
    return Stack(
      children: [
        ListView.builder(
          key: PageStorageKey(('staff', store.selected.id)),
          primary: false,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 83),
          itemCount: workers.length + firstWorkerIndex,
          findChildIndexCallback: (key) {
            if (key is ValueKey<int>) return workerPositions[key.value];
            return needsBackup && key == const ValueKey('staff-backup')
                ? 0
                : null;
          },
          itemBuilder: (context, index) {
            if (needsBackup && index == 0) {
              return Padding(
                key: const ValueKey('staff-backup'),
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: const Color(0xfff98305),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => BackupPage(store: store),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: Colors.white24,
                            foregroundColor: Colors.white,
                            radius: 18,
                            child: Icon(Icons.cloud_off_outlined, size: 18),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr('Backup Your Data'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  context.tr(
                                    "You haven't backed up yet. Tap to backup now",
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }
            final worker = workers[index - firstWorkerIndex];
            return _WorkerCard(worker, store, key: ValueKey(worker.id));
          },
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: BookButton(
            'Add Staff',
            () => _add(context),
            icon: Icons.person_add_rounded,
            height: 55,
            radius: 15,
            elevated: true,
          ),
        ),
      ],
    );
  }
}

class _WorkerCard extends StatelessWidget {
  const _WorkerCard(this.worker, this.store, {required super.key});
  final Worker worker;
  final BookStore store;

  Future<bool> _confirmDelete(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        barrierColor: Colors.black54,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xffe8e7ee),
          title: Text(context.tr('Delete Staff')),
          content: Text(
            '${context.tr('Are you sure you want to delete')} ${worker.name}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xff425b90),
              ),
              child: Text(context.tr('Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                context.tr('Delete'),
                style: const TextStyle(color: red),
              ),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Material(
      color: Colors.white,
      elevation: 1,
      borderRadius: BorderRadius.circular(9),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => WorkerDetail(store: store, workerId: worker.id),
          ),
        ),
        leading: CircleAvatar(
          radius: 21,
          backgroundColor: blue,
          foregroundColor: Colors.white,
          child: Text(
            worker.name.isEmpty
                ? '?'
                : worker.name.characters.first.toUpperCase(),
          ),
        ),
        title: Text(
          worker.name,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        subtitle: Row(
          children: [
            const Icon(Icons.phone, size: 12),
            const SizedBox(width: 4),
            Expanded(
              child: Text(worker.phone, style: const TextStyle(fontSize: 13)),
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          tooltip: context.tr('Show menu'),
          color: const Color(0xffededf4),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          onSelected: (action) async {
            if (action == 'edit') {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => WorkerForm(
                    store: store,
                    businessId: worker.businessId,
                    worker: worker,
                  ),
                ),
              );
            } else if (await _confirmDelete(context)) {
              try {
                await store.removeWorker(worker);
              } catch (error) {
                if (context.mounted) notice(context, friendlyError(error));
              }
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'edit',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                minLeadingWidth: 16,
                horizontalTitleGap: 8,
                dense: true,
                leading: const Icon(
                  Icons.edit,
                  size: 16,
                  color: Color(0xff454752),
                ),
                title: Text(context.tr('Edit')),
              ),
            ),
            PopupMenuItem(
              value: 'delete',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                minLeadingWidth: 16,
                horizontalTitleGap: 8,
                dense: true,
                textColor: red,
                leading: const Icon(Icons.delete, size: 16, color: red),
                title: Text(context.tr('Delete')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
