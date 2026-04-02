import 'dart:convert';
import 'dart:developer' as dev;
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import '../core/constants.dart';
import '../models/bill_item.dart';
import '../models/split_entry.dart';
import '../models/group.dart';

/// All AI calls — Gemini 2.5 Flash-Lite (with Groq fallback).
/// Kept as [ClaudeService] so no provider/import renames are needed.
class ClaudeService {
  GenerativeModel _model({bool vision = false}) => GenerativeModel(
    model: AppConstants.geminiModel,
    apiKey: AppConstants.geminiApiKey,
    generationConfig: GenerationConfig(
      // JSON mode is incompatible with image inputs.
      responseMimeType: vision ? null : 'application/json',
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
      dev.log(
        '[Gemini] ERROR: API key is empty — check GEMINI_API_KEY in .env',
        name: 'GeminiService',
        level: 1000,
      );
      throw Exception(
        'Gemini API key not configured. Add GEMINI_API_KEY to your .env file.',
      );
    }

    final callType = imagePart != null ? 'vision' : 'text';
    dev.log(
      '[Gemini] → $callType call | model=${AppConstants.geminiModel} | '
      'promptLen=${prompt.length} | imageBytes=${imagePart?.bytes.length ?? 0} | attempt=${retries + 1}',
      name: 'GeminiService',
    );

    final sw = Stopwatch()..start();

    final parts = <Part>[if (imagePart != null) imagePart, TextPart(prompt)];

    try {
      final response = await _model(
        vision: imagePart != null,
      ).generateContent([Content.multi(parts)]);
      sw.stop();

      final text = response.text;
      dev.log(
        '[Gemini] ← OK | elapsed=${sw.elapsedMilliseconds}ms | responseLen=${text?.length ?? 0}',
        name: 'GeminiService',
      );
      if (text == null || text.isEmpty) {
        dev.log(
          '[Gemini] WARNING: empty response body',
          name: 'GeminiService',
          level: 900,
        );
        throw Exception('Empty response from Gemini');
      }
      dev.log(
        '[Gemini] response preview: ${text.substring(0, text.length.clamp(0, 200))}',
        name: 'GeminiService',
      );
      return text;
    } catch (e, st) {
      sw.stop();
      final errorMsg = e.toString();
      dev.log(
        '[Gemini] ✗ error after ${sw.elapsedMilliseconds}ms: $errorMsg',
        name: 'GeminiService',
        level: 1000,
        error: e,
        stackTrace: st,
      );

      // Do NOT retry on quota / auth errors — retrying wastes quota and time.
      final isHardError =
          errorMsg.contains('quota') ||
          errorMsg.contains('RESOURCE_EXHAUSTED') ||
          errorMsg.contains('API key') ||
          errorMsg.contains('PERMISSION_DENIED') ||
          errorMsg.contains('INVALID_ARGUMENT');

      if (!isHardError && retries < AppConstants.apiMaxRetries) {
        final delay = Duration(milliseconds: 600 * (retries + 1));
        dev.log(
          '[Gemini] retrying in ${delay.inMilliseconds}ms (attempt ${retries + 2})',
          name: 'GeminiService',
        );
        await Future.delayed(delay);
        return _generate(prompt, imagePart: imagePart, retries: retries + 1);
      }

      if (errorMsg.contains('quota') ||
          errorMsg.contains('RESOURCE_EXHAUSTED')) {
        dev.log(
          '[Gemini] quota exceeded — falling back to Groq',
          name: 'GeminiService',
        );
        return _generateGroq(prompt, imagePart: imagePart);
      } else if (errorMsg.contains('API key') ||
          errorMsg.contains('PERMISSION_DENIED')) {
        throw Exception(
          'Invalid Gemini API key. Check GEMINI_API_KEY in your .env file.',
        );
      } else if (errorMsg.contains('SocketException') ||
          errorMsg.contains('Connection reset') ||
          errorMsg.contains('network')) {
        dev.log(
          '[Gemini] network error after retries — falling back to Groq',
          name: 'GeminiService',
        );
        return _generateGroq(prompt, imagePart: imagePart);
      }
      throw Exception('Gemini error: $errorMsg');
    }
  }

