# SplitSense — Implementation Progress

**Hackathon:** Fin-O-Hack 2026 · Assets DTU × Paytm  
**Team:** Lib Gang Lite — Sakshi Shahani, Soumya Gupta  
**Track:** AI for Paytm Users

---

## Phase 0 — Scaffold (Hours 0–1.5)

- [x] **Task 1** — `flutter create` project skeleton in `/resume-projects/splitsense/`
- [x] **Task 2** — Write `pubspec.yaml` with all TRD-specified dependencies
- [x] **Task 3** — Create full directory tree (`lib/core`, `lib/models`, `lib/services`, `lib/providers`, `lib/screens/*`, `assets/lottie`, `test/`)
- [x] **Task 4** — `lib/main.dart` — app entry point with `flutter_dotenv` init + `ProviderScope`
- [x] **Task 5** — `lib/app.dart` — GoRouter 4-tab shell (Snap / Chat / Settle / Trust), Material 3 theme
- [x] **Task 6** — `lib/core/constants.dart` — API key loader, UPI schemes, app-wide constants
- [x] **Task 7** — `lib/core/theme.dart` — Material 3 color scheme (dark + light)
- [x] **Task 8** — `lib/core/extensions.dart` — Dart utility extensions (currency format, etc.)
- [x] **Task 9** — `.env` template + `.gitignore` entry for `.env`

---

## Phase 1 — Mock Screens + Seed Data (Hours 1.5–4)

- [x] **Task 10** — `lib/models/bill_item.dart` — BillItem data class
- [x] **Task 11** — `lib/models/split_entry.dart` — SplitEntry data class
- [x] **Task 12** — `lib/models/group.dart` — Group + ChatMessage data classes
- [x] **Task 13** — `lib/models/transaction.dart` — Transaction data class (graph solver output)
- [x] **Task 14** — `lib/models/trust_score.dart` — TrustScore, Badge, ScoreEvent data classes
- [x] **Task 15** — `lib/core/seed_data.dart` — Goa Trip seed data (hardcoded bill, members, splits)
- [x] **Task 16** — Snap screen shell — static bill preview from seed data
- [x] **Task 17** — Chat screen shell — static message list from seed data
- [x] **Task 18** — Settle screen shell — static transaction list from seed data
- [x] **Task 19** — Trust screen shell — static leaderboard from seed data

---

## Phase 2 — Claude API + NL Split Engine (Hours 4–10)

- [x] **Task 20** — `lib/services/claude_service.dart` — base `callClaude()` with retry + exponential backoff
- [x] **Task 21** — `lib/providers/split_provider.dart` — `AsyncNotifierProvider` managing bill + split state
- [x] **Task 22** — NL split Claude prompt wired into chat screen — parses instruction → per-person amounts
- [x] **Task 23** — Amounts validation: sum must equal bill total; retry once with stricter prompt on bad JSON

---

## Phase 3 — Camera OCR (Hours 10–14)

- [x] **Task 24** — `lib/screens/snap/scan_overlay.dart` — animated scan line overlay (custom painter)
- [x] **Task 25** — `lib/screens/snap/snap_screen.dart` — full-screen camera preview, capture button
- [x] **Task 26** — Image compress (max 1MB, JPEG 85) → base64 encode
- [x] **Task 27** — Claude vision OCR call → parse JSON bill → handle nulls, validate fields
- [x] **Task 28** — `lib/screens/snap/bill_preview_card.dart` — dismissible editable line-item tiles, "Split this" CTA

---

## Phase 4 — Voice Input (Hours 14–16)

- [x] **Task 29** — Mic button in chat input bar (`speech_to_text` package)
- [x] **Task 30** — Tap/hold-to-record, live transcription populates text field
- [x] **Task 31** — Auto-submit after 1.5s of silence; `finalResult` triggers stop + send

---

## Phase 5 — Graph Solver + UPI Settlement (Hours 16–18)

