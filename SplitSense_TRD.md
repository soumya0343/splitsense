# SplitSense — Technical Requirements Document

**Version:** 1.0  
**Team:** Lib Gang Lite — Sakshi Shahani, Soumya Gupta  
**Institution:** BITS Pilani  
**Hackathon:** Fin-O-Hack 2026 · Assets DTU × Paytm  
**Track:** AI for Paytm Users  
**Platform:** Flutter (iOS + Android)  
**Date:** April 2026

---

## 1. Executive Summary

SplitSense is an AI-powered group bill-splitting system built natively for mobile. It eliminates the friction of group payments by combining OCR bill parsing, natural language split instructions, AI-driven conflict resolution, and a graph-based debt minimisation solver — all integrated with UPI for one-tap settlement.

The core promise: **one sentence, zero follow-ups.**

---

## 2. Problem Statement

Group payments in India are broken across four dimensions:

| Problem | Impact |
|---|---|
| Manual bill entry with wrong math | Avg receipt has 8–12 line items, each misattributed cost causes an argument |
| Awkward payment reminders | A single unsettled ₹200 can sour a 3-day trip |
| Too many transactions | A 4-person outing spawns 6 separate transfers |
| No unified pay + track loop | Users switch between 2–3 apps per split — Splitwise, Paytm, WhatsApp |

**Key stats:**
- 46.8% of people who lent money to friends said it caused serious conflict
- 80% prefer paying only for what they ordered but social friction prevents it
- 43% of users who uninstall split apps cite poor UX or lack of automation

---

## 3. Solution Overview

SplitSense is a Flutter mobile application with the following core loop:

```
Snap bill → Say how to split → Group auto-created → Conflicts resolved in chat
→ Graph solver minimises transactions → 1-tap UPI settlement → Trust score updated
```

**Key differentiators vs Splitwise / GPay / Paytm:**

| Feature | Splitwise | GPay/Paytm | SplitSense |
|---|---|---|---|
| Bill scan + OCR | No | No | Yes |
| Natural language + voice | No | No | Yes |
| Proportional tax splitting | No | No | Yes |
| Chat conflict resolution | No | No | Yes |
| Graph debt minimisation | No | No | Yes |
| UPI payment | No | Yes | Yes (deep link) |
| Trust score + gamification | No | No | Yes |
| Auto group creation | No | No | Yes |

---

## 4. Technical Architecture

### 4.1 High-Level Architecture

```
┌─────────────────────────────────────────────────────┐
│                  Flutter App (Client)                │
│                                                     │
│   ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────┐ │
│   │  Snap    │ │  Chat    │ │  Settle  │ │Trust │ │
│   │  Screen  │ │  Screen  │ │  Screen  │ │Screen│ │
│   └────┬─────┘ └────┬─────┘ └────┬─────┘ └──┬───┘ │
│        │            │            │           │     │
│   ┌────▼────────────▼────────────▼───────────▼───┐ │
│   │              Riverpod State Layer             │ │
│   │  SplitProvider · GroupProvider · TrustProvider│ │
│   └────┬───────────────────────────┬─────────────┘ │
│        │                           │               │
│   ┌────▼──────────┐    ┌───────────▼─────────────┐ │
│   │  AI Service   │    │    Local Services        │ │
│   │  (Claude API) │    │  GraphSolver · Storage   │ │
│   └────┬──────────┘    └───────────┬─────────────┘ │
└────────┼───────────────────────────┼───────────────┘
         │                           │
    ┌────▼────────┐           ┌──────▼──────┐
    │ Anthropic   │           │  Shared     │
    │ Claude API  │           │  Preferences│
    │ (vision +   │           │  (local)    │
    │  messages)  │           └─────────────┘
    └─────────────┘
```

### 4.2 Technology Stack

