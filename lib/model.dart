typedef DbRow = Map<String, Object?>;

enum SalaryType { daily, weekly, monthly }

enum Attendance { unmarked, present, absent, overtime, off }

enum CashKind { income, expense }

enum AdjustmentKind { advance, deduction }

int intValue(Object? value) => (value as num?)?.toInt() ?? 0;
double doubleValue(Object? value) => (value as num?)?.toDouble() ?? 0;
String stringValue(Object? value) => value as String? ?? '';

DateTime calendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);
DateTime shiftMonth(DateTime date, int count) =>
    DateTime(date.year, date.month + count);
DateTime monthEnd(DateTime date) => DateTime(date.year, date.month + 1, 0);
String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
bool inRange(DateTime date, DateTime start, DateTime end) {
  final day = calendarDay(date);
  return !day.isBefore(calendarDay(start)) && !day.isAfter(calendarDay(end));
}

String number(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();
String rupees(int paise, {bool decimals = false}) =>
    '₹${(paise / 100).toStringAsFixed(decimals ? 2 : 0)}';
String amountText(int paise) =>
    (paise / 100).toStringAsFixed(paise % 100 == 0 ? 0 : 2);

final _nonPhoneDigits = RegExp(r'[^0-9]');

String staffPhoneDigits(String input) => input.replaceAll(_nonPhoneDigits, '');

String normalizeStaffPhone(String input) {
  final digits = staffPhoneDigits(input);
  return digits.length == 12 && digits.startsWith('91')
      ? digits.substring(2)
      : digits;
}

int? parseMoney(String value) {
  final input = value.trim();
  if (!RegExp(r'^\d{1,9}(?:\.\d{0,2})?$').hasMatch(input)) return null;
  final parts = input.split('.');
  return int.parse(parts.first) * 100 +
      (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
}

String durationLabel(int minutes) => '${minutes ~/ 60}h ${minutes % 60}m';

class Business {
  const Business(this.id, this.name);
  factory Business.fromRow(DbRow row) =>
      Business(intValue(row['id']), stringValue(row['name']));
  final int id;
  final String name;
}

class Worker {
  const Worker({
    this.id = 0,
    required this.businessId,
    required this.name,
    required this.phone,
    this.salaryType = SalaryType.daily,
    this.salary = 0,
    this.overtimeRate = 0,
    this.orderRate = 0,
    this.workingDays = 127,
    this.bank = '',
  });

  factory Worker.fromRow(DbRow row) => Worker(
    id: intValue(row['id']),
    businessId: intValue(row['business_id']),
    name: stringValue(row['name']),
    phone: stringValue(row['phone']),
    salaryType: SalaryType.values[intValue(row['salary_type'])],
    salary: intValue(row['salary']),
    overtimeRate: intValue(row['overtime_rate']),
    orderRate: intValue(row['order_rate']),
    workingDays: intValue(row['working_days']),
    bank: stringValue(row['bank']),
  );
  final int id, businessId, salary, overtimeRate, orderRate, workingDays;
  final String name, phone, bank;
  final SalaryType salaryType;
  bool worksOn(DateTime day) => (workingDays & (1 << (day.weekday - 1))) != 0;

  DbRow toRow() => {
    if (id != 0) 'id': id,
    'business_id': businessId,
    'name': name,
    'phone': phone,
    'salary_type': salaryType.index,
    'salary': salary,
    'overtime_rate': overtimeRate,
    'order_rate': orderRate,
    'working_days': workingDays,
    'bank': bank,
  };
}

class DayRecord {
  const DayRecord({
    required this.workerId,
    required this.date,
    this.status = Attendance.unmarked,
    this.units = 0,
    this.overtime = 0,
    this.orders = 0,
    this.orderRate,
    this.adjustment = 0,
    this.adjustmentKind = AdjustmentKind.advance,
    this.adjustmentNotes = '',
    this.note = '',
    this.checkIn = '',
    this.checkOut = '',
  });
  factory DayRecord.fromRow(DbRow row) => DayRecord(
    workerId: intValue(row['worker_id']),
    date: DateTime.parse(stringValue(row['date'])),
    status: Attendance.values[intValue(row['status'])],
    units: doubleValue(row['units']),
    overtime: intValue(row['overtime']),
    orders: intValue(row['orders']),
    orderRate: row['order_rate'] == null ? null : intValue(row['order_rate']),
    adjustment: intValue(row['adjustment']),
    adjustmentKind: AdjustmentKind.values[intValue(row['adjustment_kind'])],
    adjustmentNotes: stringValue(row['adjustment_notes']),
    note: stringValue(row['note']),
    checkIn: stringValue(row['check_in']),
    checkOut: stringValue(row['check_out']),
  );

  final int workerId, overtime, orders, adjustment;
  final int? orderRate;
  final DateTime date;
  final Attendance status;
  final double units;
  final AdjustmentKind adjustmentKind;
  final String adjustmentNotes, note, checkIn, checkOut;

  DayRecord copyWith({
    Attendance? status,
    double? units,
    int? overtime,
    int? orders,
    int? orderRate,
    bool clearOrderRate = false,
    int? adjustment,
    AdjustmentKind? adjustmentKind,
    String? adjustmentNotes,
    String? note,
    String? checkIn,
    String? checkOut,
  }) => DayRecord(
    workerId: workerId,
    date: date,
    status: status ?? this.status,
    units: units ?? this.units,
    overtime: overtime ?? this.overtime,
    orders: orders ?? this.orders,
    orderRate: clearOrderRate ? null : orderRate ?? this.orderRate,
    adjustment: adjustment ?? this.adjustment,
    adjustmentKind: adjustmentKind ?? this.adjustmentKind,
    adjustmentNotes: adjustmentNotes ?? this.adjustmentNotes,
    note: note ?? this.note,
    checkIn: checkIn ?? this.checkIn,
    checkOut: checkOut ?? this.checkOut,
  );

  bool get isEmpty =>
      status == Attendance.unmarked &&
      overtime == 0 &&
      orders == 0 &&
      adjustment == 0 &&
      note.isEmpty &&
      checkIn.isEmpty &&
      checkOut.isEmpty &&
      adjustmentNotes.isEmpty;

  DbRow toRow() => {
    'worker_id': workerId,
    'date': dayKey(date),
    'status': status.index,
    'units': units,
    'overtime': overtime,
    'orders': orders,
    'order_rate': orderRate,
    'adjustment': adjustment,
    'adjustment_kind': adjustmentKind.index,
    'adjustment_notes': adjustmentNotes,
    'note': note,
    'check_in': checkIn,
    'check_out': checkOut,
  };
}

class CashEntry {
  const CashEntry({
    this.id = 0,
    required this.businessId,
    required this.date,
    required this.description,
    required this.amount,
    required this.kind,
  });
  factory CashEntry.fromRow(DbRow row) => CashEntry(
    id: intValue(row['id']),
    businessId: intValue(row['business_id']),
    date: DateTime.parse(stringValue(row['date'])),
    description: stringValue(row['description']),
    amount: intValue(row['amount']),
    kind: CashKind.values[intValue(row['kind'])],
  );
  final int id, businessId, amount;
  final DateTime date;
  final String description;
  final CashKind kind;
  DbRow toRow() => {
    if (id != 0) 'id': id,
    'business_id': businessId,
    'date': dayKey(date),
    'description': description,
    'amount': amount,
    'kind': kind.index,
  };
}

class PaySummary {
  const PaySummary({
    required this.present,
    required this.absent,
    required this.off,
    required this.minutes,
    required this.orders,
    required this.basic,
    required this.overtimePay,
    required this.orderPay,
    required this.advances,
    required this.deductions,
  });
  final double present;
  final int absent,
      off,
      minutes,
      orders,
      basic,
      overtimePay,
      orderPay,
      advances,
      deductions;
  int get total => basic + overtimePay + orderPay - deductions;
  int get net => total - advances;
}

(BigInt, BigInt) _decimalFraction(double value) {
  final parts = value.toString().split('e');
  final decimal = parts.first.split('.');
  final fraction = decimal.length == 2 ? decimal[1] : '';
  final digits = BigInt.parse('${decimal.first}$fraction');
  final exponent = parts.length == 2 ? int.parse(parts[1]) : 0;
  final scale = fraction.length - exponent;
  final power = BigInt.from(10).pow(scale.abs());
  return scale < 0 ? (digits * power, BigInt.one) : (digits, power);
}

PaySummary calculatePay(
  Worker worker,
  Iterable<DayRecord> days,
  DateTime start,
  DateTime end,
) {
  if (calendarDay(end).isBefore(calendarDay(start))) {
    throw ArgumentError('The range must end on or after the start.');
  }
  final records = {for (final day in days) dayKey(day.date): day};
  double present = 0;
  // Keep paid units exact until the total basic earnings are rounded to paise.
  var paidNumerator = BigInt.zero;
  var paidDenominator = BigInt.one;
  final exactUnits = <double, (BigInt, BigInt)>{};
  var absent = 0,
      off = 0,
      minutes = 0,
      orders = 0,
      orderPay = 0,
      advances = 0,
      deductions = 0;
  final last = calendarDay(end);
  for (
    var date = calendarDay(start);
    !date.isAfter(last);
    date = DateTime(date.year, date.month, date.day + 1)
  ) {
    final day = records[dayKey(date)];
    final status = day?.status ?? Attendance.unmarked;
    final units = switch (status) {
      Attendance.present => day!.units,
      Attendance.overtime => day!.units > 0 ? day.units : 1.0,
      _ => 0.0,
    };
    present += units;
    if (status == Attendance.absent) absent++;
    final scheduledOff =
        worker.salaryType == SalaryType.monthly &&
        status == Attendance.unmarked &&
        !worker.worksOn(date);
    if (status == Attendance.off || scheduledOff) off++;
    final paidUnits = scheduledOff ? 1.0 : units;
    if (paidUnits != 0) {
      final divisor = switch (worker.salaryType) {
        SalaryType.daily => 1,
        SalaryType.weekly => 7,
        SalaryType.monthly => monthEnd(date).day,
      };
      final (numerator, unitDenominator) = exactUnits.putIfAbsent(
        paidUnits,
        () => _decimalFraction(paidUnits),
      );
      final denominator = unitDenominator * BigInt.from(divisor);
      final common = paidDenominator.gcd(denominator);
      final scale = denominator ~/ common;
      paidNumerator =
          paidNumerator * scale + numerator * (paidDenominator ~/ common);
      paidDenominator *= scale;
    }
    if (day == null) continue;
    minutes += day.overtime;
    orders += day.orders;
    orderPay += day.orders * (day.orderRate ?? worker.orderRate);
    if (day.adjustmentKind == AdjustmentKind.advance) {
      advances += day.adjustment;
    } else {
      deductions += day.adjustment;
    }
  }
  final exactBasic = paidNumerator * BigInt.from(worker.salary);
  final roundedBasic =
      (exactBasic.abs() * BigInt.two + paidDenominator) ~/
      (paidDenominator * BigInt.two);
  return PaySummary(
    present: present,
    absent: absent,
    off: off,
    minutes: minutes,
    orders: orders,
    basic: roundedBasic.toInt() * exactBasic.sign,
    overtimePay: (minutes * worker.overtimeRate / 60).round(),
    orderPay: orderPay,
    advances: advances,
    deductions: deductions,
  );
}
