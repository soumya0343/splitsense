import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../core/constants.dart';
import '../models/bill_item.dart';
import '../models/split_entry.dart';
import '../models/group.dart';

/// All AI calls — previously Claude, now Gemini 1.5 Flash.
/// The class is kept as [ClaudeService] so no provider/import renames are needed.
class ClaudeService {
  GenerativeModel _model({bool vision = false}) => GenerativeModel(
    model: AppConstants.geminiModel,
    apiKey: AppConstants.geminiApiKey,
    generationConfig: GenerationConfig(
      responseMimeType: 'application/json',
      temperature: 0.1,
    ),
  );

  // ---------------------------------------------------------------------------
  // Core call
  // ---------------------------------------------------------------------------

  Future<String> _generate(
    String prompt, {
    DataPart? imagePart,
    int retries = 0,
  }) async {
    final apiKey = AppConstants.geminiApiKey;
    if (apiKey.isEmpty) {
      throw Exception(
        'Gemini API key is not configured. Please add GEMINI_API_KEY to your .env file.',
      );
    }

    final parts = <Part>[if (imagePart != null) imagePart, TextPart(prompt)];

    try {
      final response = await _model(
        vision: imagePart != null,
      ).generateContent([Content.multi(parts)]);
      final text = response.text;
      if (text == null || text.isEmpty) {
        throw Exception('Empty response from Gemini');
      }
      return text;
    } catch (e) {
      if (retries < AppConstants.apiMaxRetries) {
        await Future.delayed(Duration(milliseconds: 500 * (retries + 1)));
        return _generate(prompt, imagePart: imagePart, retries: retries + 1);
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // OCR — parse bill image
  // ---------------------------------------------------------------------------

  Future<
    ({
      String restaurant,
      List<BillItem> items,
      double subtotal,
      double gstPercent,
      double serviceChargePercent,
      double total,
    })
  >
  parseBillImage(String imageBase64) async {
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

    final imageBytes = base64Decode(imageBase64);
    final imagePart = DataPart('image/jpeg', imageBytes);

    String raw = await _generate(prompt, imagePart: imagePart);
    raw = _extractJson(raw);

    late Map<String, dynamic> json;
    try {
      json = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      raw = await _generate(
        '$prompt\nIMPORTANT: Return ONLY the JSON object, nothing else.',
        imagePart: imagePart,
      );
      raw = _extractJson(raw);
      json = jsonDecode(raw) as Map<String, dynamic>;
    }

    final itemsJson = (json['items'] as List<dynamic>?) ?? [];
    final items = itemsJson
        .asMap()
        .entries
        .map(
          (e) =>
              BillItem.fromJson(e.value as Map<String, dynamic>, 'i${e.key}'),
        )
        .toList();

    return (
      restaurant: json['restaurant'] as String? ?? 'Restaurant',
      items: items,
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      gstPercent: (json['gst_percent'] as num?)?.toDouble() ?? 0.0,
      serviceChargePercent:
          (json['service_charge_percent'] as num?)?.toDouble() ?? 0.0,
      total: (json['total'] as num?)?.toDouble() ?? 0.0,
    );
  }

  // ---------------------------------------------------------------------------
  // NL Split Engine
  // ---------------------------------------------------------------------------

  Future<({List<SplitEntry> splits, String explanation})>
  parseSplitInstruction({
    required List<BillItem> billItems,
    required List<String> members,
    required String instruction,
    required String currentUser,
    required double billTotal,
  }) async {
    final billJson = jsonEncode(billItems.map((i) => i.toJson()).toList());
    final membersStr = members.join(', ');

    final prompt =
        '''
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

    String raw = await _generate(prompt);
    raw = _extractJson(raw);

    late Map<String, dynamic> json;
    try {
      json = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      raw = await _generate(
        '$prompt\nIMPORTANT: Return ONLY the JSON object, nothing else.',
      );
      raw = _extractJson(raw);
      json = jsonDecode(raw) as Map<String, dynamic>;
    }

    final splitsJson = json['splits'] as List<dynamic>;
    final splits = splitsJson
        .map((s) => SplitEntry.fromJson(s as Map<String, dynamic>))
        .toList();

    final sum = splits.fold(0.0, (acc, s) => acc + s.amount);
    if ((sum - billTotal).abs() > 1.0) {
      throw Exception(
        'Split amounts do not sum to bill total (got $sum, expected $billTotal)',
      );
    }

    return (splits: splits, explanation: json['explanation'] as String? ?? '');
  }

  // ---------------------------------------------------------------------------
  // Conflict Detection
  // ---------------------------------------------------------------------------

  Future<
    ({bool isConflict, String? disputedItem, List<ConflictOption>? options})
  >
  detectConflict({
    required String message,
    required List<SplitEntry> currentSplit,
  }) async {
    final splitJson = jsonEncode(currentSplit.map((s) => s.toJson()).toList());

    final prompt =
        '''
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

    String raw = await _generate(prompt);
    raw = _extractJson(raw);
    final json = jsonDecode(raw) as Map<String, dynamic>;

    if (json['is_conflict'] != true) {
      return (isConflict: false, disputedItem: null, options: null);
    }

    final optionsJson = (json['options'] as List<dynamic>?) ?? [];
    final options = optionsJson.map((o) {
      final oMap = o as Map<String, dynamic>;
      final newSplits = ((oMap['new_splits'] as List<dynamic>?) ?? [])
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
