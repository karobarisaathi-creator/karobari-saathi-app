// lib/core/models/contract_item_model.dart

class ContractItem {
  final String id;
  final String name;
  final String unit;
  final double quantity;
  final double rate;
  final String note;

  const ContractItem({
    required this.id,
    required this.name,
    this.unit = '',
    this.quantity = 0,
    this.rate = 0,
    this.note = '',
  });

  double get amount => quantity * rate;
  bool get isValid => name.trim().isNotEmpty && quantity > 0 && rate >= 0;

  ContractItem copyWith({
    String? id,
    String? name,
    String? unit,
    double? quantity,
    double? rate,
    String? note,
  }) {
    return ContractItem(
      id: id ?? this.id,
      name: name ?? this.name,
      unit: unit ?? this.unit,
      quantity: quantity ?? this.quantity,
      rate: rate ?? this.rate,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'unit': unit,
    'quantity': quantity,
    'rate': rate,
    'note': note,
  };

  factory ContractItem.fromMap(Map<String, dynamic> map) => ContractItem(
    id: map['id'] as String? ?? '',
    name: map['name'] as String? ?? '',
    unit: map['unit'] as String? ?? '',
    quantity: (map['quantity'] as num?)?.toDouble() ?? 0,
    rate: (map['rate'] as num?)?.toDouble() ?? 0,
    note: map['note'] as String? ?? '',
  );

  /// عام یونٹس — ہر پیشے کے لیے
  static const List<String> commonUnits = [
    'عدد',
    'فٹ',
    'اسکوائر فٹ',
    'رننگ فٹ',
    'گز',
    'میٹر',
    'کلو',
    'گرام',
    'لیٹر',
    'پیکٹ',
    'درجن',
    'سیٹ',
    'جوڑی',
    'بوری',
    'طن',
    'من',
  ];
}