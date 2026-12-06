enum WorkerWageType { daily, monthly, hourly, pieceRate, fixedWork }

enum WorkerAttendanceStatus { present, halfDay, paidLeave, unpaidLeave, absent }

enum WorkerPayrollPeriod { daily, weekly, monthly }

enum WorkerWagePaymentType { wage, advance, bonus }

enum WorkerPayrollAdjustmentType { bonus, deduction, fixedWork }

class WorkerAttendanceRecord {
  final String id;
  final String workerId;
  final DateTime date;
  final WorkerAttendanceStatus status;
  final double hoursWorked;
  final double overtimeHours;
  final double quantityProduced;
  final String note;

  const WorkerAttendanceRecord({
    required this.id,
    required this.workerId,
    required this.date,
    required this.status,
    this.hoursWorked = 0,
    this.overtimeHours = 0,
    this.quantityProduced = 0,
    this.note = '',
  });

  Map<String, dynamic> toMap() => {
        'kind': 'attendance',
        'id': id,
        'workerId': workerId,
        'date': date.toIso8601String(),
        'status': status.name,
        'hoursWorked': hoursWorked,
        'overtimeHours': overtimeHours,
        'quantityProduced': quantityProduced,
        'note': note,
      };

  factory WorkerAttendanceRecord.fromMap(Map<dynamic, dynamic> map) =>
      WorkerAttendanceRecord(
        id: map['id']?.toString() ?? '',
        workerId: map['workerId']?.toString() ?? '',
        date: DateTime.tryParse(map['date']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        status: WorkerAttendanceStatus.values.firstWhere(
          (status) => status.name == map['status']?.toString(),
          orElse: () => WorkerAttendanceStatus.absent,
        ),
        hoursWorked: (map['hoursWorked'] as num?)?.toDouble() ?? 0,
        overtimeHours: (map['overtimeHours'] as num?)?.toDouble() ?? 0,
        quantityProduced: (map['quantityProduced'] as num?)?.toDouble() ?? 0,
        note: map['note']?.toString() ?? '',
      );
}

class WorkerWageRate {
  final String id;
  final String workerId;
  final WorkerWageType type;
  final double amount;
  final DateTime effectiveFrom;
  final double overtimeMultiplier;
  final String pieceUnit;

  const WorkerWageRate({
    required this.id,
    required this.workerId,
    required this.type,
    required this.amount,
    required this.effectiveFrom,
    this.overtimeMultiplier = 1.5,
    this.pieceUnit = 'piece',
  });

  Map<String, dynamic> toMap() => {
        'kind': 'rate',
        'id': id,
        'workerId': workerId,
        'type': type.name,
        'amount': amount,
        'effectiveFrom': effectiveFrom.toIso8601String(),
        'overtimeMultiplier': overtimeMultiplier,
        'pieceUnit': pieceUnit,
      };

  factory WorkerWageRate.fromMap(Map<dynamic, dynamic> map) => WorkerWageRate(
        id: map['id']?.toString() ?? '',
        workerId: map['workerId']?.toString() ?? '',
        type: WorkerWageType.values.firstWhere(
          (type) => type.name == map['type']?.toString(),
          orElse: () => WorkerWageType.daily,
        ),
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
        effectiveFrom:
            DateTime.tryParse(map['effectiveFrom']?.toString() ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0),
        overtimeMultiplier:
            (map['overtimeMultiplier'] as num?)?.toDouble() ?? 1.5,
        pieceUnit: map['pieceUnit']?.toString() ?? 'piece',
      );
}

class WorkerWagePayment {
  final String id;
  final String workerId;
  final double amount;
  final DateTime date;
  final String note;
  final WorkerWagePaymentType type;

  const WorkerWagePayment({
    required this.id,
    required this.workerId,
    required this.amount,
    required this.date,
    this.note = '',
    this.type = WorkerWagePaymentType.wage,
  });

  Map<String, dynamic> toMap() => {
        'kind': 'payment',
        'id': id,
        'workerId': workerId,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
        'type': type.name,
      };