| Layer | Technology | Justification |
|---|---|---|
| Framework | Flutter 3.x (Dart) | Pixel-perfect UI on both platforms, single codebase |
| State management | Riverpod 2.x (AsyncNotifierProvider) | Handles async AI calls cleanly, no loading boolean boilerplate |
| Navigation | GoRouter | Declarative, deep-link ready |
| AI engine | Anthropic Claude API (claude-sonnet-4-20250514) | NL split parsing + vision OCR + conflict resolution |
| Camera | camera_plus | Full camera control, works on iOS + Android |
| Voice | speech_to_text | On-device, offline, no API cost |
| HTTP | http (Dart) | Claude API calls |
| UPI payments | url_launcher | Deep link to Paytm/GPay/PhonePe — no merchant account needed |
| Local persistence | shared_preferences | Trip data, trust scores, group state |
| Animations | flutter_animate + lottie | Scan animation, confetti on settle |
| Styling | Material 3 | Native feel, dark mode built-in |

### 4.3 Project Structure

```
splitsense/
├── lib/
│   ├── main.dart
│   ├── app.dart                    # GoRouter setup, theme
│   ├── core/
│   │   ├── constants.dart          # API keys, UPI schemes
│   │   ├── theme.dart              # Material 3 color scheme
│   │   └── extensions.dart        # Dart utility extensions
│   ├── models/
│   │   ├── bill_item.dart          # Single line item from OCR
│   │   ├── split_entry.dart        # Person → amount mapping
│   │   ├── group.dart              # Trip group with members
│   │   ├── transaction.dart        # Minimised payment edge
│   │   └── trust_score.dart        # Points, badges, history
│   ├── services/
│   │   ├── claude_service.dart     # All Claude API calls
│   │   ├── graph_solver.dart       # Debt minimisation algorithm
│   │   ├── upi_service.dart        # UPI deep-link construction
│   │   ├── storage_service.dart    # SharedPreferences wrapper
│   │   └── notification_service.dart
│   ├── providers/
│   │   ├── split_provider.dart     # Current bill + split state
│   │   ├── group_provider.dart     # Trip group + chat messages
│   │   └── trust_provider.dart     # Trust scores + badges
│   └── screens/
│       ├── snap/
│       │   ├── snap_screen.dart
│       │   ├── bill_preview_card.dart
│       │   └── scan_overlay.dart
│       ├── chat/
│       │   ├── chat_screen.dart
│       │   ├── message_bubble.dart
│       │   └── conflict_card.dart
│       ├── settle/
│       │   ├── settle_screen.dart
│       │   ├── transaction_tile.dart
│       │   └── settlement_summary.dart
│       └── trust/
│           ├── trust_screen.dart
│           ├── leaderboard_tile.dart
│           └── badge_chip.dart
├── assets/
│   ├── lottie/
│   │   ├── scan.json
│   │   └── confetti.json
│   └── fonts/
├── pubspec.yaml
└── test/
    ├── graph_solver_test.dart
    └── claude_service_test.dart
```

---

## 5. Feature Requirements

### 5.1 Feature 1 — Snap & Parse (OCR)

**Description:** User photographs a restaurant bill. The app extracts all line items, prices, quantities, and taxes using Claude's vision capability.

**User flow:**
1. User taps Snap tab
2. Camera opens with scan overlay animation (Lottie)
3. User captures bill image
4. Image converted to base64, sent to Claude vision API
5. Claude returns structured JSON of bill items
6. Bill preview card displays parsed items
7. User can edit any item before proceeding

**Claude prompt for OCR:**
```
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
```

**Technical requirements:**
- Image compression before upload: max 1MB, JPEG quality 85
- Timeout: 10 seconds, with retry once on failure
- OCR must handle: printed receipts, handwritten bills, digital screenshots
- Taxes always split proportionally to item value, never equally

**Acceptance criteria:**
- Bill parsed in under 3 seconds on average
- Supports bills up to 30 line items
- Tax and service charge correctly apportioned per item

---

### 5.2 Feature 2 — NL Split Engine

**Description:** User types or speaks a single sentence describing how to split the bill. Claude interprets it and produces a per-person amount breakdown.

**Supported split variations (50+):**

| Input | Interpretation |
|---|---|
| "Split equally" | All items divided evenly |
| "Pizza for all, beers are mine" | Beers assigned to speaker, rest split |
| "Priya and I share the pasta" | Pasta split between two people |
| "Rahul had the starters" | All starters assigned to Rahul |
| "Everyone except Dev had dessert" | Dessert split excluding Dev |
| "I'll cover the whole thing" | Speaker pays full amount |
| "Split by what we ordered" | Itemised per-person assignment |

