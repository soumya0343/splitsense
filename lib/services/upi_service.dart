import 'package:url_launcher/url_launcher.dart';

class UpiService {
  Future<bool> launchPayment({
    required String vpa,
    required String recipientName,
    required double amount,
    required String tripName,
  }) async {
    final uri = Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': vpa,
        'pn': recipientName,
        'am': amount.toStringAsFixed(2),
        'cu': 'INR',
        'tn': '$tripName split',
      },
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return true;
    }
    return false;
  }

  /// Build a UPI deep-link string (for QR code fallback display)
  String buildDeepLink({
    required String vpa,
    required String recipientName,
    required double amount,
    required String tripName,
  }) {
    return 'upi://pay?pa=${Uri.encodeComponent(vpa)}'
        '&pn=${Uri.encodeComponent(recipientName)}'
        '&am=${amount.toStringAsFixed(2)}'
        '&cu=INR'
        '&tn=${Uri.encodeComponent('$tripName split')}';
  }
}
