import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConstants {
  // Gemini API
  static String get geminiApiKey => dotenv.env['GEMINI_API_KEY'] ?? '';
  static const String geminiModel = 'gemini-2.5-flash-lite';

  // Groq fallback API
  static String get groqApiKey => dotenv.env['GROQ_API_KEY'] ?? '';
  static String get groqApiKey2 => dotenv.env['GROQ_API_KEY_2'] ?? '';
  static String get groqApiKey3 => dotenv.env['GROQ_API_KEY_3'] ?? '';
  static const String groqTextModel = 'llama-3.3-70b-versatile';
  static const String groqVisionModel =
      'meta-llama/llama-4-scout-17b-16e-instruct';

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
