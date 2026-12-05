import 'package:material_ui/material_ui.dart';

import 'day_editor.dart';
import 'model.dart';
import 'reports.dart';
import 'store.dart';
import 'ui.dart';
import 'worker_form.dart';

class WorkerDetail extends StatefulWidget {
  const WorkerDetail({super.key, required this.store, required this.workerId});
  final BookStore store;
  final int workerId;
  @override
  State<WorkerDetail> createState() => _WorkerDetailState();
}

class _WorkerDetailState extends State<WorkerDetail> {
  DateTime month = shiftMonth(DateTime.now(), 0);
  bool writing = false;
  BookStore get store => widget.store;

  Future<void> save(DayRecord next, {DayRecord? undo}) async {
    if (writing) return;
    writing = true;
    try {
      await store.saveDay(next);
      if (mounted && undo != null) {
        notice(
          context,
          '${context.tr('Attendance cleared')}\n${context.formatDate(next.date)}',
          action: SnackBarAction(
            label: context.tr('Undo'),
            onPressed: () => save(undo),
          ),
        );
      }
    } catch (error) {
      if (mounted) notice(context, friendlyError(error));
    } finally {
      writing = false;
    }
  }

  Future<void> present(DayRecord day) async {
    if (day.status == Attendance.present) {
      await save(
        day.copyWith(
          status: day.overtime > 0 ? Attendance.overtime : Attendance.unmarked,
          units: day.overtime > 0 ? 1 : 0,
          checkIn: '',
          checkOut: '',
          note: '',
        ),
        undo: day,
      );
      return;
    }
    final result = await sheet<DayRecord>(
      context,
      PresentEditor(day: day),
      motion: referenceSheetMotion,
    );
    if (result != null) await save(result);
  }