- [x] **Task 32** — `lib/services/graph_solver.dart` — greedy min-cash-flow algorithm (pure Dart)
- [x] **Task 33** — `test/graph_solver_test.dart` — 8 unit tests: 2–10 people, balanced, single payer, edge cases — all pass
- [x] **Task 34** — `lib/services/upi_service.dart` — UPI deep-link builder (`upi://pay?...`)
- [x] **Task 35** — Transaction tiles in settle screen — avatar → amount → avatar + Pay button
- [x] **Task 36** — `lib/screens/settle/settle_screen.dart` — transaction list, progress bar, confetti icon on full settlement
- [x] **Task 37** — Settlement summary widget (progress header with count + remaining amount)
- [x] **Task 38** — iOS `Info.plist` — `LSApplicationQueriesSchemes: [upi]` + camera/mic/speech permissions
- [x] **Task 39** — "Mark as paid?" bottom sheet after returning from UPI app; persist status in state

---

## Phase 6 — Group Chat + Conflict Resolution (Hours 10–14, parallel)

- [x] **Task 40** — `lib/providers/group_provider.dart` — chat message state, group CRUD, balance computation, SharedPreferences persistence
- [x] **Task 41** — Message bubble widget (inline in chat screen) — styled per message type
- [x] **Task 42** — Conflict card (inline) — yellow warning card with 3 resolution option buttons
- [x] **Task 43** — `lib/screens/chat/chat_screen.dart` — full message list, input bar, split announcement card, running balance chip
- [x] **Task 44** — Conflict detection Claude prompt wired — detects dispute, returns 3 options, rebuilds split on tap

---

## Phase 7 — Trust Score + Gamification (Hours 18–21)

- [x] **Task 45** — `lib/providers/trust_provider.dart` — score computation (settlement timing rules), badge unlock logic
- [x] **Task 46** — Leaderboard tiles (inline in trust screen) — rank, name, score, top badge row
- [x] **Task 47** — Badge chips (inline in trust screen) — earned (solid) vs unearned (greyed)
- [x] **Task 48** — `lib/screens/trust/trust_screen.dart` — leaderboard list, badge grid, group cashback card
- [x] **Task 49** — `lib/services/notification_service.dart` — tone-aware nudge notifications (0–6h none, 6–24h friendly, 1–3d direct, 3–7d firm)
- [ ] **Task 50** — Lottie confetti animation on badge unlock *(placeholder icon used; swap in real .json asset)*

---

## Phase 8 — Polish + Demo Setup (Hours 21–24)

- [x] **Task 51** — `lib/services/storage_service.dart` — SharedPreferences wrapper (groups, transactions, trust scores)
- [x] **Task 52** — Storage wired into `group_provider` + `trust_provider` (survives app restart)
- [ ] **Task 53** — Dark mode verified across all 4 screens *(needs device/simulator run)*
- [x] **Task 54** — Staggered animation on transaction list (`flutter_animate` fadeIn + slideY per item)
- [x] **Task 55** — Demo seed data pre-loaded on first launch (Goa Trip — Thalassa, Goa)
- [x] **Task 56** — `flutter analyze` — zero errors (2 `info` hints only)
- [x] **Task 57** — `flutter test` — 8/8 unit tests pass
- [ ] **Task 58** — Android APK build (`flutter build apk --release --split-per-abi`)
- [ ] **Task 59** — iOS archive build (`flutter build ios --release`)

---

## Summary

| Phase | Tasks | Status |
|---|---|---|
| 0 — Scaffold | 1–9 | ✅ Done |
| 1 — Mock Screens + Seed Data | 10–19 | ✅ Done |
| 2 — Claude API / NL Split | 20–23 | ✅ Done |
| 3 — Camera OCR | 24–28 | ✅ Done |
| 4 — Voice Input | 29–31 | ✅ Done |
| 5 — Graph Solver + UPI | 32–39 | ✅ Done |
| 6 — Chat + Conflicts | 40–44 | ✅ Done |
| 7 — Trust + Gamification | 45–50 | 🔶 5/6 done |
| 8 — Polish + Builds | 51–59 | 🔶 6/9 done |

**56 / 59 tasks complete**

### Remaining
- **Task 50** — Replace confetti icon placeholder with real Lottie animation
- **Task 53** — Dark mode visual check on device/simulator
- **Task 58** — `flutter build apk --release --split-per-abi`
- **Task 59** — `flutter build ios --release`
