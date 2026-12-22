# Product Requirements Document (PRD)

**Project Name:** কথা (Kotha) — Bangla Smart Voice Task & Rain Tracker
**Version:** 2.0 (Phase 2: Production Native Android APK in Flutter)
**Package ID:** `com.krittika.kotha`

## 1. Objective (মূল উদ্দেশ্য)
একটি সহজ, প্রাইভেট এবং বাংলা ভয়েস-নির্ভর টাস্ক ম্যানেজার ও আবহাওয়া ট্র্যাকার তৈরি করা, যা কোনো বিরক্তিকর অ্যালার্ম ছাড়াই মানুষের মতো স্বাভাবিক বাংলা কণ্ঠে কাজের কথা মনে করিয়ে দেবে এবং আগামী ৭ দিনের বৃষ্টির সম্ভাবনা প্রতিদিন ঠিক ৩ বার ট্র্যাক করে আপডেট দেবে।

## 2. Core Features

### A. Voice-Only Task Manager
- Full local CRUD (`sqflite`, WAL mode): add, edit, enable/disable, mark done, delete tasks.
- No alarm ringtone (`playSound: false` channels, `USAGE_ALARM` audio stream).
- Optional `2× Repeat` (2-second pause, replays local cached audio without double-billing ElevenLabs).
- Pending & Completed separation; repeating tasks (`daily`, `weekdays`, `weekends`) acknowledge today's date (`last_completed_local_date`) and schedule the next occurrence.
- Persistent notification with `Replay`, `Mark Done`, and `Dismiss` actions.

### B. Exact 3× Daily Smart Rain Tracker
- Data Source: Open-Meteo `models=ecmwf_ifs025` (verified live; falls back to `best_match` on non-200 or `null`).
- Rounded `0.1°` GPS coordinates sent & stored; cached fallback when indoors.
- Exact local schedule: **6:00 AM**, **2:00 PM**, **10:00 PM** via `AlarmManager.setAlarmClock` chaining (`WorkManager` fallback only if exact alarms unavailable on API 31–32 / OEM revocation).
- Recovery on `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `android.intent.action.TIME_SET`, and `TIMEZONE_CHANGED`.
- Watchlist (`≥ 30%`) + Hysteresis:
  - `new`: `>= 30%` with no prior alerted value → alert
  - `increased` / `decreased`: `|new - last_alerted| >= 10%` while `>= 30%` → alert
  - `cleared`: `<= 20%` after prior alert → alert and reset `last_alerted_prob = NULL`
  - `21..29%` deadband or `< 10%` delta → silent
- Single consolidated Bengali alert (capped to top 3 changed days + remainder count).
- `10:00 PM` voice alerts default ON with optional opt-out toggle (updates DB silently without advancing `last_alerted_prob`).

### C. 3-Tier Auto-Fallback Bangla Voice Engine
1. **Primary:** ElevenLabs API (`mp3_44100_64`, default `eleven_flash_v2_5`, selectable `eleven_multilingual_v2`), SHA-256 local MP3 cache (25 MB LRU cap), live quota sync `/v1/user/subscription` + local billing ledger.
2. **Auto-Fallback:** Microsoft Edge TTS (`bn-IN-TanishaaNeural` / `bn-IN-BashkarNeural`) WebSocket adapter with `Sec-MS-GEC`, `4s` cap, 3-strike `6h` circuit breaker, and user kill-switch toggle.
3. **Offline Fallback:** On-device `flutter_tts` (`bn-IN`), `isLanguageAvailable` check, deep link to Android TTS settings if missing.
- Cumulative cloud latency budget `≤ 10s` (`6s` Tier 1 + remaining `≤ 4s` Tier 2) before forcing Tier 3.
- Persistent `event_log` records underlying tier, cache hit/miss, latency, weighted chars, and sanitized error messages.

### D. Zero Demo Screens — Real Diagnostics & Live Test
- Bottom navigation tabs: **Home**, **Watchlist**, **Settings**.
- No fake/simulation screens or hardcoded sample data.
- `Settings → Diagnostics & Live Test` executes real live GPS + Open-Meteo fetch and real Auto / Tier 1 / Tier 2 / Tier 3 voice tests.
