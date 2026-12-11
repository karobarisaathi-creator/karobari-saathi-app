// lib/core/models/contract_model.dart

import 'contract_item_model.dart';
import 'contract_milestone_model.dart';

class ContractPayment {
  final String id;
  final double amount;
  final DateTime date;
  final String note;

  const ContractPayment({
    required this.id,
    required this.amount,
    required this.date,
    required this.note,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
      };

  factory ContractPayment.fromMap(Map<dynamic, dynamic> map) => ContractPayment(
        id: map['id']?.toString() ?? '',
        amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
        date: map['date'] != null
            ? (DateTime.tryParse(map['date'].toString()) ?? DateTime.now())
            : DateTime.now(),
        note: map['note']?.toString() ?? '',
      );
}

class ContractLaborPayment {
  final String id;
  final String workerName;
  final double amount;
  final DateTime date;
  final String note;
  final String? workerId;
  final String? workerPayrollPaymentId;

  const ContractLaborPayment({
    required this.id,
    required this.workerName,
    required this.amount,
    required this.date,
    required this.note,
    this.workerId,
    this.workerPayrollPaymentId,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'workerName': workerName,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
        'workerId': workerId,
        'workerPayrollPaymentId': workerPayrollPaymentId,
      };

  factory ContractLaborPayment.fromMap(Map<dynamic, dynamic> map) =>
      ContractLaborPayment(
        id: map['id']?.toString() ?? '',
        workerName: map['workerName']?.toString() ?? '',
        amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
        date: map['date'] != null
            ? (DateTime.tryParse(map['date'].toString()) ?? DateTime.now())
            : DateTime.now(),
        note: map['note']?.toString() ?? '',
        workerId: map['workerId']?.toString(),
        workerPayrollPaymentId: map['workerPayrollPaymentId']?.toString(),
      );
}

class ContractDocument {
  final String id;
  final String ownerId;
  final String storagePath;
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final DateTime uploadedAt;
  final String? localPath;

  const ContractDocument({
    required this.id,
    required this.ownerId,
    required this.storagePath,
    required this.fileName,
    required this.contentType,
    required this.sizeBytes,
    required this.uploadedAt,
    this.localPath,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'ownerId': ownerId,
        'storagePath': storagePath,
        'fileName': fileName,
        'contentType': contentType,
        'sizeBytes': sizeBytes,
        'uploadedAt': uploadedAt.toIso8601String(),
        'localPath': localPath,
      };

  factory ContractDocument.fromMap(Map<dynamic, dynamic> map) =>
      ContractDocument(
        id: map['id']?.toString() ?? '',
        ownerId: map['ownerId']?.toString() ?? '',
        storagePath: map['storagePath']?.toString() ?? '',
        fileName: map['fileName']?.toString() ?? '',
        contentType: map['contentType']?.toString() ?? '',
        sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
        uploadedAt: map['uploadedAt'] != null
            ? (DateTime.tryParse(map['uploadedAt'].toString()) ??
                DateTime.now())
            : DateTime.now(),
        localPath: map['localPath']?.toString(),
      );
}

class ContractModel {
  final String id;
  final String partyId;
  final String partyName;
  final String? professionId;
  final String title;
  final String description;
  final double totalAmount;
  final bool isOpenAmount;
  final bool
      isIncoming; // true = Taking contract (Receivable), false = Giving contract (Payable)
  final DateTime startDate;
  final String status; // 'active', 'completed'
  final List<ContractPayment> payments;
  final List<ContractLaborPayment> laborPayments;
  final List<ContractDocument> documents;
  final List<ContractItem> items;
  final List<ContractMilestone> milestones;
  final DateTime? dueDate;
  final double advanceAmount;
  final String terms;
  final String siteAddress;
  final bool includesMaterial;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ContractModel({
    required this.id,
    required this.partyId,
    required this.partyName,
    this.professionId,
    required this.title,
    this.description = '',
    required this.totalAmount,
    this.isOpenAmount = false,
    this.isIncoming = true,
    required this.startDate,
    this.status = 'active',
    this.payments = const [],
    this.laborPayments = const [],
    this.documents = const [],
    this.items = const [],
    this.milestones = const [],
    this.dueDate,
    this.advanceAmount = 0,
    this.terms = '',
    this.siteAddress = '',
    this.includesMaterial = false,
    required this.createdAt,
    required this.updatedAt,
  });

  double get totalPaid {
    final paid = payments.fold(0.0, (sum, payment) => sum + payment.amount);
    final hasAdvancePayment =
        payments.any((payment) => payment.id == 'advance_$id');
    return paid + (hasAdvancePayment ? 0 : advanceAmount);
  }

  double get totalLaborPaid =>
      laborPayments.fold(0.0, (sum, p) => sum + p.amount);

  double get remainingBalance {
    if (isOpenAmount && totalAmount <= 0) return 0.0;
    return (totalAmount - totalPaid).clamp(0.0, double.infinity).toDouble();
  }

  double get netProfit => isIncoming ? (totalPaid - totalLaborPaid) : 0.0;

  double get itemsTotal =>
      items.fold<double>(0, (sum, item) => sum + item.amount);
  bool get hasItems => items.isNotEmpty;
  int get milestonesCompleted => milestones.where((m) => m.isCompleted).length;
  double get milestonesProgress =>
      milestones.isEmpty ? 0 : milestonesCompleted / milestones.length;
  bool get isOverdue =>
      dueDate != null &&
      status != 'completed' &&
      DateTime.now().isAfter(dueDate!);

