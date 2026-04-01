enum BadgeType {
  fastPayer,
  fairSplitter,
  tripPro,
  zeroDrama,
  instantSettler,
}

extension BadgeTypeExtension on BadgeType {
  String get label {
    switch (this) {
      case BadgeType.fastPayer:
        return 'Fast Payer';
      case BadgeType.fairSplitter:
        return 'Fair Splitter';
      case BadgeType.tripPro:
        return 'Trip Pro';
      case BadgeType.zeroDrama:
        return 'Zero Drama';
      case BadgeType.instantSettler:
        return 'Instant Settler';
    }
  }

  String get description {
    switch (this) {
      case BadgeType.fastPayer:
        return 'Settled within 1 hour, 3 times';
      case BadgeType.fairSplitter:
        return 'Never raised a rejected conflict';
      case BadgeType.tripPro:
        return 'Completed a trip with 5+ people';
      case BadgeType.zeroDrama:
        return 'Trip settled with no conflicts';
      case BadgeType.instantSettler:
        return 'Paid within 5 minutes';
    }
  }
}

class Badge {
  final BadgeType type;
  final DateTime earnedAt;

  const Badge({required this.type, required this.earnedAt});

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'earned_at': earnedAt.toIso8601String(),
      };

  factory Badge.fromJson(Map<String, dynamic> json) => Badge(
        type: BadgeType.values.firstWhere((b) => b.name == json['type']),
        earnedAt: DateTime.parse(json['earned_at'] as String),
      );
}

class ScoreEvent {
  final int points;
  final String reason;
  final DateTime at;

  const ScoreEvent({required this.points, required this.reason, required this.at});

  Map<String, dynamic> toJson() => {
        'points': points,
        'reason': reason,
        'at': at.toIso8601String(),
      };

  factory ScoreEvent.fromJson(Map<String, dynamic> json) => ScoreEvent(
        points: json['points'] as int,
        reason: json['reason'] as String,
        at: DateTime.parse(json['at'] as String),
      );
}

class TrustScore {
  final String memberName;
  int points;
  final List<Badge> badges;
  final List<ScoreEvent> history;
  int rank;

  TrustScore({
    required this.memberName,
    this.points = 0,
    List<Badge>? badges,
    List<ScoreEvent>? history,
    this.rank = 0,
  })  : badges = badges ?? [],
        history = history ?? [];

  TrustScore copyWith({int? points, List<Badge>? badges, List<ScoreEvent>? history, int? rank}) =>
      TrustScore(
        memberName: memberName,
        points: points ?? this.points,
        badges: badges ?? List.from(this.badges),
        history: history ?? List.from(this.history),
        rank: rank ?? this.rank,
      );

  Map<String, dynamic> toJson() => {
        'member_name': memberName,
        'points': points,
        'badges': badges.map((b) => b.toJson()).toList(),
        'history': history.map((h) => h.toJson()).toList(),
      };

  factory TrustScore.fromJson(Map<String, dynamic> json) => TrustScore(
        memberName: json['member_name'] as String,
        points: json['points'] as int? ?? 0,
        badges: (json['badges'] as List<dynamic>?)
                ?.map((b) => Badge.fromJson(b as Map<String, dynamic>))
                .toList() ??
            [],
        history: (json['history'] as List<dynamic>?)
                ?.map((h) => ScoreEvent.fromJson(h as Map<String, dynamic>))
                .toList() ??
            [],
      );
}
