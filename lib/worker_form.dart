import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'store.dart';
import 'ui.dart';

class ContactStaffPage extends StatefulWidget {
  const ContactStaffPage({
    super.key,
    required this.store,
    required this.businessId,
    required this.buildWorkerDetail,
  });
  final BookStore store;
  final int businessId;
  final Widget Function(int workerId) buildWorkerDetail;
  @override
  State<ContactStaffPage> createState() => _ContactStaffPageState();
}

class _ContactStaffPageState extends State<ContactStaffPage> {
  final searchController = TextEditingController();
  List<Map<String, String>> contacts = [];
  bool loading = true;
  bool _addingContact = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void _openManualForm() {
    if (_addingContact) return;
    final store = widget.store;
    final businessId = widget.businessId;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => WorkerForm(store: store, businessId: businessId),
      ),
    );
  }

  Future<void> _addContact(String name, String phone) async {
    if (_addingContact) return;
    final digits = staffPhoneDigits(phone);
    if (digits.isEmpty) {
      notice(context, context.tr('Please enter phone number'));
      return;
    }
    setState(() => _addingContact = true);
    try {
      final workerId = await widget.store.saveWorker(
        Worker(
          businessId: widget.businessId,
          name: name.isEmpty ? digits : name,
          phone: digits,
        ),
        fromContact: true,
      );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final buildDetail = widget.buildWorkerDetail;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => buildDetail(workerId)),
      );
    } catch (error) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        notice(
          context,
          error is StaffContactAlreadyAdded
              ? context.tr('Already Added')
              : friendlyError(error),
        );
      }
    } finally {
      if (mounted) setState(() => _addingContact = false);
    }
  }

  Future<void> load() async {
    if (_addingContact) return;
    if (!loading) setState(() => loading = true);
    List<Map<String, String>>? results;
    try {
      results = await NativeActions.contacts();
    } catch (_) {}
    if (!mounted) return;
    if (results == null) {
      _openManualForm();
      return;
    }
    setState(() {
      contacts = results!;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final search = searchController.text.trim().toLowerCase();
    final visible = contacts
        .where(
          (entry) => ('${entry['name']} ${entry['phone']}')
              .toLowerCase()
              .contains(search),
        )
        .toList();
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xffe0e0e0)),
    );
    return Scaffold(
      backgroundColor: const Color(0xfffafafa),
      appBar: AppBar(
        title: Text(
          context.tr('Add Staff'),
          style: const TextStyle(fontSize: 20),
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Refresh Contacts'),
            onPressed: loading || _addingContact ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 52,
              child: TextField(
                controller: searchController,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 16, color: Colors.black),
                decoration: InputDecoration(
                  hintText: context.tr('Search contacts'),
                  hintStyle: const TextStyle(color: Color(0xff44474f)),
                  fillColor: const Color(0xfff5f5f5),
                  enabledBorder: outline,
                  focusedBorder: outline.copyWith(
                    borderSide: const BorderSide(color: blue, width: 2),
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 52,
                  ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 52,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 22,
                    color: Color(0xff44474f),
                  ),
                  suffixIcon: searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: context.tr('Clear search'),
                          onPressed: () => setState(searchController.clear),
                          icon: const Icon(
                            Icons.close,
                            size: 22,
                            color: Color(0xff44474f),
                          ),
                        ),
                ),
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xffc4c6d0)),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            contacts.isEmpty
                                ? Icons.contacts_outlined
                                : Icons.search_off,
                            color: const Color(0xffbdbdbd),
                            size: 80,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            context.tr(
                              contacts.isEmpty
                                  ? 'No Contacts Available'
                                  : 'No Contacts Found',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (contacts.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              context.tr('Try a different search term'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : _contactList(visible),
          ),
        ],
      ),
      bottomNavigationBar: Material(
        color: Colors.white,
        elevation: 8,
        surfaceTintColor: Colors.transparent,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: BookButton(
              'Manual Add Staff',
              loading || _addingContact ? null : _openManualForm,
              icon: Icons.add,
              height: 52,
              radius: 12,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              elevated: true,
            ),
          ),
        ),
      ),
    );
  }

  Widget _contactList(List<Map<String, String>> visible) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final addedPhones = widget.store.workers
          .where((worker) => worker.businessId == widget.businessId)
          .map((worker) => normalizeStaffPhone(worker.phone))
          .where((phone) => phone.isNotEmpty)
          .toSet();
      return ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final contact = visible[index];
          final name = contact['name']?.trim() ?? '';
          final phone = contact['phone'] ?? '';
          final added = addedPhones.contains(normalizeStaffPhone(phone));
          final phoneText = Text(
            phone,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: added ? const Color(0xffbdbdbd) : muted,
              fontSize: 14,
            ),
          );
          return InkWell(
            onTap: added || _addingContact
                ? null
                : () => _addContact(name, phone),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: ListTile(
                enabled: !added,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                minTileHeight: 72,
                minLeadingWidth: 40,
                horizontalTitleGap: 16,
                leading: ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: added ? const Color(0xffe0e0e0) : blue,
                    foregroundColor: added ? muted : Colors.white,
                    child: name.isEmpty
                        ? const Icon(Icons.person, size: 20)
                        : Text(
                            name.characters.first.toUpperCase(),
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
                title: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: added ? muted : const Color(0xff212121),
                    fontSize: 16,
                    fontWeight: added ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                subtitle: added
                    ? Row(
                        children: [
                          const Icon(
                            Icons.phone,
                            color: Color(0xffbdbdbd),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Expanded(child: phoneText),
                          const SizedBox(width: 8),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xffeeeeee),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text(
                                context.tr('Already Added'),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                  height: 16 / 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : phoneText,
              ),
            ),
          );
        },
      );
    },
  );
}

