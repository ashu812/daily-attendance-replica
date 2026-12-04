import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'ui.dart';

Widget _dateTitle(
  BuildContext context,
  String heading,
  DateTime date, {
  Color color = ink,
  double titleGap = 5,
  double detailsGap = 22,
  double dateSize = 14,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    title(context.tr(heading), size: 20, color: color),
    SizedBox(height: titleGap),
    Text(
      context.formatDate(date, 'dd MMMM yyyy'),
      style: TextStyle(color: muted, fontSize: dateSize),
    ),
    SizedBox(height: detailsGap),
  ],
);

Widget _buttons(
  BuildContext context,
  String action,
  VoidCallback save, {
  Color color = blue,
}) => Row(
  children: [
    Expanded(
      child: BookButton('Cancel', () => Navigator.pop(context), outlined: true),
    ),
    const SizedBox(width: 12),
    Expanded(child: BookButton(action, save, color: color)),
  ],
);

class PresentEditor extends StatefulWidget {
  const PresentEditor({super.key, required this.day});
  final DayRecord day;
  @override
  State<PresentEditor> createState() => _PresentEditorState();
}

class _PresentEditorState extends State<PresentEditor> {
  static const options = [
    (0.5, '½'),
    (1.0, 'P'),
    (1.5, '1½P'),
    (2.0, '2P'),
    (3.0, '3P'),
    (3.5, '3½P'),
    (4.0, '4P'),
  ];
  late double units = widget.day.units > 0 ? widget.day.units : 1.0;
  late String checkIn = widget.day.checkIn;
  late String checkOut = widget.day.checkOut;
  late String notes = widget.day.note;
  Future<void> pick(bool starting) async {
    final initial = starting ? checkIn : checkOut;
    final parts = initial.split(':');
    final result = await showTimePicker(
      context: context,
      barrierColor: Colors.black54,
      initialTime: parts.length == 2
          ? TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]))
          : TimeOfDay.now(),
    );
    if (result == null || !mounted) return;
    final label =
        '${result.hour.toString().padLeft(2, '0')}:${result.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (starting) {
        checkIn = label;
      } else {
        checkOut = label;
      }
    });
  }

  Widget _time(bool starting, String label, String value, Color color) =>
      Expanded(
        child: InkWell(
          onTap: () => pick(starting),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.black26),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(starting ? Icons.login : Icons.logout, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(label),
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                      Text(
                        value.isEmpty ? '--:--' : value,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _dateTitle(
        context,
        'Mark Present',
        widget.day.date,
        titleGap: 8,
        detailsGap: 24,
      ),
      Row(
        children: [
          _time(true, 'Check In', checkIn, green),
          const SizedBox(width: 12),
          _time(false, 'Check Out', checkOut, red),
        ],
      ),
      const SizedBox(height: 16),
      Text(
        context.tr('Attendance Type'),
        style: const TextStyle(
          fontSize: 13,
          color: muted,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 9),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final choice in options)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () => setState(() => units = choice.$1),
                  borderRadius: BorderRadius.circular(11),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: 68,
                    height: 66,
                    decoration: BoxDecoration(
                      color: units == choice.$1 ? green : Colors.white,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: units == choice.$1 ? green : Colors.black26,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        title(
                          choice.$2,
                          size: 17,
                          color: units == choice.$1 ? Colors.white : muted,
                        ),
                        Text(
                          '${choice.$1.toStringAsFixed(1)}x',
                          style: TextStyle(
                            fontSize: 10,
                            color: units == choice.$1 ? Colors.white : muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 17),
      Input(
        'Notes',
        initial: notes,
        change: (value) => notes = value,
        maxLines: 2,
        maxLength: 500,
        iconColor: const Color(0xff454751),
        outlineColor: const Color(0xff7b7e86),
      ),
      const SizedBox(height: 24),
      _buttons(
        context,
        'Mark Present',
        () => Navigator.pop(
          context,
          widget.day.copyWith(
            status: Attendance.present,
            units: units,
            note: notes.trim(),
            checkIn: checkIn,
            checkOut: checkOut,
          ),
        ),
        color: green,
      ),
      const SizedBox(height: 30),
    ],
  );
}

enum DayEdit { overtime, orders, adjustment }

class DayEditor extends StatefulWidget {
  const DayEditor({
    super.key,
    required this.day,
    required this.worker,
    required this.mode,
  });
  final DayRecord day;
  final Worker worker;
  final DayEdit mode;
  @override
  State<DayEditor> createState() => _DayEditorState();
}

class _DayEditorState extends State<DayEditor> {
  static const _orderSurface = Color(0xfff3f3fa);
  static const _deduction = Color(0xffe53935);
  static const _fieldOutline = Color(0xff6e727d);
  final form = GlobalKey<FormState>();
  late String hours = (widget.day.overtime ~/ 60).toString();
  late String minutes = (widget.day.overtime % 60).toString();
  late String count = widget.day.orders == 0 ? '' : '${widget.day.orders}';
  late String orderRate = widget.day.orderRate == null
      ? ''
      : amountText(widget.day.orderRate!);
  late String amount = widget.day.adjustment == 0
      ? '0'
      : amountText(widget.day.adjustment);
  late String notes = widget.day.adjustmentNotes;
  late bool deduction = widget.day.adjustmentKind == AdjustmentKind.deduction;

  String? integer(String? value, int limit) {
    if (value!.trim().isEmpty) return null;
    final n = int.tryParse(value);
    return n == null || n < 0 || n > limit
        ? context.tr('Enter a valid number')
        : null;
  }

  String? money(String? value) =>
      value!.trim().isEmpty || parseMoney(value) != null
      ? null
      : context.tr('Please enter a valid amount');

  void save() {
    if (!form.currentState!.validate()) return;
    final day = widget.day;
    final DayRecord result;
    switch (widget.mode) {
      case DayEdit.overtime:
        final duration =
            (int.tryParse(hours) ?? 0) * 60 + (int.tryParse(minutes) ?? 0);
        final wasOnlyOvertime = day.status == Attendance.overtime;
        final shouldMarkPresent =
            duration > 0 && day.status != Attendance.present;
        result = day.copyWith(
          overtime: duration,
          status: shouldMarkPresent
              ? Attendance.overtime
              : wasOnlyOvertime
              ? Attendance.unmarked
              : day.status,
          units: shouldMarkPresent
              ? 1
              : wasOnlyOvertime
              ? 0
              : day.units,
        );
      case DayEdit.orders:
        result = day.copyWith(
          orders: int.tryParse(count) ?? 0,
          orderRate: parseMoney(orderRate),
          clearOrderRate: orderRate.trim().isEmpty,
        );
      case DayEdit.adjustment:
        result = day.copyWith(
          adjustment: parseMoney(amount) ?? 0,
          adjustmentNotes: notes.trim(),
          adjustmentKind: deduction
              ? AdjustmentKind.deduction
              : AdjustmentKind.advance,
        );
    }
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final moneyKeyboard = const TextInputType.numberWithOptions(decimal: true);
    final isOrder = widget.mode == DayEdit.orders;
    final heading = switch (widget.mode) {
      DayEdit.overtime => 'Overtime Hours',
      DayEdit.orders => 'Punch Orders',
      DayEdit.adjustment => 'Advance / Deduction',
    };
    final orderCount = int.tryParse(count) ?? 0;
    final theme = Theme.of(context);
    return Theme(
      data: isOrder
          ? theme.copyWith(
              inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                fillColor: _orderSurface,
                floatingLabelStyle: const TextStyle(color: Color(0xff425b90)),
              ),
            )
          : theme,
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _dateTitle(
              context,
              heading,
              widget.day.date,
              color: widget.mode == DayEdit.orders ? blue : ink,
              titleGap: widget.mode == DayEdit.orders ? 4 : 8,
              detailsGap: switch (widget.mode) {
                DayEdit.adjustment => 16,
                DayEdit.orders => 20,
                DayEdit.overtime => 24,
              },
              dateSize: isOrder ? 13 : 14,
            ),
            if (widget.mode == DayEdit.overtime)
              Row(
                children: [
                  Expanded(
                    child: Input(
                      'Hours',
                      initial: hours,
                      change: (value) => hours = value,
                      validate: (value) => integer(value, 999),
                      keyboard: TextInputType.number,
                      autoFocus: true,
                      outlineColor: _fieldOutline,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Input(
                      'Minutes',
                      initial: minutes,
                      change: (value) => minutes = value,
                      validate: (value) => integer(value, 59),
                      keyboard: TextInputType.number,
                      outlineColor: _fieldOutline,
                    ),
                  ),
                ],
              )
            else if (widget.mode == DayEdit.orders) ...[
              Input(
                'Order Count',
                initial: count,
                change: (value) => setState(() => count = value),
                validate: (value) => integer(value, 999999),
                keyboard: TextInputType.number,
                icon: Icons.delivery_dining,
                autoFocus: true,
                hint: 'Enter order count',
                outlineColor: _fieldOutline,
              ),
              const SizedBox(height: 15),
              Input(
                'Per-Order Charge',
                initial: orderRate,
                change: (value) => setState(() => orderRate = value),
                validate: money,
                keyboard: moneyKeyboard,
                icon: Icons.currency_rupee,
                outlineColor: _fieldOutline,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 5, 0, 14),
                child: Text(
                  context.tr('Overrides the default for this day'),
                  style: const TextStyle(
                    color: Color(0xff454752),
                    fontSize: 12,
                  ),
                ),
              ),
              if (orderCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 13),
                  child: Text(
                    '${context.tr('Order Earnings')}  ($orderCount × ${rupees(parseMoney(orderRate) ?? widget.worker.orderRate)})'
                    '   ${rupees(orderCount * (parseMoney(orderRate) ?? widget.worker.orderRate))}',
                    style: const TextStyle(
                      color: green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ] else ...[
              _adjustmentChoices(),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: amount,
                onChanged: (value) => amount = value,
                validator: money,
                keyboardType: moneyKeyboard,
                autofocus: true,
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  labelText: context.tr('Amount'),
                  prefixText: deduction ? '- ₹ ' : '₹ ',
                  prefixStyle: const TextStyle(color: Color(0xff454752)),
                  floatingLabelStyle: const TextStyle(color: Color(0xff425b90)),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _fieldOutline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: deduction ? _deduction : blue,
                      width: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Input(
                'Notes',
                initial: notes,
                change: (value) => notes = value,
                maxLines: 2,
                maxLength: 500,
                outlineColor: _fieldOutline,
              ),
            ],
            const SizedBox(height: 23),
            if (widget.mode == DayEdit.orders)
              BookButton('Save', save, height: 51)
            else
              _buttons(context, 'Save', save),
            const SizedBox(height: 11),
          ],
        ),
      ),
    );
  }

  Widget _adjustmentChoices() => Material(
    color: const Color(0xfff5f5f5),
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _adjustmentChoice('Advance', false, blue),
          const SizedBox(width: 4),
          _adjustmentChoice('Deduction', true, _deduction),
        ],
      ),
    ),
  );

  Widget _adjustmentChoice(String label, bool isDeduction, Color activeColor) {
    final selected = deduction == isDeduction;
    final corners = BorderRadius.circular(9);
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          borderRadius: corners,
          onTap: () => setState(() => deduction = isDeduction),
          child: Ink(
            height: 40,
            decoration: BoxDecoration(
              color: selected ? activeColor : Colors.transparent,
              borderRadius: corners,
            ),
            child: Center(
              child: Text(
                context.tr(label),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? Colors.white : muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
