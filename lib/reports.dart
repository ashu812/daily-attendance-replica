import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'store.dart';
import 'ui.dart';

Future<void> openWorkerReport(
  BuildContext context,
  BookStore store,
  Worker worker,
  DateTime month,
) async {
  final dates = await sheet<(DateTime, DateTime)>(
    context,
    ReportPeriod(month: month),
    padding: const EdgeInsets.fromLTRB(20, 11, 20, 15),
  );
  if (dates == null || !context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => WorkerReport(
        store: store,
        worker: worker,
        from: dates.$1,
        to: dates.$2,
      ),
    ),
  );
}

Future<void> exportAll(BuildContext context, BookStore store) async {
  final workers = store.staff;
  if (workers.isEmpty) {
    notice(context, 'No staff available to export');
    return;
  }
  final business = store.selected;
  final dates = await sheet<(DateTime, DateTime)>(
    context,
    ReportPeriod(month: shiftMonth(DateTime.now(), 0), all: true),
    padding: const EdgeInsets.fromLTRB(24, 11, 24, 11),
  );
  if (dates == null || !context.mounted) return;
  final name =
      'all_staff_report_${context.formatDate(dates.$1, 'dd_MMM')}_${context.formatDate(dates.$2, 'dd_MMM_yyyy')}.pdf';
  final reports = workers
      .map((worker) => ReportData(store, business, worker, dates.$1, dates.$2))
      .toList();
  await shareReports(context, name, reports);
}

class ReportPeriod extends StatefulWidget {
  const ReportPeriod({super.key, required this.month, this.all = false});
  final DateTime month;
  final bool all;
  @override
  State<ReportPeriod> createState() => _ReportPeriodState();
}