class WorkerForm extends StatefulWidget {
  const WorkerForm({
    super.key,
    required this.store,
    required this.businessId,
    this.worker,
  });
  final BookStore store;
  final int businessId;
  final Worker? worker;
  @override
  State<WorkerForm> createState() => _WorkerFormState();
}

class _WorkerFormState extends State<WorkerForm> {
  final form = GlobalKey<FormState>();
  late String name = widget.worker?.name ?? '';
  late String phone = widget.worker?.phone ?? '';
  late String salary = _rateText(widget.worker?.salary);
  late String overtime = _rateText(widget.worker?.overtimeRate);
  late String orders = _rateText(widget.worker?.orderRate);
  late String bank = widget.worker?.bank ?? '';
  late SalaryType type = widget.worker?.salaryType ?? SalaryType.daily;
  late int working = widget.worker?.workingDays ?? 127;
  bool advanced = false, showDays = false, busy = false;
  static const weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String _rateText(int? amount) {
    if (amount == null || amount == 0) return '';
    final text = amountText(amount);
    return amount % 100 == 0 ? '$text.0' : text;
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await widget.store.saveWorker(
        Worker(
          id: widget.worker?.id ?? 0,
          businessId: widget.businessId,
          name: name.trim(),
          phone: phone == widget.worker?.phone
              ? phone
              : normalizeStaffPhone(phone),
          salaryType: type,
          salary: parseMoney(salary) ?? 0,
          overtimeRate: parseMoney(overtime) ?? 0,
          orderRate: parseMoney(orders) ?? 0,
          workingDays: working,
          bank: bank.trim(),
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        notice(context, friendlyError(error));
        setState(() => busy = false);
      }
    }
  }