**Claude prompt for NL split:**
```
You are a bill-splitting assistant. Given a restaurant bill and a split instruction, 
return per-person amounts.

Bill items: {bill_json}
Group members: {members_list}
Split instruction: "{user_instruction}"
Current user (speaker): "{current_user}"

Return ONLY valid JSON, no other text:
{
  "splits": [
    { "person": "string", "amount": number, "items": ["item names"] }
  ],
  "explanation": "one sentence explaining the split"
}
Amounts must sum to the bill total. Round to 2 decimal places.
```

**Voice input:**
- Uses `speech_to_text` package — fully on-device, no API call
- Works in ambient noise (restaurant environment)
- Mic button in chat input bar with live transcription display
- Auto-submits after 1.5s of silence

**Technical requirements:**
- Response time target: under 2 seconds
- Fallback: if Claude returns invalid JSON, retry once with stricter prompt
- All amounts validated to sum to bill total before display

---

### 5.3 Feature 3 — Group Chat + Conflict Resolution

**Description:** A trip group is auto-created when the first bill is uploaded. All split activity appears as chat messages. Disputes are detected by Claude and resolved in-place.

**Group auto-creation:**
- Triggered on first bill upload
- Group name defaults to "Trip — {restaurant name}" or user-named
- All members added from contacts or manual entry
- Running balance shown in chat header

**Chat message types:**

| Type | Trigger | Appearance |
|---|---|---|
| Split announcement | New split generated | Blue card with per-person breakdown |
| Conflict message | Member sends dispute text | Yellow warning card |
| Resolution card | Claude detects conflict | 3-option tap card |
| Settlement update | Member pays | Green tick with amount |
| Trust update | Fast payer | Badge notification bubble |

**Conflict detection prompt:**
```
You are monitoring a group chat for bill disputes. 
Latest message: "{message}"
Current split: {split_json}

Does this message indicate a dispute about the bill split? 
If yes, return JSON:
{
  "is_conflict": true,
  "disputed_item": "string",
  "options": [
    { "id": 1, "label": "Split among all", "new_splits": [...] },
    { "id": 2, "label": "Split among Rahul & Dev only", "new_splits": [...] },
    { "id": 3, "label": "Remove it entirely", "new_splits": [...] }
  ]
}
If no conflict, return: { "is_conflict": false }
```

**Technical requirements:**
- Messages persisted locally via SharedPreferences
- Chat state survives app restart
- Conflict card appears inline within 2 seconds of dispute message
- Tap on resolution option immediately rebuilds split, no confirmation dialog

---

### 5.4 Feature 4 — Graph Debt Minimisation Solver

**Description:** Given N people with balances (positive = owed money, negative = owes money), compute the minimum number of transactions to settle all debts.

**Algorithm — Greedy Min-Cash-Flow:**

```dart
List<Transaction> solve(Map<String, double> balances) {
  // 1. Separate into creditors (positive) and debtors (negative)
  // 2. Sort both lists by absolute amount descending
  // 3. Match largest creditor with largest debtor
  // 4. Create transaction, reduce both balances
  // 5. Repeat until all balances are zero
  // Result: always ≤ N-1 transactions for N people
}
```

**Example:**
```
Input:  Rahul owes ₹400, Dev owes ₹236, Ankit owes ₹194, Meera owes ₹312
        Priya is owed ₹712, others owed ₹430

Output: 4 transactions instead of 30
  Dev → Rahul ₹236
  Ankit → Rahul ₹194  
  Meera → Priya ₹312
  Rahul → Priya ₹400
```

**Technical requirements:**
- Pure Dart, no external dependencies
- Handles floating point: round all amounts to 2 decimal places before solving
- Must handle edge case: person owes themselves (skip)
- Tested with unit tests for groups of 2–10 people
- Result displayed with animated list, each item appears staggered

---

### 5.5 Feature 5 — UPI Deep-Link Settlement

**Description:** Each transaction from the graph solver generates a UPI deep link. One tap opens the user's preferred UPI app (Paytm, GPay, PhonePe, BHIM) pre-filled with amount and recipient.