class _ReportPeriodState extends State<ReportPeriod> {
  late DateTime month = widget.month;
  late DateTime from = widget.month;
  late DateTime to = widget.all
      ? DateTime(month.year, month.month, 15)
      : monthEnd(month);
  bool custom = false;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.all)
        Center(child: title(context.tr('Export All Staff'), size: 20))
      else
        title(context.tr('Report Period'), size: 18, color: ink),
      SizedBox(height: widget.all ? 24 : 16),
      if (widget.all)
        Row(
          children: [
            Expanded(child: _rangeChoice('This Month', false)),
            const SizedBox(width: 8),
            Expanded(child: _rangeChoice('Custom Date Range', true)),
          ],
        )
      else
        BookButton(
          '${context.tr('This Month')} (${context.formatDate(month, 'MMMM yyyy')})',
          () => Navigator.pop(context, (month, monthEnd(month))),
          outlined: true,
        ),
      SizedBox(height: widget.all ? 16 : 20),
      if (widget.all && !custom) ...[
        Center(
          child: Text(
            context.tr('Select Month'),
            style: const TextStyle(fontSize: 14, color: muted),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _monthArrow(-1),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xffe9eff8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  context.formatDate(month, 'MMMM yyyy'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: blue,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            _monthArrow(1),
          ],
        ),
      ] else ...[
        if (!widget.all) ...[
          Text(
            context.tr('Custom Date Range'),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 9),
        ],
        Row(
          children: [
            Expanded(child: reportDate('From', from, (date) => from = date)),
            const SizedBox(width: 12),
            Expanded(child: reportDate('To', to, (date) => to = date)),
          ],
        ),
        if (to.isBefore(from))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              context.tr('Choose an end date on or after the start date.'),
              style: const TextStyle(color: red, fontSize: 11),
            ),
          ),
      ],
      SizedBox(height: widget.all ? 24 : 16),
      BookButton(
        widget.all ? 'Export PDF' : 'Open Report',
        widget.all && !custom
            ? () => Navigator.pop(context, (month, monthEnd(month)))
            : to.isBefore(from)
            ? null
            : () => Navigator.pop(context, (from, to)),
        height: 51,
        icon: widget.all ? Icons.picture_as_pdf : null,
      ),
      const SizedBox(height: 5),
    ],
  );

  Widget _rangeChoice(String label, bool value) {
    final selected = value == custom;
    return TextButton(
      onPressed: () => setState(() => custom = value),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 39),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        foregroundColor: selected ? Colors.white : blue,
        backgroundColor: selected ? blue : const Color(0xffe9eff8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: 'Poppins',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(context.tr(label), textAlign: TextAlign.center),
    );
  }

  Widget _monthArrow(int delta) => IconButton(
    tooltip: context.tr(delta < 0 ? 'Previous month' : 'Next month'),
    onPressed: () => setState(() => month = shiftMonth(month, delta)),
    color: blue,
    icon: Icon(delta < 0 ? Icons.chevron_left : Icons.chevron_right, size: 21),
  );

  Widget reportDate(
    String label,
    DateTime date,
    ValueChanged<DateTime> update,
  ) {
    return InkWell(
      onTap: () async {
        final chosen = await pickDate(context, date);
        if (chosen != null && mounted) setState(() => update(chosen));
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: widget.all ? 65 : 69,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xffd9d9d9)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined, size: 18, color: blue),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(label),
                    style: const TextStyle(fontSize: 12, color: muted),
                  ),
                  Text(
                    context.formatDate(date),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReportData {
  ReportData(this.store, this.business, this.worker, this.start, this.end);
  final BookStore store;
  final Business business;
  final Worker worker;
  final DateTime start, end;
  late final List<DayRecord> days = store.days(worker.id, start, end).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  late final PaySummary total = calculatePay(worker, days, start, end);
  bool get fullMonth => start.day == 1 && end == monthEnd(start);
  String range(BuildContext context) => fullMonth
      ? context.formatDate(start, 'MMMM yyyy')
      : '${context.formatDate(start)} – ${context.formatDate(end)}';
  String _rate(int paise) =>
      '₹${(paise / 100).toStringAsFixed(paise % 10 == 0 ? 1 : 2)}';

  List<(String, String)> header(
    BuildContext context, {
    String overtimeUnit = 'hours',
    bool lowercaseSalaryUnit = false,
  }) {
    final salaryUnit = context.tr(worker.salaryType.name);
    return [
      ('Name', worker.name),
      ('Phone', worker.phone),
      (
        'Salary Type',
        context.tr(
          worker.salaryType.name[0].toUpperCase() +
              worker.salaryType.name.substring(1),
        ),
      ),
      (
        'Salary Rate',
        '${_rate(worker.salary)} ${context.tr('per')} ${lowercaseSalaryUnit ? salaryUnit.toLowerCase() : salaryUnit}',
      ),
      if (worker.salaryType == SalaryType.monthly && fullMonth)
        ('Total days', '${monthEnd(start).day}'),
      if (worker.overtimeRate != 0)
        (
          'Overtime Rate',
          '${_rate(worker.overtimeRate)} ${context.tr('per')} ${context.tr(overtimeUnit).toLowerCase()}',
        ),
    ];
  }

  List<(String, String, Color)> paymentRows(bool includeOptional) => [
    ('Basic Earnings', rupees(total.basic, decimals: true), ink),
    ('Overtime Earnings', rupees(total.overtimePay, decimals: true), ink),
    if (includeOptional || total.orderPay != 0)
      ('Order Earnings', rupees(total.orderPay, decimals: true), ink),
    if (includeOptional || total.deductions != 0)
      ('Other Deductions', '-${rupees(total.deductions, decimals: true)}', red),
    ('Total Earnings', rupees(total.total, decimals: true), ink),
    ('Advance Payments', '-${rupees(total.advances, decimals: true)}', red),
    ('Net Payment', rupees(total.net, decimals: true), blue),
  ];
  String status(BuildContext context, DayRecord day) =>
      day.status == Attendance.present && day.units == 0.5
      ? context.tr('Half Day')
      : context.tr(switch (day.status) {
          Attendance.present => 'Present',
          Attendance.absent => 'Absent',
          Attendance.overtime => 'Overtime',
          Attendance.off => 'Week Off',
          Attendance.unmarked => '—',
        });
  String detail(BuildContext context, DayRecord day) => [
    if (day.overtime != 0) durationLabel(day.overtime),
    if (day.units > 1) '${number(day.units)}×',
    if (day.orders > 0) '${day.orders} ${context.tr('Orders')}',
    if (day.adjustment > 0)
      '${context.tr(day.adjustmentKind == AdjustmentKind.deduction ? 'Deduction' : 'Advance')} ${rupees(day.adjustment, decimals: day.adjustment % 100 != 0)}',
    if (day.checkIn.isNotEmpty || day.checkOut.isNotEmpty)
      '${day.checkIn}–${day.checkOut}',
    if (day.note.isNotEmpty) day.note,
    if (day.adjustmentNotes.isNotEmpty) day.adjustmentNotes,
  ].join(' · ');
  Map<String, Object?> forPdf(BuildContext context) => {
    'business': '${business.name} ${context.tr('Report')}',
    'period': range(context),
    'person': header(
      context,
    ).map((row) => [context.tr(row.$1), row.$2]).toList(),
    'summaryTitle': context.tr('Attendance Summary'),
    'summary': [
      [context.tr('Present'), number(total.present)],
      [context.tr('Absent'), '${total.absent}'],
      [context.tr('Overtime'), durationLabel(total.minutes)],
      [context.tr('Week Off'), '${total.off}'],
    ],
    'payTitle': context.tr('Payment Summary'),
    'pay': paymentRows(
      false,
    ).map((row) => [context.tr(row.$1), row.$2]).toList(),
    'detailTitle': context.tr('Attendance Details'),
    'details': days
        .map(
          (day) => [
            context.formatDate(day.date),
            status(context, day),
            detail(context, day),
          ],
        )
        .toList(),
  };

  Map<String, Object?> forEmployeePdf(BuildContext context) => {
    'template': 'employee',
    'title': context.tr('LABOR REPORT'),
    'period': fullMonth
        ? range(context)
        : '${context.formatDate(start, start.year == end.year ? 'dd MMM' : 'dd MMM yyyy')} – ${context.formatDate(end)}',
    'generated':
        '${context.tr('Generated on')}: ${context.formatDate(DateTime.now(), 'dd MMM yyyy, hh:mm a')}',
    'personTitle': context.tr('Staff Information'),
    'person': header(
      context,
      overtimeUnit: 'hour',
      lowercaseSalaryUnit: true,
    ).map((row) => [context.tr(row.$1), row.$2]).toList(),
    'summaryTitle': context.tr('Attendance Summary'),
    'summary': [
      [context.tr('Present Days'), total.present.toString(), 'present'],
      [context.tr('Absent Days'), '${total.absent}', 'absent'],
      [context.tr('Overtime Hours'), durationLabel(total.minutes), 'overtime'],
    ],
    'payTitle': context.tr('Payment Summary'),
    'pay': paymentRows(false).map((row) {
      final label = row.$1 == 'Other Deductions' ? 'Deductions' : row.$1;
      final role = switch (row.$1) {
        'Other Deductions' || 'Advance Payments' => 'negative',
        'Total Earnings' => 'total',
        'Net Payment' => 'net',
        _ => 'normal',
      };
      return [context.tr(label), row.$2, role];
    }).toList(),
    'detailTitle': context.tr('Attendance Details'),
    'detailColumns': [
      for (final label in [
        'Date',
        'Status',
        'In – Out',
        'OT Hours',
        'Advance',
        'Deduction',
      ])
        context.tr(label),
    ],
    'details': days.map((day) => _employeePdfDay(context, day)).toList(),
    'footer': context.tr('This is a computer generated report'),
  };

  List<String> _employeePdfDay(BuildContext context, DayRecord day) {
    final attendance = switch (day.status) {
      Attendance.present when day.units == 0.5 => '½',
      Attendance.present when day.units != 1 => '${number(day.units)}P',
      Attendance.present => 'P',
      Attendance.absent => 'A',
      Attendance.overtime => 'OT',
      Attendance.off => 'O',
      Attendance.unmarked => '-',
    };
    final checkIn = day.checkIn.isEmpty ? '-' : day.checkIn;
    final checkOut = day.checkOut.isEmpty ? '-' : day.checkOut;
    final adjustment = rupees(
      day.adjustment,
      decimals: day.adjustment % 100 != 0,
    );
    final hasAdvance =
        day.adjustment > 0 && day.adjustmentKind == AdjustmentKind.advance;
    final hasDeduction =
        day.adjustment > 0 && day.adjustmentKind == AdjustmentKind.deduction;
    return [
      context.formatDate(day.date, 'dd MMM'),
      attendance,
      day.checkIn.isEmpty && day.checkOut.isEmpty
          ? '-'
          : '$checkIn – $checkOut',
      day.overtime == 0 ? '-' : durationLabel(day.overtime),
      hasAdvance ? adjustment : '-',
      hasDeduction ? '-$adjustment' : '-',
    ];
  }
}

Future<void> shareReports(
  BuildContext context,
  String filename,
  List<ReportData> reports, {
  bool employee = false,
}) async {
  try {
    await NativeActions.sharePdf(
      filename,
      reports
          .map(
            (report) => employee
                ? report.forEmployeePdf(context)
                : report.forPdf(context),
          )
          .toList(),
    );
  } catch (error) {
    if (context.mounted) notice(context, friendlyError(error));
  }
}

class WorkerReport extends StatefulWidget {
  const WorkerReport({
    super.key,
    required this.store,
    required this.worker,
    required this.from,
    required this.to,
  });
  final BookStore store;
  final Worker worker;
  final DateTime from, to;
  @override
  State<WorkerReport> createState() => _WorkerReportState();
}

class _WorkerReportState extends State<WorkerReport> {
  bool exporting = false;
  Future<void> share(ReportData report) async {
    if (exporting) return;
    setState(() => exporting = true);
    final period = report.fullMonth
        ? context.formatDate(report.start, 'MMMM_yyyy')
        : '${context.formatDate(report.start, 'dd_MMM')}_${context.formatDate(report.end, 'dd_MMM_yyyy')}';
    await shareReports(
      context,
      'staff_report_${report.worker.name}_$period.pdf',
      [report],
      employee: true,
    );
    if (mounted) setState(() => exporting = false);
  }

  @override
  Widget build(BuildContext context) {
    final business = widget.store.businesses.firstWhere(
      (business) => business.id == widget.worker.businessId,
    );
    final report = ReportData(
      widget.store,
      business,
      widget.worker,
      widget.from,
      widget.to,
    );
    final rows = report.paymentRows(false);
    return Scaffold(
      backgroundColor: const Color(0xfffafafa),
      appBar: AppBar(
        title: Text(
          '${report.worker.name} - ${context.tr('Report')}',
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 20),
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Share PDF'),
            onPressed: exporting ? null : () => share(report),
            icon: const Icon(Icons.share),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 25),
        children: [
          Container(
            decoration: BoxDecoration(
              color: const Color(0xffe1e9f2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xffa3bfe0)),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title('${business.name} ${context.tr('Report')}'),
                const SizedBox(height: 2),
                title(report.range(context), size: 13),
                const SizedBox(height: 13),
                for (final (label, value) in report.header(context))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      spacing: 7,
                      children: [
                        Text(
                          '${context.tr(label)}:',
                          style: const TextStyle(fontSize: 14, color: muted),
                        ),
                        Text(
                          value,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          title(context.tr('Attendance Summary')),
          const SizedBox(height: 12),
          Container(
            decoration: panel(),
            padding: const EdgeInsets.all(9).copyWith(top: 13, bottom: 13),
            child: Row(
              children: [
                for (final (label, value, color, fill) in [
                  (
                    'Present',
                    number(report.total.present),
                    const Color(0xff2e7d32),
                    const Color(0xffe8f5e9),
                  ),
                  (
                    'Absent',
                    '${report.total.absent}',
                    const Color(0xffd50000),
                    const Color(0xffffebee),
                  ),
                  (
                    'Overtime',
                    durationLabel(report.total.minutes),
                    const Color(0xffff6d00),
                    const Color(0xfffff3e0),
                  ),
                  (
                    'Week Off',
                    '${report.total.off}',
                    const Color(0xff6a1b9a),
                    const Color(0xfff3e5f5),
                  ),
                ])
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 2,
                      ),
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: [
                          FittedBox(
                            child: title(value, color: color, size: 16),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            child: Text(
                              context.tr(label),
                              style: TextStyle(color: color, fontSize: 10),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          title(context.tr('Payment Summary')),
          const SizedBox(height: 12),
          Container(
            decoration: panel(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Column(
              children: [
                for (final (index, row) in rows.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, color: Color(0xffc9cdd5)),
                  _paymentRow(
                    context.tr(row.$1),
                    row.$2,
                    row.$3,
                    emphasized:
                        row.$1 == 'Net Payment' || row.$1 == 'Total Earnings',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          title(context.tr('Attendance Details')),
          const SizedBox(height: 12),
          Container(
            decoration: panel(),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                if (report.days.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(context.tr('No attendance records yet')),
                  ),
                for (final day in report.days)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    minTileHeight: 66,
                    horizontalTitleGap: 12,
                    leading: Container(
                      width: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xfff3f3f3),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          title(
                            context.formatDate(day.date, 'dd'),
                            size: 18,
                            color: ink,
                          ),
                          Text(
                            context.formatDate(day.date, 'E'),
                            style: const TextStyle(color: muted, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    title: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: day.status == Attendance.present
                              ? const Color(0xffe8f5e9)
                              : const Color(0xfff3f3f3),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (day.status == Attendance.present) ...[
                                const Icon(
                                  Icons.check_circle,
                                  size: 14,
                                  color: Color(0xff2e7d32),
                                ),
                                const SizedBox(width: 7),
                              ],
                              Flexible(
                                child: Text(
                                  report.status(context, day),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: day.status == Attendance.present
                                        ? const Color(0xff2e7d32)
                                        : ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    subtitle: report.detail(context, day).isEmpty
                        ? null
                        : Text(report.detail(context, day)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          BookButton(
            'Generate & Share PDF',
            exporting ? null : () => share(report),
            icon: Icons.download_rounded,
            fontWeight: FontWeight.w500,
          ),
        ],
      ),
    );
  }

  Widget _paymentRow(
    String label,
    String value,
    Color valueColor, {
    required bool emphasized,
  }) {
    final style = TextStyle(
      fontSize: emphasized ? 16 : 14,
      fontWeight: emphasized ? FontWeight.w700 : FontWeight.w400,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: style.copyWith(color: emphasized ? valueColor : ink),
            ),
          ),
          Text(value, style: style.copyWith(color: valueColor)),
        ],
      ),
    );
  }
}