  String? _money(String? value) =>
      value!.trim().isEmpty || parseMoney(value) != null
      ? null
      : context.tr('Please enter a valid amount');
  Widget _pay(
    String label,
    IconData icon,
    String initial,
    String helper,
    ValueChanged<String> change,
  ) => Container(
    decoration: panel(radius: 13),
    margin: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Input(
          label,
          initial: initial,
          icon: icon,
          change: change,
          validate: _money,
          keyboard: const TextInputType.numberWithOptions(decimal: true),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 20, top: 2),
          child: Text(
            context.tr(helper),
            style: const TextStyle(color: Color(0xff454752), fontSize: 12),
          ),
        ),
      ],
    ),
  );

  Widget workingDays() => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: Color(0xffdedede)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => showDays = !showDays),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 15.5, 16, 15.5),
            child: Row(
              children: [
                const Icon(Icons.event_available, color: blue, size: 18),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Working days'),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        working == 127
                            ? context.tr('All days')
                            : [
                                for (
                                  var index = 0;
                                  index < weekdayNames.length;
                                  index++
                                )
                                  if (working & (1 << index) != 0)
                                    context.tr(weekdayNames[index]),
                              ].join(', '),
                        style: const TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
                Icon(
                  showDays ? Icons.expand_less : Icons.expand_more,
                  color: muted,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
        if (showDays)
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 0, 13, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var index = 0; index < weekdayNames.length; index++)
                      Semantics(
                        selected: working & (1 << index) != 0,
                        button: true,
                        child: InkWell(
                          onTap: () => setState(() => working ^= 1 << index),
                          borderRadius: BorderRadius.circular(20),
                          child: Ink(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13.1,
                            ),
                            height: 31,
                            decoration: BoxDecoration(
                              color: working & (1 << index) != 0
                                  ? blue
                                  : const Color(0xffedf1f6),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Align(
                              widthFactor: 1,
                              alignment: Alignment.center,
                              child: Text(
                                context.tr(weekdayNames[index]),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: working & (1 << index) != 0
                                      ? Colors.white
                                      : ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr(
                    'Salary is divided by the working days in each month.',
                  ),
                  style: const TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final editing = widget.worker != null;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          floatingLabelStyle: WidgetStateTextStyle.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.error)
                  ? theme.colorScheme.error
                  : states.contains(WidgetState.focused)
                  ? const Color(0xff425b90)
                  : const Color(0xff454752),
            ),
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xfffafafa),
        appBar: AppBar(
          title: Text(
            context.tr(editing ? 'Edit Staff' : 'Add Staff'),
            style: const TextStyle(fontSize: 14),
          ),
        ),
        body: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
            children: [
              title(context.tr('Basic Information')),
              const SizedBox(height: 16),
              DecoratedBox(
                decoration: panel(radius: 13),
                child: Input(
                  'Staff Name',
                  initial: name,
                  icon: Icons.person,
                  change: (value) => name = value,
                  maxLength: 75,
                  validate: (value) => value!.trim().isEmpty
                      ? context.tr('Please enter staff name')
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              DecoratedBox(
                decoration: panel(radius: 13),
                child: Input(
                  'Phone Number',
                  initial: phone,
                  icon: Icons.phone,
                  change: (value) => phone = value,
                  keyboard: TextInputType.phone,
                  maxLength: 18,
                  validate: (value) {
                    final digits = normalizeStaffPhone(value!);
                    if (digits.isEmpty) {
                      return context.tr('Please enter phone number');
                    }
                    if (digits.length != 10 && value != widget.worker?.phone) {
                      return context.tr(
                        'Please enter a valid 10-digit mobile number',
                      );
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(height: 32),
              title(context.tr('Payment Information')),
              const SizedBox(height: 16),
              DropdownButtonFormField<SalaryType>(
                initialValue: type,
                dropdownColor: const Color(0xfff9f9ff),
                decoration: InputDecoration(
                  labelText: context.tr('Salary Type'),
                  prefixIcon: const Icon(Icons.calendar_today, color: blue),
                ),
                items: SalaryType.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(
                          context.tr(
                            value.name[0].toUpperCase() +
                                value.name.substring(1),
                          ),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => type = value!),
              ),
              const SizedBox(height: 16),
              if (type == SalaryType.monthly) ...[
                workingDays(),
                const SizedBox(height: 16),
              ],
              _pay(
                'Salary Amount',
                Icons.currency_rupee,
                salary,
                'per ${type.name} (Optional)',
                (value) => salary = value,
              ),
              _pay(
                'Overtime Charges',
                Icons.watch_later,
                overtime,
                'Per hour (Optional)',
                (value) => overtime = value,
              ),
              _pay(
                'Per-Order Charge',
                Icons.delivery_dining,
                orders,
                'Charge per order (optional)',
                (value) => orders = value,
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () => setState(() => advanced = !advanced),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      Expanded(child: title(context.tr('Advanced Settings'))),
                      Icon(
                        advanced ? Icons.expand_less : Icons.expand_more,
                        color: blue,
                      ),
                    ],
                  ),
                ),
              ),
              if (advanced) ...[
                const SizedBox(height: 9),
                Input(
                  'Bank Account Number',
                  initial: bank,
                  icon: Icons.account_balance,
                  change: (value) => bank = value,
                  keyboard: TextInputType.number,
                  maxLength: 30,
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 20, top: 2),
                  child: Text(
                    context.tr('(Optional)'),
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: ColoredBox(
          color: Colors.white,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: BookButton(
                editing ? 'Save' : 'Add Staff',
                busy ? null : save,
                height: 55,
                fontSize: 16,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
