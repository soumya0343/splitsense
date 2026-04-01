class BillItem {
  final String id;
  final String name;
  final int quantity;
  final double unitPrice;
  final double total;
  List<String> assignedTo;

  BillItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.total,
    List<String>? assignedTo,
  }) : assignedTo = assignedTo ?? [];

  BillItem copyWith({
    String? name,
    int? quantity,
    double? unitPrice,
    double? total,
    List<String>? assignedTo,
  }) =>
      BillItem(
        id: id,
        name: name ?? this.name,
        quantity: quantity ?? this.quantity,
        unitPrice: unitPrice ?? this.unitPrice,
        total: total ?? this.total,
        assignedTo: assignedTo ?? List.from(this.assignedTo),
      );

  factory BillItem.fromJson(Map<String, dynamic> json, String id) => BillItem(
        id: id,
        name: json['name'] as String? ?? 'Unknown item',
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        unitPrice: (json['unit_price'] as num?)?.toDouble() ?? 0.0,
        total: (json['total'] as num?)?.toDouble() ?? 0.0,
        assignedTo: (json['assigned_to'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'quantity': quantity,
        'unit_price': unitPrice,
        'total': total,
        'assigned_to': assignedTo,
      };
}
