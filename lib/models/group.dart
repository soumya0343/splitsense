import 'bill_item.dart';
import 'split_entry.dart';

enum MessageType {
  splitAnnouncement,
  conflict,
  resolution,
  settlementUpdate,
  trustUpdate,
  userMessage,
}

class ChatMessage {
  final String id;
  final String sender;
  final String text;
  final MessageType type;
  final DateTime createdAt;
  final List<SplitEntry>? splits;
  final List<ConflictOption>? conflictOptions;
  // null map = no approval tracking; null value = pending
  final Map<String, bool?>? approvals;
  final String? linkedBillId;

  const ChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.type,
    required this.createdAt,
    this.splits,
    this.conflictOptions,
    this.approvals,
    this.linkedBillId,
  });

  bool get isFinalized =>
      approvals != null && approvals!.values.every((v) => v == true);

  ChatMessage copyWith({
    Map<String, bool?>? approvals,
    List<ConflictOption>? conflictOptions,
  }) =>
      ChatMessage(
        id: id,
        sender: sender,
        text: text,
        type: type,
        createdAt: createdAt,
        splits: splits,
        conflictOptions: conflictOptions ?? this.conflictOptions,
        approvals: approvals ?? this.approvals,
        linkedBillId: linkedBillId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'text': text,
        'type': type.name,
        'created_at': createdAt.toIso8601String(),
        'splits': splits?.map((s) => s.toJson()).toList(),
        if (approvals != null)
          'approvals': approvals!.map((k, v) => MapEntry(k, v)),
        if (linkedBillId != null) 'linked_bill_id': linkedBillId,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String,
        sender: json['sender'] as String,
        text: json['text'] as String,
        type: MessageType.values.firstWhere(
          (t) => t.name == json['type'],
          orElse: () => MessageType.userMessage,
        ),
        createdAt: DateTime.parse(json['created_at'] as String),
        splits: (json['splits'] as List<dynamic>?)
            ?.map((s) => SplitEntry.fromJson(s as Map<String, dynamic>))
            .toList(),
        approvals: json['approvals'] != null
            ? (json['approvals'] as Map<String, dynamic>)
                .map((k, v) => MapEntry(k, v as bool?))
            : null,
        linkedBillId: json['linked_bill_id'] as String?,
      );
}

// ---------------------------------------------------------------------------
// Bill — one receipt belonging to a group trip
// ---------------------------------------------------------------------------

class Bill {
  final String id;
  final String restaurantName;
  final String paidBy; // member who footed the bill
  final List<BillItem> items;
  final double subtotal;
  final double gstPercent;
  final double serviceChargePercent;
  final double total;
  List<SplitEntry> splits;
  bool isFinalized;
  final DateTime addedAt;

  Bill({
    required this.id,
    required this.restaurantName,
    required this.paidBy,
    required this.items,
    required this.subtotal,
    required this.gstPercent,
    required this.serviceChargePercent,
    required this.total,
    List<SplitEntry>? splits,
    this.isFinalized = false,
    required this.addedAt,
  }) : splits = splits ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'restaurant_name': restaurantName,
        'paid_by': paidBy,
        'items': items.map((i) => i.toJson()).toList(),
        'subtotal': subtotal,
        'gst_percent': gstPercent,
        'service_charge_percent': serviceChargePercent,
        'total': total,
        'splits': splits.map((s) => s.toJson()).toList(),
        'is_finalized': isFinalized,
        'added_at': addedAt.toIso8601String(),
      };

  factory Bill.fromJson(Map<String, dynamic> json) => Bill(
        id: json['id'] as String,
        restaurantName: json['restaurant_name'] as String,
        paidBy: json['paid_by'] as String,
        items: (json['items'] as List<dynamic>).map((i) {
          final m = i as Map<String, dynamic>;
          return BillItem.fromJson(m, m['id'] as String);
        }).toList(),
        subtotal: (json['subtotal'] as num).toDouble(),
        gstPercent: (json['gst_percent'] as num).toDouble(),
        serviceChargePercent: (json['service_charge_percent'] as num).toDouble(),
        total: (json['total'] as num).toDouble(),
        splits: (json['splits'] as List<dynamic>?)
                ?.map((s) => SplitEntry.fromJson(s as Map<String, dynamic>))
                .toList() ??
            [],
        isFinalized: json['is_finalized'] as bool? ?? false,
        addedAt: DateTime.parse(json['added_at'] as String),
      );
}

// ---------------------------------------------------------------------------

class ConflictOption {
  final int id;
  final String label;
  final List<SplitEntry> newSplits;

  const ConflictOption({
    required this.id,
    required this.label,
    required this.newSplits,
  });
}

class Group {
  final String id;
  final String name;
  final List<String> members;
  final List<ChatMessage> messages;
  final List<Bill> bills;
  final DateTime createdAt;
  final String? restaurantName;
  bool isSettled;

  Group({
    required this.id,
    required this.name,
    required this.members,
    List<ChatMessage>? messages,
    List<Bill>? bills,
    required this.createdAt,
    this.restaurantName,
    this.isSettled = false,
  })  : messages = messages ?? [],
        bills = bills ?? [];

  Group copyWith({
    String? name,
    List<String>? members,
    List<ChatMessage>? messages,
    List<Bill>? bills,
    String? restaurantName,
    bool? isSettled,
  }) =>
      Group(
        id: id,
        name: name ?? this.name,
        members: members ?? List.from(this.members),
        messages: messages ?? List.from(this.messages),
        bills: bills ?? List.from(this.bills),
        createdAt: createdAt,
        restaurantName: restaurantName ?? this.restaurantName,
        isSettled: isSettled ?? this.isSettled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'members': members,
        'messages': messages.map((m) => m.toJson()).toList(),
        'bills': bills.map((b) => b.toJson()).toList(),
        'created_at': createdAt.toIso8601String(),
        'restaurant_name': restaurantName,
        'is_settled': isSettled,
      };

  factory Group.fromJson(Map<String, dynamic> json) => Group(
        id: json['id'] as String,
        name: json['name'] as String,
        members: (json['members'] as List<dynamic>).map((e) => e as String).toList(),
        messages: (json['messages'] as List<dynamic>?)
                ?.map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
                .toList() ??
            [],
        bills: (json['bills'] as List<dynamic>?)
                ?.map((b) => Bill.fromJson(b as Map<String, dynamic>))
                .toList() ??
            [],
        createdAt: DateTime.parse(json['created_at'] as String),
        restaurantName: json['restaurant_name'] as String?,
        isSettled: json['is_settled'] as bool? ?? false,
      );
}
