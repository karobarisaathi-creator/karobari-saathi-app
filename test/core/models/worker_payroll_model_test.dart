import 'package:flutter_test/flutter_test.dart';
import 'package:account_app/core/models/worker_payroll_model.dart';

void main() {
  group('WorkerPayrollCalculator', () {
    final dailyRate = WorkerWageRate(
      id: 'daily',
      workerId: 'worker',
      type: WorkerWageType.daily,
      amount: 1000,
      effectiveFrom: DateTime(2026, 1, 1),
    );

    test('calculates daily wage for present attendance only', () {
      final attendance = [
        WorkerAttendanceRecord(
          id: 'present',
          workerId: 'worker',
          date: DateTime(2026, 1, 2),
          status: WorkerAttendanceStatus.present,
        ),
        WorkerAttendanceRecord(
          id: 'absent',
          workerId: 'worker',
          date: DateTime(2026, 1, 3),
          status: WorkerAttendanceStatus.absent,
        ),
      ];

      expect(
        WorkerPayrollCalculator.totalEarned(attendance, [dailyRate]),
        1000,
      );
    });

    test('calculates half-day wages and ignores absent days', () {
      final attendance = [
        WorkerAttendanceRecord(
          id: 'half',
          workerId: 'worker',
          date: DateTime(2026, 1, 2),
          status: WorkerAttendanceStatus.halfDay,
        ),
        WorkerAttendanceRecord(
          id: 'absent',
          workerId: 'worker',
          date: DateTime(2026, 1, 3),
          status: WorkerAttendanceStatus.absent,
        ),
      ];

      expect(
        WorkerPayrollCalculator.totalEarned(attendance, [dailyRate]),
        500,
      );
    });

    test('pays leave only when explicitly marked paid', () {
      final monthlyRate = WorkerWageRate(
        id: 'monthly',
        workerId: 'worker',
        type: WorkerWageType.monthly,
        amount: 31000,
        effectiveFrom: DateTime(2026, 1, 1),
      );
      final paidLeave = WorkerAttendanceRecord(
        id: 'paid-leave',
        workerId: 'worker',
        date: DateTime(2026, 1, 2),
        status: WorkerAttendanceStatus.paidLeave,
      );
      final unpaidLeave = WorkerAttendanceRecord(
        id: 'unpaid-leave',
        workerId: 'worker',
        date: DateTime(2026, 1, 3),
        status: WorkerAttendanceStatus.unpaidLeave,
      );

      expect(
        WorkerPayrollCalculator.earningFor(paidLeave, [monthlyRate]),
        1000,
      );
      expect(
        WorkerPayrollCalculator.earningFor(unpaidLeave, [monthlyRate]),
        0,
      );
    });

    test('paid leave does not accrue hourly wages without worked hours', () {
      final hourlyRate = WorkerWageRate(
        id: 'hourly',
        workerId: 'worker',
        type: WorkerWageType.hourly,
        amount: 200,
        effectiveFrom: DateTime(2026, 1, 1),
      );
      final paidLeave = WorkerAttendanceRecord(
        id: 'paid-leave',
        workerId: 'worker',
        date: DateTime(2026, 1, 2),
        status: WorkerAttendanceStatus.paidLeave,
        hoursWorked: 8,
      );

      expect(
        WorkerPayrollCalculator.earningFor(paidLeave, [hourlyRate]),
        0,
      );
    });

    test('calculates hourly overtime and piece-rate production', () {
      final hourlyRate = WorkerWageRate(
        id: 'hourly',
        workerId: 'worker',
        type: WorkerWageType.hourly,
        amount: 200,
        effectiveFrom: DateTime(2026, 1, 1),
        overtimeMultiplier: 2,
      );
      final pieceRate = WorkerWageRate(
        id: 'piece',
        workerId: 'worker',
        type: WorkerWageType.pieceRate,
        amount: 25,
        effectiveFrom: DateTime(2026, 1, 1),
        pieceUnit: 'item',
      );
      final fixedWorkRate = WorkerWageRate(
        id: 'fixed-work',
        workerId: 'worker',
        type: WorkerWageType.fixedWork,
        amount: 750,
        effectiveFrom: DateTime(2026, 1, 1),
        pieceUnit: 'job',
      );
      final hourlyAttendance = WorkerAttendanceRecord(
        id: 'hourly-attendance',
        workerId: 'worker',
        date: DateTime(2026, 1, 2),
        status: WorkerAttendanceStatus.present,
        hoursWorked: 8,
        overtimeHours: 2,
      );
      final pieceAttendance = WorkerAttendanceRecord(
        id: 'piece-attendance',
        workerId: 'worker',
        date: DateTime(2026, 1, 2),
        status: WorkerAttendanceStatus.present,
        quantityProduced: 12,
      );
      final fixedWorkAttendance = WorkerAttendanceRecord(
        id: 'fixed-work-attendance',
        workerId: 'worker',
        date: DateTime(2026, 1, 2),
        status: WorkerAttendanceStatus.present,
        quantityProduced: 2,
      );

      expect(
        WorkerPayrollCalculator.earningFor(hourlyAttendance, [hourlyRate]),
        2400,
      );
      expect(
        WorkerPayrollCalculator.earningFor(pieceAttendance, [pieceRate]),
        300,
      );
      expect(
        WorkerPayrollCalculator.earningFor(
          fixedWorkAttendance,
          [fixedWorkRate],
        ),
        1500,
      );
    });

    test(
        'uses the applicable rate and prorates monthly salary by calendar days',
        () {
      final monthlyRate = WorkerWageRate(
        id: 'monthly',
        workerId: 'worker',
        type: WorkerWageType.monthly,
        amount: 31000,
        effectiveFrom: DateTime(2026, 1, 15),
      );
      final beforeRateChange = WorkerAttendanceRecord(
        id: 'old',
        workerId: 'worker',
        date: DateTime(2026, 1, 14),
        status: WorkerAttendanceStatus.present,
      );
      final afterRateChange = WorkerAttendanceRecord(
        id: 'new',
        workerId: 'worker',
        date: DateTime(2026, 1, 15),
        status: WorkerAttendanceStatus.present,
      );

      expect(
        WorkerPayrollCalculator.earningFor(beforeRateChange, [
          dailyRate,
          monthlyRate,
        ]),
        1000,
      );
      expect(
        WorkerPayrollCalculator.earningFor(afterRateChange, [
          dailyRate,
          monthlyRate,
        ]),
        1000,
      );
    });

    test('filters earnings by inclusive date range', () {
      final attendance = List.generate(
        3,
        (index) => WorkerAttendanceRecord(
          id: '$index',
          workerId: 'worker',
          date: DateTime(2026, 1, index + 1),
          status: WorkerAttendanceStatus.present,
        ),
      );

      expect(
        WorkerPayrollCalculator.totalEarned(
          attendance,
          [dailyRate],
          from: DateTime(2026, 1, 2),
          through: DateTime(2026, 1, 2),
        ),
        1000,
      );
    });

    test('loads legacy attendance and rate records with safe defaults', () {
      final attendance = WorkerAttendanceRecord.fromMap({
        'id': 'legacy',
        'workerId': 'worker',
        'date': '2026-01-02T00:00:00.000',
        'status': 'present',
      });
      final rate = WorkerWageRate.fromMap({
        'id': 'legacy-rate',
        'workerId': 'worker',
        'type': 'daily',
        'amount': 1000,
        'effectiveFrom': '2026-01-01T00:00:00.000',
      });

      expect(attendance.hoursWorked, 0);
      expect(attendance.overtimeHours, 0);
      expect(attendance.quantityProduced, 0);
      expect(rate.overtimeMultiplier, 1.5);
      expect(rate.pieceUnit, 'piece');
    });
  });

  test('preserves new payment types and defaults legacy payments to wages', () {
    final advance = WorkerWagePayment(
      id: 'advance',
      workerId: 'worker',
      amount: 500,
      date: DateTime(2026, 1, 2),
      type: WorkerWagePaymentType.advance,
    );
    final bonus = WorkerWagePayment(
      id: 'bonus',
      workerId: 'worker',
      amount: 300,
      date: DateTime(2026, 1, 3),
      type: WorkerWagePaymentType.bonus,
    );

    expect(
      WorkerWagePayment.fromMap(advance.toMap()).type,
      WorkerWagePaymentType.advance,
    );
    expect(
      WorkerWagePayment.fromMap(bonus.toMap()).type,
      WorkerWagePaymentType.bonus,
    );
    expect(
      WorkerWagePayment.fromMap({
        'id': 'legacy',
        'workerId': 'worker',
        'amount': 100,
        'date': '2026-01-02T00:00:00.000',
      }).type,
      WorkerWagePaymentType.wage,
    );
  });
}