**UPI deep-link format:**
```
upi://pay?pa={vpa}&pn={name}&am={amount}&cu=INR&tn={note}
```

**Example:**
```
upi://pay?pa=rahul@paytm&pn=Rahul%20Sharma&am=400.00&cu=INR&tn=Goa%20Trip%20split
```

**Implementation:**
```dart
Future<void> settleViaUPI({
  required String vpa,
  required String name,
  required double amount,
  required String tripName,
}) async {
  final uri = Uri(
    scheme: 'upi',
    host: 'pay',
    queryParameters: {
      'pa': vpa,
      'pn': name,
      'am': amount.toStringAsFixed(2),
      'cu': 'INR',
      'tn': '$tripName split',
    },
  );
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri);
  }
}
```

**Technical requirements:**
- Works with any UPI-compliant app installed on device
- Android: `url_launcher` with `launchUrl`
- iOS: requires `LSApplicationQueriesSchemes` → `upi` in `Info.plist`
- Fallback: if no UPI app installed, show QR code with the payment details
- After returning from UPI app, show "Mark as paid?" confirmation dialog
- Settlement status persisted locally

---

### 5.6 Feature 6 — Trust Score + Gamification

**Description:** A point system that rewards fast settlement and accurate splitting. Displayed as a leaderboard within the group.

**Scoring rules:**

| Action | Points |
|---|---|
| Settle within 1 hour | +50 |
| Settle within 24 hours | +20 |
| Settle within 1 week | +5 |
| Settle after 1 week | 0 |
| Never settle | -10 |
| Raise conflict (resolved) | 0 |
| Raise false conflict | -5 |

**Badges:**

| Badge | Condition |
|---|---|
| Fast Payer | Settle within 1 hour, 3 times |
| Fair Splitter | Never raise a rejected conflict |
| Trip Pro | Complete a trip with 5+ people |
| Zero Drama | Trip settled with no conflicts |
| Instant Settler | Pay within 5 minutes |

**Nudge system (tone-aware):**

| Time since due | Nudge tone | Message |
|---|---|---|
| 0–6 hours | None | — |
| 6–24 hours | Friendly | "Hey! Settle up when you get a chance" |
| 1–3 days | Direct | "{name}, ₹{amount} is pending from the Goa trip" |
| 3–7 days | Firm | "Please settle ₹{amount} — it's been {n} days" |
| 7+ days | Formal | Local push notification only, no group message |

**Technical requirements:**
- Scores computed locally, no backend required
- Leaderboard sorted by score descending
- Animated score increment when a payment is marked settled
- Badge unlock triggers Lottie confetti animation

---

## 6. API Integration

### 6.1 Claude API

**Endpoint:** `POST https://api.anthropic.com/v1/messages`

**Authentication:** API key in header `x-api-key`

**Standard request structure:**
```dart
Future<String> callClaude({
  required String prompt,
  String? imageBase64,
  String? imageMediaType,
}) async {
  final content = <Map<String, dynamic>>[];
  
  if (imageBase64 != null) {
    content.add({
      'type': 'image',
      'source': {
        'type': 'base64',
        'media_type': imageMediaType ?? 'image/jpeg',
        'data': imageBase64,
      }
    });
  }
  
  content.add({'type': 'text', 'text': prompt});
  
  final response = await http.post(
    Uri.parse('https://api.anthropic.com/v1/messages'),
    headers: {
      'x-api-key': _apiKey,
      'anthropic-version': '2023-06-01',
      'content-type': 'application/json',
    },
    body: jsonEncode({
      'model': 'claude-sonnet-4-20250514',
      'max_tokens': 1024,
      'messages': [{'role': 'user', 'content': content}],
    }),
  );
  
  final data = jsonDecode(response.body);
  return data['content'][0]['text'] as String;
}
```

**Usage by feature:**

| Feature | Vision | Tokens | Avg latency |
|---|---|---|---|
| Bill OCR | Yes | ~800 | 2–3s |
| NL split engine | No | ~400 | 1–2s |
| Conflict detection | No | ~300 | 1s |

**Error handling:**
- HTTP 429 (rate limit): exponential backoff, max 3 retries
- HTTP 500: show user-friendly error, offer retry
- Timeout (10s): cancel and show "Try again" button
- Invalid JSON response: retry with stricter prompt once