  Future<void> editDay(DayRecord day, Worker worker, DayEdit mode) async {
    final orders = mode == DayEdit.orders;
    final result = await sheet<DayRecord>(
      context,
      DayEditor(day: day, worker: worker, mode: mode),
      padding: orders
          ? const EdgeInsets.fromLTRB(24, 11, 24, 10)
          : const EdgeInsets.fromLTRB(20, 11, 20, 10),
      backgroundColor: orders ? const Color(0xfff3f3fa) : null,
      keyboardGap: orders ? 27 : 43,
    );
    if (result != null) await save(result);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final worker = store.worker(widget.workerId);
      if (worker == null) {
        return Scaffold(
          appBar: AppBar(title: Text(context.tr('Staff'))),
          body: const SizedBox(),
        );
      }
      final last = monthEnd(month);
      final stats = calculatePay(
        worker,
        store.days(worker.id, month, last),
        month,
        last,
      );
      return Scaffold(
        backgroundColor: const Color(0xfffafafa),
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                worker.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20),
              ),
              Text(
                worker.salary == 0
                    ? worker.phone
                    : '${worker.phone} • ₹${(worker.salary / 100).toStringAsFixed(worker.salary % 100 == 0 ? 1 : 2)}/${worker.salaryType.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w400,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: OutlinedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => WorkerForm(
                      store: store,
                      businessId: worker.businessId,
                      worker: worker,
                    ),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 21,
                    vertical: 4,
                  ),
                ),
                child: Text(
                  context.tr('Salary'),
                  style: const TextStyle(fontFamily: 'Poppins', fontSize: 16),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 23),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          for (final (label, value, icon, color) in [
                            (
                              'Present',
                              number(stats.present),
                              Icons.check_circle,
                              green,
                            ),
                            ('Absent', '${stats.absent}', Icons.cancel, red),
                            (
                              'Overtime',
                              durationLabel(stats.minutes),
                              Icons.watch_later,
                              orange,
                            ),
                            (
                              'Advance',
                              rupees(stats.advances),
                              Icons.payments_rounded,
                              lightBlue,
                            ),
                          ])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: SummaryTile(label, value, icon, color),
                              ),
                            ),
                        ],
                      ),
                      if (stats.orders > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            decoration: panel(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.delivery_dining,
                                  color: blue,
                                  size: 18,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: title(
                                    '${context.tr('Orders')}: ${stats.orders}',
                                    size: 13,
                                  ),
                                ),
                                title(
                                  '${context.tr('Order Earnings')}: ${rupees(stats.orderPay)}',
                                  size: 13,
                                  color: green,
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      MonthBar(
                        month,
                        (delta) =>
                            setState(() => month = shiftMonth(month, delta)),
                      ),
                      const SizedBox(height: 16),
                      BookButton(
                        'Open Report',
                        () => openWorkerReport(context, store, worker, month),
                        icon: Icons.description,
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    height: 65,
                    decoration: const BoxDecoration(
                      color: Color(0xffe6edf7),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 27,
                          child: title(context.tr('Date'), size: 13),
                        ),
                        Expanded(
                          flex: 47,
                          child: title(context.tr('Attendance'), size: 13),
                        ),
                        Expanded(
                          flex: 26,
                          child: Text(
                            context.tr('Advance / Deduction'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: blue,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 25),
                sliver: SliverList.builder(
                  itemCount: last.day,
                  itemBuilder: (context, index) {
                    final date = DateTime(month.year, month.month, index + 1);
                    final day = store.record(worker.id, date);
                    return _dayRow(context, worker, day);
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _dayRow(BuildContext context, Worker worker, DayRecord day) {
    final weekend = day.date.weekday >= DateTime.saturday;
    final today = calendarDay(DateTime.now()) == day.date;
    final scheduledOff =
        day.status == Attendance.unmarked &&
        worker.salaryType == SalaryType.monthly &&
        !worker.worksOn(day.date);
    final hasOff = day.status == Attendance.off || scheduledOff;
    final deduction = day.adjustmentKind == AdjustmentKind.deduction;
    return Container(
      constraints: BoxConstraints(minHeight: day.overtime > 0 ? 62 : 53),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
      decoration: BoxDecoration(
        color: today
            ? const Color(0xfff2f6fb)
            : weekend
            ? const Color(0xfffafafa)
            : Colors.white,
        border: const Border(bottom: BorderSide(color: Color(0xffededed))),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 27,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.formatDate(day.date, 'dd'),
                  style: TextStyle(
                    fontWeight: today ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 14,
                    color: today ? blue : ink,
                  ),
                ),
                Text(
                  context.formatDate(day.date, 'E'),
                  style: TextStyle(fontSize: 11, color: weekend ? red : muted),
                ),
                if (day.overtime > 0)
                  Text(
                    durationLabel(day.overtime),
                    style: const TextStyle(fontSize: 10, color: orange),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 47,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    _status(
                      day.status == Attendance.present && day.units != 1
                          ? '${number(day.units)}P'
                          : 'P',
                      'Present',
                      green,
                      day.status == Attendance.present ||
                          day.status == Attendance.overtime,
                      () => present(day),
                    ),
                    const SizedBox(width: 4),
                    _status(
                      'A',
                      'Absent',
                      red,
                      day.status == Attendance.absent,
                      () => save(
                        day.copyWith(
                          status: Attendance.absent,
                          units: 0,
                          overtime: 0,
                          checkIn: '',
                          checkOut: '',
                          note: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (hasOff)
                      _status(
                        'Off',
                        'Week Off',
                        purple,
                        true,
                        () => save(
                          day.copyWith(status: Attendance.unmarked, units: 0),
                        ),
                      )
                    else
                      _status(
                        day.orders > 0 ? '${day.orders}' : 'OT',
                        day.orders > 0 ? 'Punch Orders' : 'Overtime',
                        orange,
                        day.overtime > 0 || day.orders > 0,
                        () => editDay(
                          day,
                          worker,
                          day.orders > 0 ? DayEdit.orders : DayEdit.overtime,
                        ),
                      ),
                    SizedBox(
                      width: 34,
                      height: 38,
                      child: PopupMenuButton<String>(
                        tooltip: context.tr('Show menu'),
                        icon: const Icon(
                          Icons.more_vert,
                          size: 17,
                          color: muted,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 168),
                        iconSize: 17,
                        position: PopupMenuPosition.under,
                        offset: const Offset(0, -4.5),
                        color: const Color(0xffededf4),
                        surfaceTintColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                        onSelected: (action) {
                          if (action == 'orders') {
                            editDay(day, worker, DayEdit.orders);
                          } else if (action == 'ot') {
                            editDay(day, worker, DayEdit.overtime);
                          } else {
                            save(
                              day.copyWith(
                                status: day.status == Attendance.off
                                    ? Attendance.unmarked
                                    : Attendance.off,
                                units: 0,
                                overtime: 0,
                                checkIn: '',
                                checkOut: '',
                                note: '',
                              ),
                            );
                          }
                        },
                        itemBuilder: (context) => [
                          _dayMenuItem(
                            context,
                            'off',
                            day.status == Attendance.off
                                ? 'Clear Off'
                                : 'Mark as Off',
                            Icons.weekend,
                            purple,
                          ),
                          _dayMenuItem(
                            context,
                            'orders',
                            'Punch Orders',
                            Icons.delivery_dining,
                            blue,
                          ),
                          if (day.orders > 0 || hasOff)
                            _dayMenuItem(
                              context,
                              'ot',
                              'Overtime Hours',
                              Icons.watch_later,
                              orange,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            flex: 26,
            child: InkWell(
              onTap: () => editDay(day, worker, DayEdit.adjustment),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 1,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${deduction && day.adjustment > 0 ? '-' : ''}${rupees(day.adjustment, decimals: day.adjustment == 0 || day.adjustment % 100 != 0)}',
                        style: TextStyle(
                          color: day.adjustment == 0
                              ? Colors.black26
                              : deduction
                              ? red
                              : lightBlue,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.add_circle_outline,
                        color: muted,
                        size: 12,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _dayMenuItem(
    BuildContext context,
    String value,
    String label,
    IconData icon,
    Color iconColor,
  ) => PopupMenuItem(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 12),
        Expanded(
          child: Text(context.tr(label), style: const TextStyle(fontSize: 13)),
        ),
      ],
    ),
  );

  Widget _status(
    String label,
    String description,
    Color color,
    bool active,
    VoidCallback action,
  ) => Semantics(
    label: context.tr(description),
    button: true,
    selected: active,
    child: InkWell(
      onTap: action,
      customBorder: const CircleBorder(),
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: color),
          color: active ? color : Colors.transparent,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}
