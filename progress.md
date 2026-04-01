# SplitSense — Implementation Progress

**Hackathon:** Fin-O-Hack 2026 · Assets DTU × Paytm  
**Team:** Lib Gang Lite — Sakshi Shahani, Soumya Gupta  
**Track:** AI for Paytm Users

---

## Phase 0 — Scaffold (Hours 0–1.5)

- [ ] **Task 1** — `flutter create` project skeleton in `/resume-projects/splitsense/`
- [ ] **Task 2** — Write `pubspec.yaml` with all TRD-specified dependencies
- [ ] **Task 3** — Create full directory tree (`lib/core`, `lib/models`, `lib/services`, `lib/providers`, `lib/screens/*`, `assets/lottie`, `test/`)
- [ ] **Task 4** — `lib/main.dart` — app entry point with `flutter_dotenv` init + `ProviderScope`
- [ ] **Task 5** — `lib/app.dart` — GoRouter 4-tab shell (Snap / Chat / Settle / Trust), Material 3 theme
- [ ] **Task 6** — `lib/core/constants.dart` — API key loader, UPI schemes, app-wide constants
- [ ] **Task 7** — `lib/core/theme.dart` — Material 3 color scheme (dark + light)
- [ ] **Task 8** — `lib/core/extensions.dart` — Dart utility extensions (currency format, etc.)
- [ ] **Task 9** — `.env` template + `.gitignore` entry for `.env`

---

## Phase 1 — Mock Screens + Seed Data (Hours 1.5–4)

- [ ] **Task 10** — `lib/models/bill_item.dart` — BillItem data class
- [ ] **Task 11** — `lib/models/split_entry.dart` — SplitEntry data class
- [ ] **Task 12** — `lib/models/group.dart` — Group + ChatMessage data classes
- [ ] **Task 13** — `lib/models/transaction.dart` — Transaction data class (graph solver output)
- [ ] **Task 14** — `lib/models/trust_score.dart` — TrustScore, Badge, ScoreEvent data classes
- [ ] **Task 15** — `lib/core/seed_data.dart` — Goa Trip seed data (hardcoded bill, members, splits)
- [ ] **Task 16** — Snap screen shell — static bill preview from seed data
- [ ] **Task 17** — Chat screen shell — static message list from seed data
- [ ] **Task 18** — Settle screen shell — static transaction list from seed data
- [ ] **Task 19** — Trust screen shell — static leaderboard from seed data

---

## Phase 2 — Claude API + NL Split Engine (Hours 4–10)

- [ ] **Task 20** — `lib/services/claude_service.dart` — base `callClaude()` with retry + exponential backoff
- [ ] **Task 21** — `lib/providers/split_provider.dart` — `AsyncNotifierProvider` managing bill + split state
- [ ] **Task 22** — NL split Claude prompt wired into chat screen — parses instruction → per-person amounts
- [ ] **Task 23** — Amounts validation: sum must equal bill total; retry once with stricter prompt on bad JSON

---

## Phase 3 — Camera OCR (Hours 10–14)

- [ ] **Task 24** — `lib/screens/snap/scan_overlay.dart` — Lottie scan animation overlay widget
- [ ] **Task 25** — `lib/screens/snap/snap_screen.dart` — full-screen camera preview, capture button
- [ ] **Task 26** — Image compress (max 1MB, JPEG 85) → base64 encode
- [ ] **Task 27** — Claude vision OCR call → parse JSON bill → handle nulls, validate fields
- [ ] **Task 28** — `lib/screens/snap/bill_preview_card.dart` — dismissible editable line-item tiles, "Split this" CTA

---

## Phase 4 — Voice Input (Hours 14–16)

- [ ] **Task 29** — Mic button in chat input bar (`speech_to_text` package)
- [ ] **Task 30** — Hold-to-record interaction, live transcription display while recording
- [ ] **Task 31** — Auto-submit after 1.5s of silence; release-to-transcribe fallback

---

## Phase 5 — Graph Solver + UPI Settlement (Hours 16–18)