### 6.2 UPI Deep Link

No authentication required. Standard UPI intent protocol. Tested with:
- Paytm (`net.one97.paytm`)
- Google Pay (`com.google.android.apps.nbu.paisa.user`)
- PhonePe (`com.phonepe.app`)
- BHIM (`in.org.npci.upiapp`)

---

## 7. Data Models

### 7.1 BillItem
```dart
class BillItem {
  final String id;
  final String name;
  final int quantity;
  final double unitPrice;
  final double total;
  List<String> assignedTo; // member names
}
```

### 7.2 SplitEntry
```dart
class SplitEntry {
  final String personName;
  final double amount;
  final List<String> items; // item names contributing to amount
  final double taxShare;
  final double serviceChargeShare;
}
```

### 7.3 Group
```dart
class Group {
  final String id;
  final String name;
  final List<String> members;
  final List<ChatMessage> messages;
  final DateTime createdAt;
  final String? restaurantName;
  bool isSettled;
}
```

### 7.4 Transaction (graph solver output)
```dart
class Transaction {
  final String from;
  final String to;
  final double amount;
  final String toVPA; // UPI VPA for payment
  bool isPaid;
}
```

### 7.5 TrustScore
```dart
class TrustScore {
  final String memberName;
  int points;
  final List<Badge> badges;
  final List<ScoreEvent> history;
  int get rank; // computed from group leaderboard
}
```

---

## 8. Screen Specifications

### 8.1 Snap Screen
- Full-screen camera preview with rounded corner overlay
- Lottie scan animation plays while parsing
- Bill preview card slides up from bottom after parse
- Each line item is a dismissible tile (swipe to remove)
- "Split this" CTA button at bottom → navigates to Chat

### 8.2 Chat Screen
- FlatList of messages, newest at bottom
- Input bar with text field + mic button
- Mic button: hold to record, release to transcribe
- Split announcement card: expandable, shows per-person breakdown
- Conflict card: 3 option buttons, tapping one rebuilds split in-place
- Running balance chip in app bar (e.g. "You owe ₹340")

### 8.3 Settle Screen
- Header: "X payments to settle everything"
- Transaction list from graph solver
- Each tile: avatar → amount → avatar + "Pay" button
- Tap "Pay" → opens UPI deep link
- On return: "Mark as paid?" sheet
- Progress bar: X of N settled
- Confetti Lottie fires when all settled

### 8.4 Trust Screen
- Leaderboard sorted by score
- Each row: rank, name, score, top badge
- Animated score counter on load
- Badge grid: earned badges solid, unearned greyed out
- "Group cashback: ₹50 on next order" card at bottom

---

## 9. Non-Functional Requirements

### 9.1 Performance
- App cold start: under 2 seconds
- Bill OCR end-to-end: under 3 seconds
- NL split engine response: under 2 seconds
- Graph solver: under 50ms for groups up to 20 people
- Animation frame rate: consistent 60fps

### 9.2 Offline behaviour
- Voice input: works offline (on-device `speech_to_text`)
- Previously parsed bills: accessible offline (SharedPreferences)
- Claude API calls: graceful error state with retry when offline
- UPI deep links: require internet only at payment moment

### 9.3 Platform targets
- Android: API level 24+ (Android 7.0)
- iOS: 14.0+
- Tested devices: Android physical + emulator, iOS Simulator + physical

### 9.4 Security
- Claude API key stored in `.env` file, not committed to git
- Loaded via `flutter_dotenv` package at runtime
- No user PII sent to Claude — names replaced with initials in prompts if needed
- UPI VPAs stored only locally, never transmitted to any server

---

## 10. Build & Deployment

### 10.1 Development workflow
```bash
# Run on both platforms simultaneously
flutter run -d all

# Run on specific device
flutter run -d "iPhone 15"
flutter run -d "emulator-5554"
```

### 10.2 Hackathon builds
```bash
# Android APK (fastest, sideload directly)
flutter build apk --release --split-per-abi
# Output: build/app/outputs/apk/release/app-arm64-v8a-release.apk

# iOS (requires Xcode archive)
flutter build ios --release
# Then: Xcode → Product → Archive → Distribute
```

