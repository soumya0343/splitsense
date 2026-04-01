class SplitEntry {
  final String personName;
  final double amount;
  final List<String> items;
  final double taxShare;
  final double serviceChargeShare;

  const SplitEntry({
    required this.personName,
    required this.amount,
    required this.items,
    this.taxShare = 0.0,
    this.serviceChargeShare = 0.0,
  });

  factory SplitEntry.fromJson(Map<String, dynamic> json) => SplitEntry(
        personName: json['person'] as String,
        amount: (json['amount'] as num).toDouble(),
        items: (json['items'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            [],
      );

  Map<String, dynamic> toJson() => {
        'person': personName,
        'amount': amount,
        'items': items,
        'tax_share': taxShare,
        'service_charge_share': serviceChargeShare,
      };
}