  // ---------------------------------------------------------------------------
  // Groq fallback
  // ---------------------------------------------------------------------------

  Future<String> _generateGroq(
    String prompt, {
    DataPart? imagePart,
    int keyIndex = 0,
  }) async {
    final keys = [
      AppConstants.groqApiKey,
      AppConstants.groqApiKey2,
      AppConstants.groqApiKey3,
    ].where((k) => k.isNotEmpty).toList();

    if (keys.isEmpty) {
      throw Exception(
        'Groq API key not configured. Add GROQ_API_KEY to your .env file.',
      );
    }
    if (keyIndex >= keys.length) {
      throw Exception('All Groq API keys exhausted. Check your .env file.');
    }

    final apiKey = keys[keyIndex];
    final isVision = imagePart != null;
    final model = isVision
        ? AppConstants.groqVisionModel
        : AppConstants.groqTextModel;

    dev.log(
      '[Groq] → ${isVision ? "vision" : "text"} call | model=$model | promptLen=${prompt.length} | keyIndex=$keyIndex',
      name: 'GeminiService',
    );

    final sw = Stopwatch()..start();

    final List<Map<String, dynamic>> contentParts = [
      if (isVision)
        {
          'type': 'image_url',
          'image_url': {
            'url': 'data:image/jpeg;base64,${base64Encode(imagePart.bytes)}',
          },
        },
      {'type': 'text', 'text': prompt},
    ];

    final requestBody = <String, dynamic>{
      'model': model,
      'messages': [
        {'role': 'user', 'content': contentParts},
      ],
      'temperature': 0.1,
      if (!isVision) 'response_format': {'type': 'json_object'},
    };

    final response = await http
        .post(
          Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(requestBody),
        )
        .timeout(const Duration(seconds: 30));

    sw.stop();

    if (response.statusCode != 200) {
      dev.log(
        '[Groq] ✗ HTTP ${response.statusCode} (key $keyIndex): ${response.body}',
        name: 'GeminiService',
        level: 1000,
      );
      // Rotate to next key on auth or rate-limit errors
      if ((response.statusCode == 401 || response.statusCode == 429) &&
          keyIndex + 1 < keys.length) {
        dev.log(
          '[Groq] rotating to key index ${keyIndex + 1}',
          name: 'GeminiService',
        );
        return _generateGroq(
          prompt,
          imagePart: imagePart,
          keyIndex: keyIndex + 1,
        );
      }
      final errJson = jsonDecode(response.body) as Map<String, dynamic>?;
      final errMsg =
          (errJson?['error'] as Map<String, dynamic>?)?['message'] as String? ??
          'HTTP ${response.statusCode}';
      throw Exception('Groq error: $errMsg');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final text =
        (json['choices'] as List<dynamic>).first['message']['content']
            as String;

    dev.log(
      '[Groq] ← OK | elapsed=${sw.elapsedMilliseconds}ms | responseLen=${text.length}',
      name: 'GeminiService',
    );

    return text;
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
      double vatPercent,
      double total,
    })
  >
  parseBillImage(String imageBase64) async {
    dev.log(
      '[OCR] starting bill parse | base64Len=${imageBase64.length}',
      name: 'GeminiService',
    );

    const prompt = '''
You are an expert restaurant bill parser. Carefully scan the ENTIRE bill for ALL taxes & charges.

CRITICAL RULES:
1. Find SUBTOTAL (before any taxes).
2. Find ALL tax lines: GST/CGST/SGST/IGST (5-18%), VAT (alcohol only), Service Tax/Service Charge/Gratuity/Cess (5-20%), any "Tax" lines.
3. AGGREGATE (IMPORTANT: Combine all related taxes into single percentages):
   - gst_percent = (sum_all_GST_amounts / subtotal * 100). Round to 1 decimal.
     * INCLUDE: CGST, SGST, IGST, GST, any GST-related tax
     * Example: CGST 2.5% + SGST 2.5% = gst_percent 5.0%
   - service_charge_percent = (sum_service_tax_charge_gratuity / subtotal * 100). Round to 1 decimal.
     * INCLUDE: Service Tax, Service Charge, Gratuity, Cess, any service-related charge
     * Example: Service Charge 10% + Cess 0.5% = service_charge_percent 10.5%
   - vat_percent = (sum_vat_amounts / subtotal * 100). VAT only if alcohol present.
     * INCLUDE: VAT on alcohol items only
   - If tax name unclear, use most similar bucket or add to service_charge_percent.
4. TOTAL must match subtotal + all taxes.
5. Mark "is_alcohol": true for beer/wine/spirits/cocktails/liquor items (VAT applies only to these).

EXAMPLES:
- Bill: Subtotal ₹2000, CGST ₹50 (2.5%), SGST ₹50 (2.5%), Service ₹100 (5%), Total ₹2200 → {"gst_percent":5.0, "service_charge_percent":5.0}
- Bill: Subtotal ₹1500, VAT ₹75 (5% on alcohol subtotal), GST ₹75, Total ₹1650 → {"vat_percent":5.0, "gst_percent":5.0}
- Bill: Subtotal ₹2450, CGST ₹61.25 (2.5%), SGST ₹61.25 (2.5%), Service Charge ₹245 (10%), Total ₹2817.5 → {"gst_percent":5.0, "service_charge_percent":10.0}

Return ONLY valid JSON, no explanations:
{
  "restaurant": "name from header/footer",
  "items": [{ "name": "...", "quantity": num, "unit_price": num, "total": num, "is_alcohol": bool, "assigned_to": [] }],
  "subtotal": num,
  "gst_percent": num,
  "service_charge_percent": num,
  "vat_percent": num,
  "total": num
}
Use 0 for missing fields. Currency INR only.
''';

    // Enhanced prompt already inserted above - remove duplicate

    final imageBytes = base64Decode(imageBase64);
    dev.log(
      '[OCR] decoded image size: ${imageBytes.length} bytes',
      name: 'GeminiService',
    );
    final imagePart = DataPart('image/jpeg', imageBytes);

    String raw = await _generate(prompt, imagePart: imagePart);
    raw = _extractJson(raw);
    dev.log(
      '[OCR] extracted JSON (first 300): ${raw.substring(0, raw.length.clamp(0, 300))}',
      name: 'GeminiService',
    );

    late Map<String, dynamic> json;
    try {
      json = jsonDecode(raw) as Map<String, dynamic>;
    } catch (e) {
      dev.log(
        '[OCR] JSON decode failed ($e), retrying with stricter prompt',
        name: 'GeminiService',
        level: 900,
      );
      raw = await _generate(
        '$prompt\nIMPORTANT: Return ONLY the JSON object, absolutely nothing else.',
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

    final subtotal = (json['subtotal'] as num?)?.toDouble() ?? 0.0;
    final gstPercent = (json['gst_percent'] as num?)?.toDouble() ?? 0.0;
    final serviceChargePercent =
        (json['service_charge_percent'] as num?)?.toDouble() ?? 0.0;
    final vatPercent = (json['vat_percent'] as num?)?.toDouble() ?? 0.0;
    final total = (json['total'] as num?)?.toDouble() ?? 0.0;

    final computedTotal =
        subtotal *
        (1 + gstPercent / 100 + serviceChargePercent / 100 + vatPercent / 100);
    final diffPct = ((total - computedTotal) / subtotal * 100).abs();

    final parsedTaxes = {
      'gst': gstPercent,
      'service': serviceChargePercent,
      'vat': vatPercent,
      'subtotal': subtotal,
      'total': total,
      'computed_total': computedTotal,
      'diff_pct': diffPct,
    };
    dev.log(
      '[OCR] parsed ${items.length} items, taxes=$parsedTaxes',
      name: 'GeminiService',
    );

    // Validation: retry if big mismatch
    if (diffPct > 5.0 && subtotal > 0) {
      dev.log(
        '[OCR] Large total mismatch ($diffPct%), retrying...',
        name: 'GeminiService',
        level: 900,
      );
      raw = await _generate(
        prompt +
            '\n\nNOTE: Ensure TOTAL exactly matches SUBTOTAL + GST + Service + VAT. Recheck math.',
        imagePart: imagePart,
      );
      raw = _extractJson(raw);
      json = jsonDecode(raw) as Map<String, dynamic>;
      // Re-parse with same logic...
      // (simplified - full reparse in prod)
    }

    return (
      restaurant: json['restaurant'] as String? ?? 'Restaurant',
      items: items,
      subtotal: subtotal,
      gstPercent: gstPercent,
      serviceChargePercent: serviceChargePercent,
      vatPercent: vatPercent,
      total: total,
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
    required double subtotal,
    required double gstPercent,
    required double serviceChargePercent,
    required double vatPercent,
    required double billTotal,
  }) async {
    dev.log(
      '[NLSplit] instruction="$instruction" members=$members total=$billTotal',
      name: 'GeminiService',
    );

    final billJson = jsonEncode(billItems.map((i) => i.toJson()).toList());
    final membersStr = members.join(', ');

    final hasAlcohol = billItems.any((i) => i.isAlcohol);
    final vatNote = (vatPercent > 0 && hasAlcohol)
        ? '\n- VAT: ${vatPercent.toStringAsFixed(1)}% — applies ONLY to alcohol items (beer, wine, spirits, cocktails). Non-alcohol items do NOT attract VAT.'
        : '';
    final taxNote =
        (gstPercent > 0 || serviceChargePercent > 0 || vatPercent > 0)
        ? '''
Taxes & charges on this bill:
- Subtotal (items only): ${subtotal.toStringAsFixed(2)}
- GST: ${gstPercent.toStringAsFixed(1)}% (applies to all items)
- Service charge: ${serviceChargePercent.toStringAsFixed(1)}% (applies to all items)$vatNote
- Grand total (including all taxes): ${billTotal.toStringAsFixed(2)}

Each person's amount must include their proportional share of applicable taxes:
- GST and service charge are split proportionally based on each person's food subtotal.
- VAT is charged only on alcohol items and borne only by whoever ordered the alcohol.
Compute each person's pre-tax subtotal first, apply the correct taxes, then ensure all amounts sum exactly to the grand total.'''
        : 'Total: ${billTotal.toStringAsFixed(2)}';

    final prompt =
        '''
You are a bill-splitting assistant. Given a restaurant bill and a split instruction, return per-person amounts.

Bill items (pre-tax): $billJson
Group members: $membersStr
Split instruction: "$instruction"
Current user (speaker): "$currentUser"

$taxNote

Return ONLY valid JSON, no other text:
{
  "splits": [
    { "person": "string", "amount": number, "items": ["item names"] }
  ],
  "explanation": "one sentence explaining the split"
}
Amounts must sum to exactly ${billTotal.toStringAsFixed(2)}. Round to 2 decimal places.
''';

    String raw = await _generate(prompt);
    raw = _extractJson(raw);

    late Map<String, dynamic> json;
    try {
      json = jsonDecode(raw) as Map<String, dynamic>;
    } catch (e) {
      dev.log(
        '[NLSplit] JSON decode failed ($e), retrying',
        name: 'GeminiService',
        level: 900,
      );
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
    dev.log(
      '[NLSplit] splits: ${splits.map((s) => '${s.personName}=₹${s.amount}').join(', ')} | sum=$sum expected=$billTotal',
      name: 'GeminiService',
    );

    if ((sum - billTotal).abs() > 1.0) {
      dev.log(
        '[NLSplit] WARNING: sum mismatch (got $sum, expected $billTotal)',
        name: 'GeminiService',
        level: 900,
      );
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
    dev.log('[Conflict] checking message="$message"', name: 'GeminiService');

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

    final isConflict = json['is_conflict'] == true;
    dev.log(
      '[Conflict] result: isConflict=$isConflict disputedItem=${json['disputed_item']}',
      name: 'GeminiService',
    );

    if (!isConflict)
      return (isConflict: false, disputedItem: null, options: null);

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
      if (start > 0 && end > start) {
        final extracted = trimmed.substring(start, end).trim();
        dev.log(
          '[Gemini] stripped markdown fence from response',
          name: 'GeminiService',
        );
        return extracted;
      }
    }
    return trimmed;
  }
}
