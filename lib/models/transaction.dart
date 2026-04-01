class Transaction {
  final String id;
  final String from;
  final String to;
  final double amount;
  final String toVpa;
  bool isPaid;

  Transaction({
    required this.id,
    required this.from,
    required this.to,
    required this.amount,
    required this.toVpa,
    this.isPaid = false,
  });

  Transaction copyWith({bool? isPaid}) => Transaction(
        id: id,
        from: from,
        to: to,
        amount: amount,
        toVpa: toVpa,
        isPaid: isPaid ?? this.isPaid,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'from': from,
        'to': to,
        'amount': amount,
        'to_vpa': toVpa,
        'is_paid': isPaid,
      };

  factory Transaction.fromJson(Map<String, dynamic> json) => Transaction(
        id: json['id'] as String,
        from: json['from'] as String,
        to: json['to'] as String,
        amount: (json['amount'] as num).toDouble(),
        toVpa: json['to_vpa'] as String? ?? '',
        isPaid: json['is_paid'] as bool? ?? false,
      );
}