### 10.3 Demo setup
Before handing phone to judges:
1. Pre-load Goa Trip seed data (skip auth screen)
2. Disable auto-lock on both phones
3. Have `Thalassa, Goa` bill image in camera roll
4. Ensure both phones have at least one UPI app installed
5. Set Claude API key in `.env` — confirm it has remaining quota

---

## 11. Testing Plan

### 11.1 Unit tests
- `graph_solver_test.dart`: test all edge cases — 2 people, 10 people, already balanced, single payer
- `claude_service_test.dart`: mock HTTP responses, test JSON parsing, test retry logic

### 11.2 Manual test scenarios

| Scenario | Steps | Expected |
|---|---|---|
| Happy path | Snap → "Split equally" → Settle | 4 transactions, confetti |
| Voice split | Hold mic → say instruction → release | Transcribed + split generated |
| Conflict | Send "I didn't order the wine" | Conflict card appears |
| No UPI app | Tap Pay with no UPI app | QR code fallback shown |
| Offline | Turn off WiFi → open app | Cached data visible, API error shown |
| 10-person group | Add 10 members, complex split | Solver produces ≤ 9 transactions |

---

## 12. Hackathon Execution Timeline

| Hours | Phase | Deliverable |
|---|---|---|
| Pre-work | Environment | `flutter doctor` all green, both simulators ready |
| 0–1.5 | Scaffold | Project created, GoRouter, Riverpod, 4 tab shells |
| 1.5–4 | Mock screens | All 4 screens functional with Goa Trip seed data |
| 4–10 | Claude API | NL split engine + conflict resolver working end-to-end |
| 10–14 | Camera OCR | Bill snap → Claude vision → parsed card |
| 14–16 | Voice input | Mic button → on-device transcription → split engine |
| 16–18 | Graph solver + UPI | Debt minimised, deep links open UPI apps |
| 18–21 | Trust score | Leaderboard, badges, animated score |
| 21–23 | Polish | Seed data, timer overlays, animations, dark mode |
| 23–24 | Builds | APK sideloaded on Android, iOS on simulator |

---

## 13. Package Dependencies

```yaml
dependencies:
  flutter:
    sdk: flutter
  
  # Navigation
  go_router: ^13.0.0
  
  # State management
  flutter_riverpod: ^2.5.0
  riverpod_annotation: ^2.3.0
  
  # AI + HTTP
  http: ^1.2.0
  flutter_dotenv: ^5.1.0
  
  # Camera
  camera: ^0.10.5
  image: ^4.1.0  # compression before upload
  
  # Voice
  speech_to_text: ^6.6.0
  
  # UPI payments
  url_launcher: ^6.2.0
  
  # Local storage
  shared_preferences: ^2.2.0
  
  # Animations
  lottie: ^3.1.0
  flutter_animate: ^4.5.0
  
  # Notifications
  flutter_local_notifications: ^17.0.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  riverpod_generator: ^2.3.0
  build_runner: ^2.4.0
  flutter_lints: ^3.0.0
```

---

## 14. Known Limitations & Hackathon Scoping

The following are intentional descopes for the 24-hour prototype:

| Feature | Status | Reason |
|---|---|---|
| Real Paytm SDK merchant account | Descoped | Requires KYC + business registration |
| Backend server | Descoped | All state local, no auth needed for demo |
| Multi-trip history | Descoped | Single active trip for demo |
| Real push notifications | Descoped | Local notifications only |
| Contact picker for group members | Descoped | Manual name + VPA entry |
| Receipt splitting across multiple meals | Descoped | Single bill per session |

These are all buildable post-hackathon with the same Flutter codebase — the architecture is designed to support them.

---

## 15. Future Roadmap (Post-Hackathon)

- Paytm merchant SDK integration with proper KYC
- Firebase backend for real-time group sync across devices
- WhatsApp / Telegram bot for group members who don't have the app
- Recurring expense tracking (rent, utilities)
- Multi-currency support for international trips
- Receipt email parsing (forward bill email → auto-split)
- Paytm Postpaid integration for "pay now, split later"

---

*Document prepared for Fin-O-Hack 2026 · Team Lib Gang Lite*
