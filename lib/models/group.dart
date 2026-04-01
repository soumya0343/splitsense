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

  const ChatMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.type,
    required this.createdAt,
    this.splits,
    this.conflictOptions,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'text': text,
        'type': type.name,
        'created_at': createdAt.toIso8601String(),
        'splits': splits?.map((s) => s.toJson()).toList(),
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
      );
}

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
  final DateTime createdAt;
  final String? restaurantName;
  bool isSettled;

  Group({
    required this.id,
    required this.name,
    required this.members,
    List<ChatMessage>? messages,
    required this.createdAt,
    this.restaurantName,
    this.isSettled = false,
  }) : messages = messages ?? [];

  Group copyWith({
    String? name,
    List<String>? members,
    List<ChatMessage>? messages,
    String? restaurantName,
    bool? isSettled,
  }) =>
      Group(
        id: id,
        name: name ?? this.name,
        members: members ?? List.from(this.members),
        messages: messages ?? List.from(this.messages),
        createdAt: createdAt,
        restaurantName: restaurantName ?? this.restaurantName,
        isSettled: isSettled ?? this.isSettled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'members': members,
        'messages': messages.map((m) => m.toJson()).toList(),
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
        createdAt: DateTime.parse(json['created_at'] as String),
        restaurantName: json['restaurant_name'] as String?,
        isSettled: json['is_settled'] as bool? ?? false,
      );
}
