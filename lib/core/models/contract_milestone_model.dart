// lib/core/models/contract_milestone_model.dart

class ContractMilestone {
  final String id;
  final String title;
  final String description;
  final double amount;
  final DateTime? dueDate;
  final bool isCompleted;
  final DateTime? completedAt;

  const ContractMilestone({
    required this.id,
    required this.title,
    this.description = '',
    this.amount = 0,
    this.dueDate,
    this.isCompleted = false,
    this.completedAt,
  });

  ContractMilestone copyWith({
    String? id,
    String? title,
    String? description,
    double? amount,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? isCompleted,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    return ContractMilestone(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      amount: amount ?? this.amount,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt:
      clearCompletedAt ? null : (completedAt ?? this.completedAt),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'description': description,
    'amount': amount,
    'dueDate': dueDate?.millisecondsSinceEpoch,
    'isCompleted': isCompleted,
    'completedAt': completedAt?.millisecondsSinceEpoch,
  };

  factory ContractMilestone.fromMap(Map<String, dynamic> map) =>
      ContractMilestone(
        id: map['id'] as String? ?? '',
        title: map['title'] as String? ?? '',
        description: map['description'] as String? ?? '',
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
        dueDate: map['dueDate'] != null
            ? DateTime.fromMillisecondsSinceEpoch(map['dueDate'] as int)
            : null,
        isCompleted: map['isCompleted'] as bool? ?? false,
        completedAt: map['completedAt'] != null
            ? DateTime.fromMillisecondsSinceEpoch(map['completedAt'] as int)
            : null,
      );

  bool get isOverdue =>
      !isCompleted &&
          dueDate != null &&
          DateTime.now().isAfter(dueDate!);
}