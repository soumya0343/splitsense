import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConstants {
  // Claude API
  static String get claudeApiKey => dotenv.env['CLAUDE_API_KEY'] ?? '';
  static const String claudeApiUrl = 'https://api.anthropic.com/v1/messages';
  static const String claudeModel = 'claude-sonnet-4-20250514';
  static const String anthropicVersion = '2023-06-01';

  // UPI schemes
  static const List<String> upiSchemes = ['upi'];
  static const Map<String, String> upiApps = {
    'Paytm': 'net.one97.paytm',
    'Google Pay': 'com.google.android.apps.nbu.paisa.user',
    'PhonePe': 'com.phonepe.app',
    'BHIM': 'in.org.npci.upiapp',
  };

  // App
  static const String appName = 'SplitSense';
  static const int imageMaxSizeBytes = 1024 * 1024; // 1 MB
  static const int imageJpegQuality = 85;
  static const Duration apiTimeout = Duration(seconds: 10);
  static const int apiMaxRetries = 3;

  // Trust score points
  static const int pointsSettleWithin1Hour = 50;
  static const int pointsSettleWithin24Hours = 20;
  static const int pointsSettleWithin1Week = 5;
  static const int pointsNeverSettle = -10;
  static const int pointsFalseConflict = -5;
}