- [ ] **Task 32** — `lib/services/graph_solver.dart` — greedy min-cash-flow algorithm (pure Dart)
- [ ] **Task 33** — `test/graph_solver_test.dart` — unit tests: 2 people, 5 people, 10 people, already balanced, single payer
- [ ] **Task 34** — `lib/services/upi_service.dart` — UPI deep-link builder (`upi://pay?...`)
- [ ] **Task 35** — `lib/screens/settle/transaction_tile.dart` — avatar → amount → avatar + Pay button
- [ ] **Task 36** — `lib/screens/settle/settle_screen.dart` — transaction list, progress bar, confetti on full settlement
- [ ] **Task 37** — `lib/screens/settle/settlement_summary.dart` — "X of N settled" summary widget
- [ ] **Task 38** — iOS `Info.plist` — add `LSApplicationQueriesSchemes: [upi]`
- [ ] **Task 39** — "Mark as paid?" confirmation sheet after returning from UPI app; persist status

---

## Phase 6 — Group Chat + Conflict Resolution (Hours 10–14, parallel)

- [ ] **Task 40** — `lib/providers/group_provider.dart` — chat message state, group CRUD, running balance computation
- [ ] **Task 41** — `lib/screens/chat/message_bubble.dart` — styled bubbles per message type
- [ ] **Task 42** — `lib/screens/chat/conflict_card.dart` — yellow warning card with 3 resolution option buttons
- [ ] **Task 43** — `lib/screens/chat/chat_screen.dart` — full message list, input bar, split announcement card, running balance chip
- [ ] **Task 44** — Conflict detection Claude prompt wired — detects dispute, returns 3 resolution options, rebuilds split on tap

---

## Phase 7 — Trust Score + Gamification (Hours 18–21)

- [ ] **Task 45** — `lib/providers/trust_provider.dart` — score computation (settlement timing rules), badge unlock logic
- [ ] **Task 46** — `lib/screens/trust/leaderboard_tile.dart` — rank, name, score, top badge row
- [ ] **Task 47** — `lib/screens/trust/badge_chip.dart` — earned (solid) vs unearned (greyed) badge chip
- [ ] **Task 48** — `lib/screens/trust/trust_screen.dart` — leaderboard list, badge grid, animated score counter
- [ ] **Task 49** — `lib/services/notification_service.dart` — tone-aware nudge notifications (0–6h none, 6–24h friendly, etc.)
- [ ] **Task 50** — Lottie confetti animation on badge unlock

---

## Phase 8 — Polish + Demo Setup (Hours 21–24)

- [ ] **Task 51** — `lib/services/storage_service.dart` — SharedPreferences wrapper (persist groups, messages, trust scores)
- [ ] **Task 52** — Wire storage into all providers (survive app restart)
- [ ] **Task 53** — Dark mode verified across all 4 screens
- [ ] **Task 54** — Staggered animation on transaction list (flutter_animate)
- [ ] **Task 55** — Demo seed data pre-loaded on first launch (Goa Trip, Thalassa restaurant)
- [ ] **Task 56** — `flutter analyze` — zero errors/warnings
- [ ] **Task 57** — `flutter test` — all unit tests pass
- [ ] **Task 58** — Android APK build (`flutter build apk --release --split-per-abi`)
- [ ] **Task 59** — iOS archive build (`flutter build ios --release`)

---

## Summary

| Phase | Tasks | Status |
|---|---|---|
| 0 — Scaffold | 1–9 | ⬜ Not started |
| 1 — Mock Screens + Seed Data | 10–19 | ⬜ Not started |
| 2 — Claude API / NL Split | 20–23 | ⬜ Not started |
| 3 — Camera OCR | 24–28 | ⬜ Not started |
| 4 — Voice Input | 29–31 | ⬜ Not started |
| 5 — Graph Solver + UPI | 32–39 | ⬜ Not started |
| 6 — Chat + Conflicts | 40–44 | ⬜ Not started |
| 7 — Trust + Gamification | 45–50 | ⬜ Not started |
| 8 — Polish + Builds | 51–59 | ⬜ Not started |

**Total: 59 tasks**
