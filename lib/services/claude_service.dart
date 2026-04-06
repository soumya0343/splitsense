import 'dart:convert';
import 'dart:developer' as dev;
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import '../core/constants.dart';
import '../models/bill_item.dart';
import '../models/split_entry.dart';
import '../models/group.dart';

// ---------------------------------------------------------------------------
// Supporting types
// ---------------------------------------------------------------------------

/// A single tax line extracted from the bill image.
class TaxLine {
  final String name; // e.g. "CGST", "Service Charge"
  final double percent; // percentage relative to subtotal
  final double amount; // rupee amount on the bill
  final String appliesTo; // "all" | "alcohol"

  const TaxLine({
    required this.name,
    required this.percent,
    required this.amount,
    required this.appliesTo,
  });

  factory TaxLine.fromJson(Map<String, dynamic> j) => TaxLine(
    name: j['name'] as String? ?? 'Tax',
    percent: (j['percent'] as num?)?.toDouble() ?? 0.0,
    amount: (j['amount'] as num?)?.toDouble() ?? 0.0,
    appliesTo: j['applies_to'] as String? ?? 'all',
  );
}

/// Routing hint for which backend to use for a given AI task.
enum _TaskType { ocrVision, nlSplit, conflict }

/// All AI calls — Gemini 2.5 Flash-Lite (OCR) · Groq llama-3.3-70b (NL split) · Groq key-2 (conflict).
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
  // Task-based routing — each task gets a dedicated primary key
  // ---------------------------------------------------------------------------

  /// Route each task type to its own primary backend to spread API key load.
  /// - OCR (vision)  → Gemini primary → Groq vision fallback
  /// - NL Split      → Groq key-1 primary → Gemini fallback
  /// - Conflict      → Groq key-2 primary → Groq key-3 fallback
  Future<String> _generateForTask(
    _TaskType task,
    String prompt, {
    DataPart? imagePart,
  }) async {
    switch (task) {
      case _TaskType.ocrVision:
        // Gemini is the only viable primary for vision
        try {
          return await _generateGemini(prompt, imagePart: imagePart);
        } catch (_) {
          return _generateGroq(prompt, imagePart: imagePart, keyIndex: 0);
        }
      case _TaskType.nlSplit:
        // Groq key-1 primary (faster for text), Gemini fallback
        try {
          return await _generateGroq(prompt, imagePart: null, keyIndex: 0);
        } catch (_) {
          return _generateGemini(prompt, imagePart: null);
        }
      case _TaskType.conflict:
        // Groq key-2 primary, key-3 fallback
        try {
          return await _generateGroq(prompt, imagePart: null, keyIndex: 1);
        } catch (_) {
          return _generateGroq(prompt, imagePart: null, keyIndex: 2);
        }
    }
  }

  // ---------------------------------------------------------------------------
  // Core Gemini call
  // ---------------------------------------------------------------------------

  Future<String> _generateGemini(
    String prompt, {
    DataPart? imagePart,
    int retries = 0,
  }) async {
    final apiKey = AppConstants.geminiApiKey;
    if (apiKey.isEmpty) {
      throw Exception(
        'Gemini API key not configured. Add GEMINI_API_KEY to your .env file.',
      );
    }

    final callType = imagePart != null ? 'vision' : 'text';
    dev.log(
      '[Gemini] → $callType | promptLen=${prompt.length} | attempt=${retries + 1}',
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
        '[Gemini] ← OK | ${sw.elapsedMilliseconds}ms | responseLen=${text?.length ?? 0}',
        name: 'GeminiService',
      );
      if (text == null || text.isEmpty)
        throw Exception('Empty response from Gemini');
      return text;
    } catch (e, st) {
      sw.stop();
      final errorMsg = e.toString();
      dev.log(
        '[Gemini] ✗ ${sw.elapsedMilliseconds}ms: $errorMsg',
        name: 'GeminiService',
        level: 1000,
        error: e,
        stackTrace: st,
      );

      final isHardError =
          errorMsg.contains('quota') ||
          errorMsg.contains('RESOURCE_EXHAUSTED') ||
          errorMsg.contains('API key') ||
          errorMsg.contains('PERMISSION_DENIED') ||
          errorMsg.contains('INVALID_ARGUMENT');

      if (!isHardError && retries < AppConstants.apiMaxRetries) {
        await Future.delayed(Duration(milliseconds: 600 * (retries + 1)));
        return _generateGemini(
          prompt,
          imagePart: imagePart,
          retries: retries + 1,
        );
      }
      rethrow;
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
      List<TaxLine> taxLines,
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

    // New prompt: returns individual tax lines so Dart can aggregate correctly.
    const prompt = '''
You are an expert restaurant bill parser. Extract every line item AND every tax/charge line.

RULES:
1. Find SUBTOTAL (sum of food items before any tax).
2. List EVERY tax line separately — do NOT merge them. Common examples:
   - CGST 2.5%, SGST 2.5% (GST family)
   - Service Charge 10%, Cess 0.5% (service family)
   - VAT on alcohol only
3. Mark "applies_to": "all" for food taxes, "alcohol" for VAT on drinks.
4. TOTAL = SUBTOTAL + sum of all tax amounts.
5. Mark "is_alcohol": true for beer/wine/spirits/cocktails/liquor items.

Return ONLY valid JSON, no explanations:
{
  "restaurant": "name",
  "items": [
    { "name": "...", "quantity": num, "unit_price": num, "total": num, "is_alcohol": bool, "assigned_to": [] }
  ],
  "subtotal": num,
  "taxes": [
    { "name": "CGST", "percent": 2.5, "amount": 50.0, "applies_to": "all" },
    { "name": "SGST", "percent": 2.5, "amount": 50.0, "applies_to": "all" }
  ],
  "total": num
}
Use [] for taxes if none found. Currency INR only.
''';

    final imageBytes = base64Decode(imageBase64);
    final imagePart = DataPart('image/jpeg', imageBytes);

    // Helper to parse the raw JSON map into our typed result.
    Map<String, dynamic> _parseOcrJson(String raw) =>
        jsonDecode(_extractJson(raw)) as Map<String, dynamic>;

    Map<String, dynamic> json;
    String raw = await _generateForTask(
      _TaskType.ocrVision,
      prompt,
      imagePart: imagePart,
    );
    try {
      json = _parseOcrJson(raw);
    } catch (e) {
      dev.log(
        '[OCR] JSON decode failed ($e), retrying',
        name: 'GeminiService',
        level: 900,
      );
      raw = await _generateForTask(
        _TaskType.ocrVision,
        '$prompt\nIMPORTANT: Return ONLY the JSON object, absolutely nothing else.',
        imagePart: imagePart,
      );
      json = _parseOcrJson(raw);
    }

    // Parse items
    final itemsJson = (json['items'] as List<dynamic>?) ?? [];
    final items = itemsJson
        .asMap()
        .entries
        .map(
          (e) =>
              BillItem.fromJson(e.value as Map<String, dynamic>, 'i${e.key}'),
        )
        .toList();

    // Parse individual tax lines
    final taxesJson = (json['taxes'] as List<dynamic>?) ?? [];
    final taxLines = taxesJson
        .map((t) => TaxLine.fromJson(t as Map<String, dynamic>))
        .toList();

    final subtotal = (json['subtotal'] as num?)?.toDouble() ?? 0.0;
    var total = (json['total'] as num?)?.toDouble() ?? 0.0;

    // Dart-side aggregation: classify each tax line
    double gstPercent = 0.0;
    double serviceChargePercent = 0.0;
    double vatPercent = 0.0;

    final gstNames = RegExp(r'cgst|sgst|igst|gst', caseSensitive: false);
    final vatNames = RegExp(r'vat', caseSensitive: false);

    for (final t in taxLines) {
      if (vatNames.hasMatch(t.name) || t.appliesTo == 'alcohol') {
        // VAT: percent is relative to alcohol subtotal, but we store as % of
        // overall subtotal for UI purposes — accumulate raw percent from bill.
        vatPercent += t.percent;
      } else if (gstNames.hasMatch(t.name)) {
        gstPercent += t.percent;
      } else {
        // service charge, cess, gratuity, or unknown — goes to service bucket
        serviceChargePercent += t.percent;
      }
    }

    // Round to 1 decimal
    gstPercent = _round1(gstPercent);
    serviceChargePercent = _round1(serviceChargePercent);
    vatPercent = _round1(vatPercent);

    // Cross-validate: if LLM total differs > 5% from computed total, use computed.
    if (subtotal > 0) {
      final alcoholSubtotal = items
          .where((i) => i.isAlcohol)
          .fold(0.0, (s, i) => s + i.total);
      final foodSubtotal = subtotal - alcoholSubtotal;
      final computedTotal =
          foodSubtotal * (1 + gstPercent / 100 + serviceChargePercent / 100) +
          alcoholSubtotal *
              (1 +
                  gstPercent / 100 +
                  serviceChargePercent / 100 +
                  vatPercent / 100);
      final diffPct = subtotal > 0
          ? ((total - computedTotal) / subtotal * 100).abs()
          : 0.0;

      dev.log(
        '[OCR] parsed ${items.length} items | gst=$gstPercent% sc=$serviceChargePercent% vat=$vatPercent% '
        '| subtotal=$subtotal lLMTotal=$total computed=$computedTotal diffPct=${diffPct.toStringAsFixed(1)}%',
        name: 'GeminiService',
      );

      if (diffPct > 15.0) {
        dev.log(
          '[OCR] Total mismatch >15%, using computed total',
          name: 'GeminiService',
          level: 900,
        );
        total = double.parse(computedTotal.toStringAsFixed(2));
      }

      // If no tax lines were found but total > subtotal, derive GST from the difference
      if (taxLines.isEmpty && total > subtotal) {
        final impliedTax = total - subtotal;
        final impliedGstPct = _round1(impliedTax / subtotal * 100);
        gstPercent = impliedGstPct;
        dev.log(
          '[OCR] No tax lines found; derived implied gst=${impliedGstPct}% from total-subtotal',
          name: 'GeminiService',
          level: 900,
        );
      }
    }

    return (
      restaurant: json['restaurant'] as String? ?? 'Restaurant',
      items: items,
      taxLines: taxLines,
      subtotal: subtotal,
      gstPercent: gstPercent,
      serviceChargePercent: serviceChargePercent,
      vatPercent: vatPercent,
      total: total,
    );
  }

  // ---------------------------------------------------------------------------
  // NL Split Engine — LLM assigns items, Dart computes amounts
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

    // Simplify the bill for the LLM prompt: just index + name + total
    final billSummary = billItems
        .asMap()
        .entries
        .map(
          (e) =>
              '${e.key}: "${e.value.name}" (₹${e.value.total.toStringAsFixed(2)})${e.value.isAlcohol ? " [alcohol]" : ""}',
        )
        .join('\n');
    final membersStr = members.join(', ');

    // LLM is asked ONLY for item-to-person assignments. Dart computes amounts.
    final prompt =
        '''
You are a bill-splitting assistant. Your ONLY job is to figure out which items each person should pay for.
Do NOT compute totals or amounts — that will be done separately.

Bill items (numbered):
$billSummary

Group members: $membersStr
Split instruction: "$instruction"
Current user (speaker): "$currentUser"

Rules:
- Every item must be assigned to at least one person.
- If an item is shared, list all sharers.
- If instruction says "split equally", assign ALL items to ALL members.
- If instruction says one person pays for specific items, assign only to them.

Return ONLY valid JSON:
{
  "assignments": [
    { "item_index": 0, "assigned_to": ["PersonA", "PersonB"] }
  ],
  "explanation": "one sentence"
}
''';

    String raw = await _generateForTask(_TaskType.nlSplit, prompt);
    raw = _extractJson(raw);

    Map<String, dynamic> json;
    try {
      json = jsonDecode(raw) as Map<String, dynamic>;
    } catch (e) {
      dev.log(
        '[NLSplit] JSON decode failed ($e), retrying',
        name: 'GeminiService',
        level: 900,
      );
      raw = await _generateForTask(
        _TaskType.nlSplit,
        '$prompt\nReturn ONLY the JSON object, nothing else.',
      );
      raw = _extractJson(raw);
      json = jsonDecode(raw) as Map<String, dynamic>;
    }

    final assignmentsJson = (json['assignments'] as List<dynamic>?) ?? [];
    final explanation = json['explanation'] as String? ?? instruction;

    // Apply assignments back to BillItem list
    final assignedItems = List<BillItem>.from(billItems);
    for (final a in assignmentsJson) {
      final aMap = a as Map<String, dynamic>;
      final idx = aMap['item_index'] as int? ?? -1;
      final assignedTo = ((aMap['assigned_to'] as List<dynamic>?) ?? [])
          .map((e) => e as String)
          .toList();
      if (idx >= 0 && idx < assignedItems.length && assignedTo.isNotEmpty) {
        assignedItems[idx] = assignedItems[idx].copyWith(
          assignedTo: assignedTo,
        );
      }
    }

    // Dart-side deterministic amount computation
    final splits = _computeSplits(
      items: assignedItems,
      members: members,
      subtotal: subtotal,
      gstPercent: gstPercent,
      serviceChargePercent: serviceChargePercent,
      vatPercent: vatPercent,
      billTotal: billTotal,
    );

    dev.log(
      '[NLSplit] deterministic splits: ${splits.map((s) => '${s.personName}=₹${s.amount}').join(', ')} | '
      'sum=${splits.fold(0.0, (s, e) => s + e.amount).toStringAsFixed(2)} expected=$billTotal',
      name: 'GeminiService',
    );

    return (splits: splits, explanation: explanation);
  }

  // ---------------------------------------------------------------------------
  // Conflict Detection — LLM identifies dispute + reassignments, Dart recomputes
  // ---------------------------------------------------------------------------

  Future<
    ({bool isConflict, String? disputedItem, List<ConflictOption>? options})
  >
  detectConflict({
    required String message,
    required List<SplitEntry> currentSplit,
    // Bill context for deterministic recomputation
    List<BillItem>? billItems,
    double subtotal = 0,
    double gstPercent = 0,
    double serviceChargePercent = 0,
    double vatPercent = 0,
    double billTotal = 0,
  }) async {
    dev.log('[Conflict] checking message="$message"', name: 'GeminiService');

    final members = currentSplit.map((s) => s.personName).toList();
    final membersStr = members.join(', ');
    final splitSummary = currentSplit
        .map(
          (s) =>
              '${s.personName}: ₹${s.amount.toStringAsFixed(2)} (${s.items.join(", ")})',
        )
        .join('\n');

    // Include bill items if available for grounded reasoning
    final billSummary = (billItems != null && billItems.isNotEmpty)
        ? billItems
              .asMap()
              .entries
              .map(
                (e) =>
                    '${e.key}: "${e.value.name}" ₹${e.value.total.toStringAsFixed(2)}${e.value.isAlcohol ? " [alcohol]" : ""}',
              )
              .join('\n')
        : 'Not available';

    final prompt =
        '''
You are monitoring a group chat for bill disputes.
Latest message: "$message"

Current split:
$splitSummary

Bill items:
$billSummary

Group members: $membersStr

Does this message indicate a dispute about the bill split?

If YES, identify the disputed item and suggest 3 resolution options as ITEM REASSIGNMENTS.
Do NOT compute amounts — just say who should be assigned to each item.

Return JSON:
{
  "is_conflict": true,
  "disputed_item": "item name from bill",
  "options": [
    { "id": 1, "label": "Split disputed item among all",
      "item_reassignments": { "item name": ["all members list"] },
      "item_removals": [] },
    { "id": 2, "label": "Assign to original orderer only",
      "item_reassignments": { "item name": ["one person"] },
      "item_removals": [] },
    { "id": 3, "label": "Remove disputed item from bill",
      "item_reassignments": {},
      "item_removals": ["item name"] }
  ]
}
If NO conflict, return: { "is_conflict": false }
Return ONLY valid JSON.
''';

    String raw = await _generateForTask(_TaskType.conflict, prompt);
    raw = _extractJson(raw);
    final json = jsonDecode(raw) as Map<String, dynamic>;

    final isConflict = json['is_conflict'] == true;
    dev.log(
      '[Conflict] isConflict=$isConflict disputedItem=${json['disputed_item']}',
      name: 'GeminiService',
    );

    if (!isConflict)
      return (isConflict: false, disputedItem: null, options: null);

    // Build options — recompute amounts deterministically if we have bill items
    final optionsJson = (json['options'] as List<dynamic>?) ?? [];
    final options = optionsJson.map((o) {
      final oMap = o as Map<String, dynamic>;
      final label = oMap['label'] as String? ?? 'Option';
      final id = oMap['id'] as int? ?? 0;

      List<SplitEntry> newSplits;
      if (billItems != null && billItems.isNotEmpty && billTotal > 0) {
        // Build updated item list from reassignments + removals
        final reassignments =
            (oMap['item_reassignments'] as Map<String, dynamic>?) ?? {};
        final removals = ((oMap['item_removals'] as List<dynamic>?) ?? [])
            .map((e) => (e as String).toLowerCase())
            .toSet();

        final updatedItems = billItems
            .where((item) => !removals.contains(item.name.toLowerCase()))
            .map((item) {
              final reassigned = reassignments.entries
                  .where((e) => e.key.toLowerCase() == item.name.toLowerCase())
                  .firstOrNull;
              if (reassigned == null) return item;
              final newAssigned = (reassigned.value as List<dynamic>)
                  .map((e) => e as String)
                  .toList();
              return item.copyWith(assignedTo: newAssigned);
            })
            .toList();

        // Recompute subtotal after removals
        final newSubtotal = updatedItems.fold(0.0, (s, i) => s + i.total);
        final removalRatio = newSubtotal > 0 && subtotal > 0
            ? newSubtotal / subtotal
            : 1.0;
        final newBillTotal = double.parse(
          (billTotal * removalRatio).toStringAsFixed(2),
        );

        newSplits = _computeSplits(
          items: updatedItems,
          members: members,
          subtotal: newSubtotal,
          gstPercent: gstPercent,
          serviceChargePercent: serviceChargePercent,
          vatPercent: vatPercent,
          billTotal: newBillTotal,
        );
      } else {
        // Fallback: keep existing splits unchanged
        newSplits = currentSplit;
      }

      return ConflictOption(id: id, label: label, newSplits: newSplits);
    }).toList();

    return (
      isConflict: true,
      disputedItem: json['disputed_item'] as String?,
      options: options,
    );
  }

  // ---------------------------------------------------------------------------
  // Deterministic split computation
  // ---------------------------------------------------------------------------

  // Public wrapper for testing only
  // ignore: invalid_use_of_visible_for_testing_member
  List<SplitEntry> computeSplitsForTest({
    required List<BillItem> items,
    required List<String> members,
    required double subtotal,
    required double gstPercent,
    required double serviceChargePercent,
    required double vatPercent,
    required double billTotal,
  }) => _computeSplits(
    items: items,
    members: members,
    subtotal: subtotal,
    gstPercent: gstPercent,
    serviceChargePercent: serviceChargePercent,
    vatPercent: vatPercent,
    billTotal: billTotal,
  );

  /// Computes per-person amounts from item assignments + tax rates.
  /// This is pure arithmetic — no LLM involved — so results are always exact.
  List<SplitEntry> _computeSplits({
    required List<BillItem> items,
    required List<String> members,
    required double subtotal,
    required double gstPercent,
    required double serviceChargePercent,
    required double vatPercent,
    required double billTotal,
  }) {
    // 1. Compute each person's food subtotal
    final personFoodSubtotal = <String, double>{
      for (final m in members) m: 0.0,
    };
    final personAlcoholSubtotal = <String, double>{
      for (final m in members) m: 0.0,
    };
    final personItemNames = <String, List<String>>{
      for (final m in members) m: [],
    };

    for (final item in items) {
      final sharers = item.assignedTo.where(members.contains).toList();
      if (sharers.isEmpty) {
        // Unassigned item — split among everyone
        final totalPaise = (item.total * 100).round();
        final sharePaise = totalPaise ~/ members.length;
        final remainderPaise = totalPaise % members.length;
        for (int i = 0; i < members.length; i++) {
          final amountPaise = sharePaise + (i < remainderPaise ? 1 : 0);
          final amount = amountPaise / 100.0;
          if (item.isAlcohol) {
            personAlcoholSubtotal[members[i]] =
                (personAlcoholSubtotal[members[i]] ?? 0) + amount;
          } else {
            personFoodSubtotal[members[i]] =
                (personFoodSubtotal[members[i]] ?? 0) + amount;
          }
          personItemNames[members[i]]!.add(item.name);
        }
      } else {
        // Split among assigned sharers only - distribute remainder round-robin
        final totalPaise = (item.total * 100).round();
        final sharePaise = totalPaise ~/ sharers.length;
        final remainderPaise = totalPaise % sharers.length;
        for (int i = 0; i < sharers.length; i++) {
          final amountPaise = sharePaise + (i < remainderPaise ? 1 : 0);
          final amount = amountPaise / 100.0;
          if (item.isAlcohol) {
            personAlcoholSubtotal[sharers[i]] =
                (personAlcoholSubtotal[sharers[i]] ?? 0) + amount;
          } else {
            personFoodSubtotal[sharers[i]] =
                (personFoodSubtotal[sharers[i]] ?? 0) + amount;
          }
          personItemNames[sharers[i]]!.add(item.name);
        }
      }
    }

    // 2. Apply taxes proportionally
    final gstFactor = gstPercent / 100;
    final scFactor = serviceChargePercent / 100;
    final vatFactor = vatPercent / 100;

    final rawAmounts = <String, double>{};
    for (final m in members) {
      final food = personFoodSubtotal[m] ?? 0.0;
      final alcohol = personAlcoholSubtotal[m] ?? 0.0;
      rawAmounts[m] =
          food * (1 + gstFactor + scFactor) +
          alcohol * (1 + gstFactor + scFactor + vatFactor);
    }

    // 3. Scale proportionally to billTotal, then round and fix penny remainder.
    //    This ensures a manually-edited total or a VAT-computation variance does
    //    not dump ₹100+ onto a single person — it spreads fairly.
    final rawTotal = rawAmounts.values.fold(0.0, (s, v) => s + v);
    final scaleFactor = rawTotal > 0 ? billTotal / rawTotal : 1.0;

    // Apply scale and round
    final rounded = <String, double>{};
    for (final m in members) {
      rounded[m] = double.parse(((rawAmounts[m] ?? 0.0) * scaleFactor).toStringAsFixed(2));
    }

    // Fix rounding remainder (always ≤ 1 paise × n members) on largest share
    final currentSum = rounded.values.fold(0.0, (s, v) => s + v);
    final diff = double.parse((billTotal - currentSum).toStringAsFixed(2));
    if (diff.abs() > 0 && rounded.isNotEmpty) {
      final largest = rounded.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
      rounded[largest] = double.parse((rounded[largest]! + diff).toStringAsFixed(2));
    }

    dev.log(
      '[ComputeSplits] ${rounded.entries.map((e) => '${e.key}=₹${e.value}').join(', ')} | '
      'sum=${rounded.values.fold(0.0, (s, v) => s + v).toStringAsFixed(2)} target=$billTotal',
      name: 'GeminiService',
    );

    return members
        .map(
          (m) => SplitEntry(
            personName: m,
            amount: rounded[m] ?? 0.0,
            items: personItemNames[m] ?? [],
            taxShare:
                ((personFoodSubtotal[m] ?? 0) +
                    (personAlcoholSubtotal[m] ?? 0)) *
                gstFactor,
            serviceChargeShare:
                ((personFoodSubtotal[m] ?? 0) +
                    (personAlcoholSubtotal[m] ?? 0)) *
                scFactor,
          ),
        )
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  double _round1(double v) => double.parse(v.toStringAsFixed(1));

  String _extractJson(String raw) {
    final trimmed = raw.trim();
    // Strip markdown fences (```json ... ``` or ``` ... ```)
    if (trimmed.contains('```')) {
      final start = trimmed.indexOf('\n', trimmed.indexOf('```')) + 1;
      final end = trimmed.lastIndexOf('```');
      if (start > 0 && end > start) {
        return trimmed.substring(start, end).trim();
      }
    }
    // Extract first {...} block as a safety net
    final braceStart = trimmed.indexOf('{');
    final braceEnd = trimmed.lastIndexOf('}');
    if (braceStart >= 0 && braceEnd > braceStart) {
      return trimmed.substring(braceStart, braceEnd + 1);
    }
    return trimmed;
  }
}