  factory WorkerWagePayment.fromMap(Map<dynamic, dynamic> map) =>
      WorkerWagePayment(
        id: map['id']?.toString() ?? '',
        workerId: map['workerId']?.toString() ?? '',
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
        date: DateTime.tryParse(map['date']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        note: map['note']?.toString() ?? '',
        type: WorkerWagePaymentType.values.firstWhere(
          (type) => type.name == map['type']?.toString(),
          orElse: () => WorkerWagePaymentType.wage,
        ),
      );
}

class WorkerPayrollAdjustment {
  final String id;
  final String workerId;
  final WorkerPayrollAdjustmentType type;
  final double amount;
  final DateTime date;
  final String note;

  const WorkerPayrollAdjustment({
    required this.id,
    required this.workerId,
    required this.type,
    required this.amount,
    required this.date,
    this.note = '',
  });

  Map<String, dynamic> toMap() => {
        'kind': 'adjustment',
        'id': id,
        'workerId': workerId,
        'type': type.name,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
      };

  factory WorkerPayrollAdjustment.fromMap(Map<dynamic, dynamic> map) =>
      WorkerPayrollAdjustment(
        id: map['id']?.toString() ?? '',
        workerId: map['workerId']?.toString() ?? '',
        type: WorkerPayrollAdjustmentType.values.firstWhere(
          (type) => type.name == map['type']?.toString(),
          orElse: () => WorkerPayrollAdjustmentType.bonus,
        ),
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
        date: DateTime.tryParse(map['date']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        note: map['note']?.toString() ?? '',
      );
}

class WorkerPayrollCalculator {
  static WorkerWageRate? rateForDate(
    List<WorkerWageRate> rates,
    DateTime date,
  ) {
    final day = DateTime(date.year, date.month, date.day);
    WorkerWageRate? result;
    for (final rate in rates) {
      final effectiveDate = DateTime(
        rate.effectiveFrom.year,
        rate.effectiveFrom.month,
        rate.effectiveFrom.day,
      );
      if (!effectiveDate.isAfter(day) &&
          (result == null ||
              rate.effectiveFrom.isAfter(result.effectiveFrom))) {
        result = rate;
      }
    }
    return result;
  }

  static double earningFor(
    WorkerAttendanceRecord attendance,
    List<WorkerWageRate> rates,
  ) {
    if (attendance.status == WorkerAttendanceStatus.absent ||
        attendance.status == WorkerAttendanceStatus.unpaidLeave) {
      return 0;
    }
    final rate = rateForDate(rates, attendance.date);
    if (rate == null) return 0;
    switch (rate.type) {
      case WorkerWageType.daily:
        return attendance.status == WorkerAttendanceStatus.halfDay
            ? rate.amount / 2
            : rate.amount;
      case WorkerWageType.monthly:
        final daysInMonth =
            DateTime(attendance.date.year, attendance.date.month + 1, 0).day;
        final dayFraction =
            attendance.status == WorkerAttendanceStatus.halfDay ? 0.5 : 1.0;
        return rate.amount / daysInMonth * dayFraction;
      case WorkerWageType.hourly:
        if (attendance.status == WorkerAttendanceStatus.paidLeave) return 0;
        return attendance.hoursWorked * rate.amount +
            attendance.overtimeHours * rate.amount * rate.overtimeMultiplier;
      case WorkerWageType.pieceRate:
      case WorkerWageType.fixedWork:
        if (attendance.status == WorkerAttendanceStatus.paidLeave) return 0;
        return attendance.quantityProduced * rate.amount;
    }
  }

  static double totalEarned(
    Iterable<WorkerAttendanceRecord> attendance,
    List<WorkerWageRate> rates, {
    DateTime? from,
    DateTime? through,
  }) {
    return attendance
        .where((record) =>
            (from == null || !record.date.isBefore(from)) &&
            (through == null || !record.date.isAfter(through)))
        .fold(0.0, (total, record) => total + earningFor(record, rates));
  }
}
