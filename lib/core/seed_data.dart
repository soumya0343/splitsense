import '../models/bill_item.dart';
import '../models/split_entry.dart';
import '../models/group.dart';
import '../models/transaction.dart';
import '../models/trust_score.dart';

class SeedData {
  static const List<String> members = ['Rahul', 'Priya', 'Dev', 'Ankit', 'Meera'];

  static const Map<String, String> memberVpas = {
    'Rahul': 'rahul@paytm',
    'Priya': 'priya@gpay',
    'Dev': 'dev@gpay',
    'Ankit': 'ankit@phonepe',
    'Meera': 'meera@paytm',
  };

  static List<BillItem> get billItems => [
        BillItem(id: 'i1', name: 'Fish Curry', quantity: 2, unitPrice: 280, total: 560, assignedTo: ['Rahul', 'Priya']),
        BillItem(id: 'i2', name: 'Prawn Masala', quantity: 1, unitPrice: 420, total: 420, assignedTo: ['Dev']),
        BillItem(id: 'i3', name: 'Veg Thali', quantity: 3, unitPrice: 180, total: 540, assignedTo: ['Ankit', 'Meera', 'Priya']),
        BillItem(id: 'i4', name: 'Kingfisher Beer', quantity: 4, unitPrice: 120, total: 480, assignedTo: ['Rahul', 'Dev', 'Ankit']),
        BillItem(id: 'i5', name: 'Mineral Water', quantity: 5, unitPrice: 30, total: 150, assignedTo: []),
        BillItem(id: 'i6', name: 'Gulab Jamun', quantity: 5, unitPrice: 60, total: 300, assignedTo: []),
      ];

  static const double subtotal = 2450.0;
  static const double gstPercent = 5.0;
  static const double serviceChargePercent = 10.0;
  static const double totalAmount = 2817.5; // 2450 + 5% GST + 10% service charge

  static const String restaurantName = 'Thalassa, Goa';
  static const String groupName = 'Goa Trip';

  static List<SplitEntry> get splits => [
        const SplitEntry(personName: 'Rahul', amount: 712.0, items: ['Fish Curry', 'Kingfisher Beer']),
        const SplitEntry(personName: 'Priya', amount: 623.5, items: ['Fish Curry', 'Veg Thali']),
        const SplitEntry(personName: 'Dev', amount: 524.0, items: ['Prawn Masala', 'Kingfisher Beer']),
        const SplitEntry(personName: 'Ankit', amount: 494.0, items: ['Veg Thali', 'Kingfisher Beer']),
        const SplitEntry(personName: 'Meera', amount: 464.0, items: ['Veg Thali']),
      ];

  static List<Transaction> get transactions => [
        Transaction(id: 't1', from: 'Dev', to: 'Rahul', amount: 236.0, toVpa: 'rahul@paytm'),
        Transaction(id: 't2', from: 'Ankit', to: 'Rahul', amount: 194.0, toVpa: 'rahul@paytm'),
        Transaction(id: 't3', from: 'Meera', to: 'Priya', amount: 312.0, toVpa: 'priya@gpay'),
        Transaction(id: 't4', from: 'Rahul', to: 'Priya', amount: 400.0, toVpa: 'priya@gpay'),
      ];

  static List<TrustScore> get trustScores => [
        TrustScore(memberName: 'Priya', points: 120, badges: [
          Badge(type: BadgeType.fastPayer, earnedAt: DateTime(2026, 3, 15)),
        ]),
        TrustScore(memberName: 'Rahul', points: 85, badges: [
          Badge(type: BadgeType.instantSettler, earnedAt: DateTime(2026, 3, 10)),
        ]),
        TrustScore(memberName: 'Ankit', points: 60),
        TrustScore(memberName: 'Dev', points: 40),
        TrustScore(memberName: 'Meera', points: 20),
      ];

  static Group buildGroup() {
    final now = DateTime(2026, 4, 1, 18, 30);
    return Group(
      id: 'g1',
      name: groupName,
      members: members,
      createdAt: now,
      restaurantName: restaurantName,
      messages: [
        ChatMessage(
          id: 'm1',
          sender: 'SplitSense',
          text: 'Bill parsed from $restaurantName. Total: ₹${totalAmount.toStringAsFixed(0)}',
          type: MessageType.splitAnnouncement,
          createdAt: now,
          splits: splits,
        ),
        ChatMessage(
          id: 'm2',
          sender: 'Dev',
          text: "I didn't order the Prawn Masala, that was Rahul's",
          type: MessageType.userMessage,
          createdAt: now.add(const Duration(minutes: 2)),
        ),
      ],
    );
  }
}