  ContractModel copyWith({
    String? partyId,
    String? partyName,
    String? professionId,
    bool clearProfessionId = false,
    String? title,
    String? description,
    double? totalAmount,
    bool? isOpenAmount,
    bool? isIncoming,
    DateTime? startDate,
    String? status,
    List<ContractPayment>? payments,
    List<ContractLaborPayment>? laborPayments,
    List<ContractDocument>? documents,
    List<ContractItem>? items,
    List<ContractMilestone>? milestones,
    DateTime? dueDate,
    bool clearDueDate = false,
    double? advanceAmount,
    String? terms,
    String? siteAddress,
    bool? includesMaterial,
    DateTime? updatedAt,
  }) =>
      ContractModel(
        id: id,
        partyId: partyId ?? this.partyId,
        partyName: partyName ?? this.partyName,
        professionId:
            clearProfessionId ? null : professionId ?? this.professionId,
        title: title ?? this.title,
        description: description ?? this.description,
        totalAmount: totalAmount ?? this.totalAmount,
        isOpenAmount: isOpenAmount ?? this.isOpenAmount,
        isIncoming: isIncoming ?? this.isIncoming,
        startDate: startDate ?? this.startDate,
        status: status ?? this.status,
        payments: payments ?? this.payments,
        laborPayments: laborPayments ?? this.laborPayments,
        documents: documents ?? this.documents,
        items: items ?? this.items,
        milestones: milestones ?? this.milestones,
        dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
        advanceAmount: advanceAmount ?? this.advanceAmount,
        terms: terms ?? this.terms,
        siteAddress: siteAddress ?? this.siteAddress,
        includesMaterial: includesMaterial ?? this.includesMaterial,
        createdAt: createdAt,
        updatedAt: updatedAt ?? DateTime.now(),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'partyId': partyId,
        'partyName': partyName,
        'professionId': professionId,
        'title': title,
        'description': description,
        'totalAmount': totalAmount,
        'isOpenAmount': isOpenAmount,
        'isIncoming': isIncoming,
        'startDate': startDate.toIso8601String(),
        'status': status,
        'payments': payments.map((p) => p.toMap()).toList(),
        'laborPayments': laborPayments.map((p) => p.toMap()).toList(),
        'documents': documents.map((document) => document.toMap()).toList(),
        'items': items.map((e) => e.toMap()).toList(),
        'milestones': milestones.map((e) => e.toMap()).toList(),
        'dueDate': dueDate?.millisecondsSinceEpoch,
        'advanceAmount': advanceAmount,
        'terms': terms,
        'siteAddress': siteAddress,
        'includesMaterial': includesMaterial,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ContractModel.fromMap(Map<dynamic, dynamic> map) => ContractModel(
        id: map['id']?.toString() ?? '',
        partyId: map['partyId']?.toString() ?? '',
        partyName: map['partyName']?.toString() ?? '',
        professionId: map['professionId']?.toString(),
        title: map['title']?.toString() ?? '',
        description: map['description']?.toString() ?? '',
        totalAmount: (map['totalAmount'] as num?)?.toDouble() ?? 0.0,
        isOpenAmount: map['isOpenAmount'] == true ||
            map['isOpenAmount'] == 1 ||
            map['isOpenAmount'] == 'true',
        isIncoming: map['isIncoming'] == true ||
            map['isIncoming'] == 1 ||
            map['isIncoming'] == 'true',
        startDate: map['startDate'] != null
            ? (DateTime.tryParse(map['startDate'].toString()) ?? DateTime.now())
            : DateTime.now(),
        status: map['status']?.toString() ?? 'active',
        payments: (map['payments'] as List<dynamic>? ?? [])
            .map((p) => p is Map ? ContractPayment.fromMap(p) : null)
            .whereType<ContractPayment>()
            .toList(),
        laborPayments: (map['laborPayments'] as List<dynamic>? ?? [])
            .map((p) => p is Map ? ContractLaborPayment.fromMap(p) : null)
            .whereType<ContractLaborPayment>()
            .toList(),
        documents: (map['documents'] as List<dynamic>? ?? [])
            .map((document) =>
                document is Map ? ContractDocument.fromMap(document) : null)
            .whereType<ContractDocument>()
            .toList(),
        items: (map['items'] as List?)
                ?.map((e) =>
                    ContractItem.fromMap(Map<String, dynamic>.from(e as Map)))
                .toList() ??
            const [],
        milestones: (map['milestones'] as List?)
                ?.map((e) => ContractMilestone.fromMap(
                    Map<String, dynamic>.from(e as Map)))
                .toList() ??
            const [],
        dueDate: map['dueDate'] != null
            ? (map['dueDate'] is int
                ? DateTime.fromMillisecondsSinceEpoch(map['dueDate'] as int)
                : DateTime.tryParse(map['dueDate'].toString()))
            : null,
        advanceAmount: (map['advanceAmount'] as num?)?.toDouble() ?? 0,
        terms: map['terms'] as String? ?? '',
        siteAddress: map['siteAddress']?.toString() ?? '',
        includesMaterial: map['includesMaterial'] == true ||
            map['includesMaterial'] == 1 ||
            map['includesMaterial'] == 'true',
        createdAt: map['createdAt'] != null
            ? (DateTime.tryParse(map['createdAt'].toString()) ?? DateTime.now())
            : DateTime.now(),
        updatedAt: map['updatedAt'] != null
            ? (DateTime.tryParse(map['updatedAt'].toString()) ?? DateTime.now())
            : DateTime.now(),
      );
}
