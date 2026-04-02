import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialised = false;

  static Future<void> init() async {
    if (_initialised) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(requestSoundPermission: false);
    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
    );
    _initialised = true;
  }

  /// Notify a member that someone proposed a split for their approval.
  static Future<void> sendSplitProposal({
    required String proposer,
    required String memberName,
    required double amount,
    required String tripName,
    required String restaurantName,
  }) async {
    await _plugin.show(
      memberName.hashCode ^ 'proposal'.hashCode,
      '$proposer proposed a split — $restaurantName',
      '₹${amount.toStringAsFixed(0)} is your share for $tripName. Tap to approve.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'splitsense_split',
          'Split Proposals',
          channelDescription: 'Notifications when someone proposes a bill split',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  /// Send a tone-aware nudge based on hours since the bill was created.
  Future<void> sendNudge({
    required String name,
    required double amount,
    required String tripName,
    required int hoursSinceDue,
  }) async {
    if (hoursSinceDue < 6) return; // 0–6 hours: silent

    String title;
    String body;

    if (hoursSinceDue < 24) {
      title = 'Settle up when you get a chance';
      body = 'Hey! ₹${amount.toStringAsFixed(0)} from $tripName is still pending.';
    } else if (hoursSinceDue < 72) {
      title = '$name, payment pending';
      body = '₹${amount.toStringAsFixed(0)} is pending from the $tripName.';
    } else if (hoursSinceDue < 168) {
      title = 'Please settle up';
      body =
          'Please settle ₹${amount.toStringAsFixed(0)} — it\'s been ${hoursSinceDue ~/ 24} days.';
    } else {
      // 7+ days: push only, no body shown in group
      title = 'Outstanding payment';
      body = '₹${amount.toStringAsFixed(0)} from $tripName is overdue.';
    }

    await _plugin.show(
      name.hashCode,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'splitsense_nudge',
          'Payment Reminders',
          channelDescription: 'Nudges to settle pending bills',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
}
