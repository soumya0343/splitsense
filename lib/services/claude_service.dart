import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants.dart';
import '../models/bill_item.dart';
import '../models/split_entry.dart';
import '../models/group.dart';

class ClaudeService {
  // ---------------------------------------------------------------------------
  // Core API call
  // ---------------------------------------------------------------------------

  Future<String> _callClaude({
    required String prompt,
    String? imageBase64,
    String? imageMediaType,
    int retries = 0,
  }) async {
    final content = <Map<String, dynamic>>[];

    if (imageBase64 != null) {
      content.add({
        'type': 'image',
        'source': {
          'type': 'base64',
          'media_type': imageMediaType ?? 'image/jpeg',
          'data': imageBase64,
        },
      });
    }

    content.add({'type': 'text', 'text': prompt});

    late http.Response response;
    try {
      response = await http
          .post(
            Uri.parse(AppConstants.claudeApiUrl),
            headers: {
              'x-api-key': AppConstants.claudeApiKey,
              'anthropic-version': AppConstants.anthropicVersion,
              'content-type': 'application/json',
            },
            body: jsonEncode({
              'model': AppConstants.claudeModel,
              'max_tokens': 1024,
              'messages': [
                {'role': 'user', 'content': content},
              ],
            }),
          )
          .timeout(AppConstants.apiTimeout);
    } catch (e) {
      if (retries < AppConstants.apiMaxRetries) {
        await Future.delayed(Duration(milliseconds: 500 * (retries + 1)));
        return _callClaude(
            prompt: prompt,
            imageBase64: imageBase64,
            imageMediaType: imageMediaType,
            retries: retries + 1);
      }
      throw Exception('Network error: $e');
    }

    if (response.statusCode == 429 && retries < AppConstants.apiMaxRetries) {
      await Future.delayed(Duration(seconds: 2 * (retries + 1)));
      return _callClaude(
          prompt: prompt,
          imageBase64: imageBase64,
          imageMediaType: imageMediaType,
          retries: retries + 1);
    }

    if (response.statusCode != 200) {
      throw Exception('Claude API error ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['content'] as List).first['text'] as String;
  }

  // ---------------------------------------------------------------------------
  // OCR — parse bill image
  // ---------------------------------------------------------------------------

  Future<({
    String restaurant,
    List<BillItem> items,
    double subtotal,
    double gstPercent,
    double serviceChargePercent,
    double total,
  })> parseBillImage(String imageBase64) async {
    const prompt = '''
You are a bill parsing assistant. Extract all line items from this restaurant bill image.
Return ONLY valid JSON in this exact format, no other text:
{
  "restaurant": "string",
  "items": [
    { "name": "string", "quantity": number, "unit_price": number, "total": number, "assigned_to": [] }
  ],
  "subtotal": number,
  "gst_percent": number,
  "service_charge_percent": number,
  "total": number
}
If a field is not visible, use null. Currency in INR.
''';

    String raw = await _callClaude(prompt: prompt, imageBase64: imageBase64);
    raw = _extractJson(raw);

    late Map<String, dynamic> json;
    try {
      json = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      // Retry once with stricter prompt
      final strict = '$prompt\nIMPORTANT: Return ONLY the JSON object, nothing else.';
      raw = await _callClaude(prompt: strict, imageBase64: imageBase64);
      raw = _extractJson(raw);
      json = jsonDecode(raw) as Map<String, dynamic>;
    }

    final itemsJson = (json['items'] as List<dynamic>?) ?? [];
    final items = itemsJson
        .asMap()
        .entries
        .map((e) => BillItem.fromJson(e.value as Map<String, dynamic>, 'i${e.key}'))
        .toList();

    return (
      restaurant: json['restaurant'] as String? ?? 'Restaurant',
      items: items,
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      gstPercent: (json['gst_percent'] as num?)?.toDouble() ?? 0.0,
      serviceChargePercent: (json['service_charge_percent'] as num?)?.toDouble() ?? 0.0,
      total: (json['total'] as num?)?.toDouble() ?? 0.0,
    );
  }

  // ---------------------------------------------------------------------------
  // NL Split Engine
  // ---------------------------------------------------------------------------

  Future<({List<SplitEntry> splits, String explanation})> parseSplitInstruction({
    required List<BillItem> billItems,
    required List<String> members,
    required String instruction,
    required String currentUser,
    required double billTotal,
  }) async {
    final billJson = jsonEncode(billItems.map((i) => i.toJson()).toList());
    final membersStr = members.join(', ');

    final prompt = '''
You are a bill-splitting assistant. Given a restaurant bill and a split instruction, return per-person amounts.

Bill items: $billJson
Group members: $membersStr
Split instruction: "$instruction"
Current user (speaker): "$currentUser"

Return ONLY valid JSON, no other text:
{
  "splits": [
    { "person": "string", "amount": number, "items": ["item names"] }
  ],
  "explanation": "one sentence explaining the split"
}
Amounts must sum to ${billTotal.toStringAsFixed(2)}. Round to 2 decimal places.
''';

    String raw = await _callClaude(prompt: prompt);
    raw = _extractJson(raw);

    late Map<String, dynamic> json;
    try {
      json = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      final strict = '$prompt\nIMPORTANT: Return ONLY the JSON object, nothing else.';
      raw = await _callClaude(prompt: strict);
      raw = _extractJson(raw);
      json = jsonDecode(raw) as Map<String, dynamic>;
    }

    final splitsJson = json['splits'] as List<dynamic>;
    final splits = splitsJson
        .map((s) => SplitEntry.fromJson(s as Map<String, dynamic>))
        .toList();

    // Validate sum ≈ total
    final sum = splits.fold(0.0, (acc, s) => acc + s.amount);
    if ((sum - billTotal).abs() > 1.0) {
      throw Exception('Split amounts do not sum to bill total (got $sum, expected $billTotal)');
    }

    return (
      splits: splits,
      explanation: json['explanation'] as String? ?? '',
    );
  }

  // ---------------------------------------------------------------------------
  // Conflict Detection
  // ---------------------------------------------------------------------------

  Future<({
    bool isConflict,
    String? disputedItem,
    List<ConflictOption>? options,
  })> detectConflict({
    required String message,
    required List<SplitEntry> currentSplit,
  }) async {
    final splitJson = jsonEncode(currentSplit.map((s) => s.toJson()).toList());

    final prompt = '''
You are monitoring a group chat for bill disputes.
Latest message: "$message"
Current split: $splitJson

Does this message indicate a dispute about the bill split?
If yes, return JSON:
{
  "is_conflict": true,
  "disputed_item": "string",
  "options": [
    { "id": 1, "label": "Split among all", "new_splits": [{"person": "string", "amount": number, "items": []}] },
    { "id": 2, "label": "Assign to one person only", "new_splits": [{"person": "string", "amount": number, "items": []}] },
    { "id": 3, "label": "Remove it entirely", "new_splits": [{"person": "string", "amount": number, "items": []}] }
  ]
}
If no conflict, return: { "is_conflict": false }
Return ONLY valid JSON, no other text.
''';

    String raw = await _callClaude(prompt: prompt);
    raw = _extractJson(raw);
    final json = jsonDecode(raw) as Map<String, dynamic>;

    if (json['is_conflict'] != true) {
      return (isConflict: false, disputedItem: null, options: null);
    }

    final optionsJson = (json['options'] as List<dynamic>?) ?? [];
    final options = optionsJson.map((o) {
      final oMap = o as Map<String, dynamic>;
      final newSplitsJson = (oMap['new_splits'] as List<dynamic>?) ?? [];
      final newSplits = newSplitsJson
          .map((s) => SplitEntry.fromJson(s as Map<String, dynamic>))
          .toList();
      return ConflictOption(
        id: oMap['id'] as int,
        label: oMap['label'] as String,
        newSplits: newSplits,
      );
    }).toList();

    return (
      isConflict: true,
      disputedItem: json['disputed_item'] as String?,
      options: options,
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Strips markdown code fences if Claude wraps the JSON in ```json ... ```
  String _extractJson(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final start = trimmed.indexOf('\n') + 1;
      final end = trimmed.lastIndexOf('```');
      if (start > 0 && end > start) return trimmed.substring(start, end).trim();
    }
    return trimmed;
  }
}
