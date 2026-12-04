import 'package:flutter_test/flutter_test.dart';
import 'package:staff_book/model.dart';

void main() {
  final from = DateTime(2026, 12, 1);
  final end = DateTime(2026, 12, 31);
  DayRecord day(
    int i, {
    Attendance status = Attendance.unmarked,
    double units = 0,
    int minutes = 0,
    int orders = 0,
    int adjustment = 0,
    AdjustmentKind kind = AdjustmentKind.advance,
  }) => DayRecord(
    workerId: 1,
    date: DateTime(2026, 12, i),
    status: status,
    units: units,
    overtime: minutes,
    orders: orders,
    adjustment: adjustment,
    adjustmentKind: kind,
  );

  Worker worker({
    int rate = 60000,
    SalaryType type = SalaryType.daily,
    int days = 127,
  }) => Worker(
    id: 1,
    businessId: 1,
    name: 'Test Worker',
    phone: '0000000000',
    salary: rate,
    salaryType: type,
    workingDays: days,
    overtimeRate: 10000,
    orderRate: 2000,
  );

  test('daily report matches the audited payroll breakdown', () {
    final records = [
      day(
        1,
        status: Attendance.present,
        units: 1,
        orders: 3,
        adjustment: 10000,
      ),
      day(
        2,
        status: Attendance.absent,
        adjustment: 3000,
        kind: AdjustmentKind.deduction,
      ),
      day(3, status: Attendance.overtime, minutes: 90),
      day(4, status: Attendance.present, units: .5),
    ];
    final result = calculatePay(worker(), records, from, end);
    expect(result.present, 2.5);
    expect(result.absent, 1);
    expect(result.basic, 150000);
    expect(result.overtimePay, 15000);
    expect(result.orderPay, 6000);
    expect(result.total, 168000);
    expect(result.net, 158000);
    expect(calculatePay(worker(rate: 80000), records, from, end).net, 208000);
    expect(
      calculatePay(
        worker(rate: 80000),
        records,
        DateTime(2026, 12, 2),
        DateTime(2026, 12, 3),
      ).net,
      92000,
    );
  });

  test('weekly uses seven calendar days and manual off adds no pay', () {
    final result = calculatePay(
      worker(rate: 700000, type: SalaryType.weekly),
      [
        day(1, status: Attendance.present, units: 1),
        day(2, status: Attendance.off),
      ],
      from,
      end,
    );
    expect(result.off, 1);
    expect(result.net, 100000);
  });

  test(
    'monthly includes eight scheduled days off and uses December calendar divisor',
    () {
      final result = calculatePay(
        worker(rate: 2300000, type: SalaryType.monthly, days: 31),
        [day(1, status: Attendance.present, units: 1)],
        from,
        end,
      );
      expect(result.off, 8);
      expect(result.net, 667742);
    },
  );

  test('monthly basic earnings round an exact half-paise up', () {
    final result = calculatePay(
      worker(rate: 2300001, type: SalaryType.monthly),
      [
        for (var i = 1; i <= 15; i++)
          DayRecord(
            workerId: 1,
            date: DateTime(2026, 11, i),
            status: Attendance.present,
            units: 1,
          ),
      ],
      DateTime(2026, 11, 1),
      DateTime(2026, 11, 30),
    );
    expect(result.present, 15);
    expect(result.basic, 1150001);
    expect(result.net, 1150001);
  });

  test(
    'basic earnings retain stored decimal attendance units until rounding',
    () {
      final result = calculatePay(
        worker(rate: 5),
        [
          for (var i = 1; i <= 3; i++)
            day(i, status: Attendance.present, units: 0.1),
        ],
        from,
        end,
      );
      expect(result.basic, 2);
    },
  );

  test('money input preserves paise and handles empty or invalid values', () {
    expect(parseMoney('1000.50'), 100050);
    expect(parseMoney('275.25'), 27525);
    expect(parseMoney('1.'), 100);
    expect(parseMoney(''), isNull);
    expect(parseMoney('12.123'), isNull);
  });
}
