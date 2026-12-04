import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'store.dart';
import 'ui.dart';

class CashbookPage extends StatefulWidget {
  const CashbookPage({super.key, required this.store});
  final BookStore store;
  @override
  State<CashbookPage> createState() => _CashbookPageState();
}

class _CashbookPageState extends State<CashbookPage> {
  DateTime month = shiftMonth(DateTime.now(), 0);
  bool saving = false;
  bool _sheetOpen = false;
  ({int businessId, DateTime month, DateTime todayMonth})? _viewInputs;
  WeakReference<List<CashEntry>>? _cashSource;
  late ({
    DateTime month,
    DateTime lastMonth,
    List<CashEntry> entries,
    int income,
    int expense,
  })
  _monthView;
  BookStore get store => widget.store;

  Future<void> open(CashKind kind, [CashEntry? original]) async {
    if (saving || _sheetOpen) return;
    final theme = Theme.of(context);
    _sheetOpen = true;
    final (CashEntry, bool)? result;
    try {
      result = await sheet<(CashEntry, bool)>(
        context,
        Theme(
          data: theme.copyWith(
            inputDecorationTheme: theme.inputDecorationTheme.copyWith(
              floatingLabelStyle: const TextStyle(color: Color(0xff454751)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffbdbdbd)),
              ),
            ),
          ),
          child: TransactionSheet(
            businessId: store.selected.id,
            startingKind: kind,
            original: original,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 11, 20, 20),
        bottomSafeArea: false,
        motion: referenceSheetMotion,
      );
    } finally {
      _sheetOpen = false;
    }
    if (result == null || !mounted) return;
    setState(() => saving = true);
    try {
      if (result.$2) {
        await store.removeCash(result.$1);
      } else {
        await store.saveCash(result.$1);
        if (mounted) month = shiftMonth(result.$1.date, 0);
      }
    } catch (error) {
      if (mounted) notice(context, friendlyError(error));
    } finally {
      _viewInputs = null;
      if (mounted) setState(() => saving = false);
    }
  }

  void _updateMonthView(int businessId) {
    final input = (
      businessId: businessId,
      month: month,
      todayMonth: shiftMonth(DateTime.now(), 0),
    );
    final cash = store.cash;
    if (_viewInputs == input && identical(_cashSource?.target, cash)) return;

    int monthIndex(DateTime date) => date.year * 12 + date.month;
    var lastMonthIndex = monthIndex(input.todayMonth);
    var lastMonth = input.todayMonth;
    for (final entry in cash) {
      if (entry.businessId != businessId) continue;
      final index = monthIndex(entry.date);
      if (index > lastMonthIndex) {
        lastMonthIndex = index;
        lastMonth = shiftMonth(entry.date, 0);
      }
    }
    final visibleMonth = month.isAfter(lastMonth) ? lastMonth : month;
    final visibleIndex = monthIndex(visibleMonth);
    final entries = <CashEntry>[];
    var income = 0, expense = 0;
    for (final entry in cash) {
      if (entry.businessId != businessId ||
          monthIndex(entry.date) != visibleIndex) {
        continue;
      }
      entries.add(entry);
      if (entry.kind == CashKind.income) {
        income += entry.amount;
      } else {
        expense += entry.amount;
      }
    }
    _monthView = (
      month: visibleMonth,
      lastMonth: lastMonth,
      entries: entries,
      income: income,
      expense: expense,
    );
    _viewInputs = input;
    // Do not retain a superseded ledger while Cashbook is offstage.
    _cashSource = WeakReference(cash);
  }

  @override
  Widget build(BuildContext context) {
    final businessId = store.selected.id;
    _updateMonthView(businessId);
    final (:month, :lastMonth, :entries, :income, :expense) = _monthView;
    final dayLabels = <int, String>{};
    String? monthLabel;
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: entries.isEmpty ? 0 : 16),
            child: CustomScrollView(
              key: PageStorageKey(('cashbook', businessId, month)),
              primary: false,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      entries.isEmpty ? 12 : 24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        title(context.tr('Monthly Overview'), size: 16),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            for (final (label, value, icon, color) in [
                              (
                                'Income',
                                income,
                                Icons.trending_up_rounded,
                                green,
                              ),
                              (
                                'Expense',
                                expense,
                                Icons.trending_down_rounded,
                                red,
                              ),
                              (
                                'Balance',
                                income - expense,
                                Icons.account_balance_rounded,
                                lightBlue,
                              ),
                            ]) ...[
                              if (label != 'Income') const SizedBox(width: 8),
                              Expanded(
                                child: SummaryTile(
                                  label,
                                  rupees(value),
                                  icon,
                                  color,
                                  height: 92,
                                  valueSize: 16,
                                  labelSize: 11,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 9),
                        MonthBar(
                          month,
                          (delta) => setState(
                            () => this.month = shiftMonth(month, delta),
                          ),
                          allowNext: month.isBefore(lastMonth),
                        ),
                      ],
                    ),
                  ),
                ),
                if (entries.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.receipt_long_outlined,
                            size: 58,
                            color: Color(0xffdcdcdc),
                          ),
                          const SizedBox(height: 13),
                          Text(
                            context.tr('No transactions yet'),
                            style: const TextStyle(color: muted, fontSize: 16),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            context.tr('Add income or expense to get started'),
                            style: const TextStyle(
                              color: Colors.black38,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: DecoratedSliver(
                      decoration: panel(radius: 12),
                      sliver: SliverMainAxisGroup(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Container(
                              decoration: const BoxDecoration(
                                color: Color(0xffe6edf7),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(12),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 16,
                                    child: title(context.tr('Date'), size: 14),
                                  ),
                                  Expanded(
                                    flex: 57,
                                    child: title(
                                      context.tr('Description'),
                                      size: 14,
                                    ),
                                  ),
                                  Expanded(
                                    flex: 27,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: title(
                                        context.tr('Amount'),
                                        size: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverList.builder(
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              final positive = entry.kind == CashKind.income;
                              final color = positive
                                  ? const Color(0xff21852a)
                                  : const Color(0xffe81919);
                              return Material(
                                color: Colors.white,
                                child: InkWell(
                                  onTap: () => open(entry.kind, entry),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 11,
                                    ),
                                    decoration: index == entries.length - 1
                                        ? null
                                        : const BoxDecoration(
                                            border: Border(
                                              bottom: BorderSide(
                                                color: Color(0xffededed),
                                              ),
                                            ),
                                          ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          flex: 16,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              title(
                                                dayLabels.putIfAbsent(
                                                  entry.date.day,
                                                  () => context.formatDate(
                                                    entry.date,
                                                    'dd',
                                                  ),
                                                ),
                                                size: 17,
                                                color: ink,
                                              ),
                                              Text(
                                                monthLabel ??= context
                                                    .formatDate(
                                                      entry.date,
                                                      'MMM',
                                                    ),
                                                style: const TextStyle(
                                                  color: muted,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          flex: 57,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                entry.description,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w500,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              Text(
                                                context.tr(
                                                  positive
                                                      ? 'Income'
                                                      : 'Expense',
                                                ),
                                                style: TextStyle(
                                                  color: positive ? green : red,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          flex: 27,
                                          child: Align(
                                            alignment: Alignment.centerRight,
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: title(
                                                '${positive ? '+' : '-'}${rupees(entry.amount)}',
                                                size: 16,
                                                color: color,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          const SliverFillRemaining(
                            hasScrollBody: false,
                            child: SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: BookButton(
                  'Income',
                  saving ? null : () => open(CashKind.income),
                  color: green,
                  icon: Icons.add,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: BookButton(
                  'Expense',
                  saving ? null : () => open(CashKind.expense),
                  color: red,
                  icon: Icons.remove,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class TransactionSheet extends StatefulWidget {
  const TransactionSheet({
    super.key,
    required this.businessId,
    required this.startingKind,
    this.original,
  });
  final int businessId;
  final CashKind startingKind;
  final CashEntry? original;
  @override
  State<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<TransactionSheet> {
  final form = GlobalKey<FormState>();
  late DateTime date = calendarDay(widget.original?.date ?? DateTime.now());
  late CashKind kind = widget.startingKind;
  late String description = widget.original?.description ?? '';
  late String amount = widget.original == null
      ? ''
      : amountText(widget.original!.amount);
  bool amountChanged = false;
  bool get editing => widget.original != null;
  int? get actualAmount =>
      editing && !amountChanged ? widget.original!.amount : parseMoney(amount);

  @override
  Widget build(BuildContext context) => Form(
    key: form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          context.tr(editing ? 'Edit Transaction' : 'Add Transaction'),
          size: 20,
          color: ink,
        ),
        const SizedBox(height: 20),
        if (editing) ...[
          Row(
            children: [
              Expanded(
                child: _TransactionKindButton(
                  label: 'Income',
                  icon: Icons.trending_up,
                  color: green,
                  tint: const Color(0xffedf7ed),
                  selected: kind == CashKind.income,
                  onTap: () => setState(() => kind = CashKind.income),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TransactionKindButton(
                  label: 'Expense',
                  icon: Icons.trending_down,
                  color: red,
                  tint: const Color(0xfffeeceb),
                  selected: kind == CashKind.expense,
                  onTap: () => setState(() => kind = CashKind.expense),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        Input(
          'Description',
          initial: description,
          icon: Icons.description,
          iconColor: const Color(0xff454751),
          outlineColor: const Color(0xff7b7e86),
          change: (value) => description = value,
          maxLength: 180,
          validate: (value) => value!.trim().isEmpty
              ? context.tr('Please enter a description')
              : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            labelText: context.tr('Amount'),
            prefixIcon: const Icon(
              Icons.currency_rupee,
              color: Color(0xff454751),
              size: 23,
            ),
            prefixText: editing ? '₹ ' : null,
            prefixStyle: const TextStyle(color: Color(0xff454751)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xff7b7e86)),
            ),
          ),
          onChanged: (value) {
            amount = value;
            amountChanged = true;
          },
          validator: (_) => (actualAmount ?? 0) > 0
              ? null
              : context.tr('Please enter a valid amount'),
        ),
        const SizedBox(height: 16),
        dateField(context, null, date, () async {
          final today = calendarDay(DateTime.now());
          final chosen = await pickDate(
            context,
            date.isAfter(today) ? today : date,
            lastDate: today,
          );
          if (chosen != null && mounted) setState(() => date = chosen);
        }, ledgerStyle: true),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xff425b90),
                    side: const BorderSide(color: Color(0xff7b7e86)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  child: Text(context.tr('Cancel')),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: BookButton(
                editing ? 'Update Transaction' : 'Add Transaction',
                () {
                  if (!form.currentState!.validate()) return;
                  final originalDate = widget.original?.date;
                  final retainsSavedDate =
                      originalDate != null && date == calendarDay(originalDate);
                  if (!retainsSavedDate &&
                      date.isAfter(calendarDay(DateTime.now()))) {
                    notice(context, 'Select today or an earlier date.');
                    return;
                  }
                  Navigator.pop(context, (
                    CashEntry(
                      id: widget.original?.id ?? 0,
                      businessId: widget.businessId,
                      date: date,
                      description: description.trim(),
                      amount: actualAmount!,
                      kind: kind,
                    ),
                    false,
                  ));
                },
                padding: 7,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        if (editing)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: TextButton.icon(
              onPressed: () async {
                final delete = await showDialog<bool>(
                  context: context,
                  barrierColor: Colors.black54,
                  builder: (dialogContext) => AlertDialog(
                    backgroundColor: const Color(0xffe8e7ee),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                    title: Text(context.tr('Delete Transaction')),
                    content: Text(
                      context.tr(
                        'Are you sure you want to delete this transaction?',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xff425b90),
                        ),
                        child: Text(context.tr('Cancel')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        style: TextButton.styleFrom(foregroundColor: red),
                        child: Text(context.tr('Delete')),
                      ),
                    ],
                  ),
                );
                if (delete == true && context.mounted) {
                  Navigator.pop(context, (widget.original!, true));
                }
              },
              style: TextButton.styleFrom(foregroundColor: red),
              icon: const Icon(Icons.delete_outline),
              label: Text(context.tr('Delete Transaction')),
            ),
          ),
      ],
    ),
  );
}

class _TransactionKindButton extends StatelessWidget {
  const _TransactionKindButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.tint,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color, tint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? color : muted;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: selected
          ? BorderSide(color: color, width: 2)
          : const BorderSide(color: Color(0xffe0e0e0)),
    );
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? tint : const Color(0xfff5f5f5),
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: selected ? 48 : 46),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: foreground),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      context.tr(label),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
