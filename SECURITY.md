# Security & Privacy Policy

**Project:** কথা (Kotha) — Bangla Smart Voice Task & Rain Tracker (`com.krittika.kotha`)

## 1. Local-First Storage & Honest Outbound Data Disclosure
- **No External User Database:** Tasks, weather history, and event logs are stored exclusively on-device in SQLite (`WAL` mode). There are no user accounts, analytics SDKs, or backend proxy servers.
- **Outbound Network Flows (Disclosed on First Launch & in Settings):**
  1. **Weather (Open-Meteo, HTTPS):** Device latitude and longitude are **rounded to `0.1°`** (~11 km grid) before being sent to `https://api.open-meteo.com` and before persisting in `weather_checks`. Raw precise coordinates are not stored.
  2. **Cloud TTS (ElevenLabs HTTPS / Edge TTS WSS):** When the user accepts the first-launch privacy disclosure **and** `Offline-Only Voice` is **OFF**, spoken Bengali task titles and weather alert text are transmitted over TLS to the active cloud TTS tier for synthesis.
  3. **Strict Local Mode:** Enabling **`Offline-Only Voice`** in Settings routes **all** speech (tasks and weather) strictly to on-device `flutter_tts` (`bn-IN`) and bypasses cloud MP3 cache hits so no task text leaves the device. Cloud TTS stays disabled until the user explicitly accepts the first-launch privacy notice.

## 2. API Key & Backup Protection
- **No Hardcoded Secrets:** ElevenLabs API keys, Voice IDs, and Model IDs are never hardcoded in source code or committed to Git. `.gitignore` blocks `.env*`, `*.jks`, `*.keystore`, and `key.properties`.
- **Android Keystore Storage:** Credentials are stored via `flutter_secure_storage` v9 (`encryptedSharedPreferences: true`, `resetOnError: false`). On Keystore decryption errors (`AEADBadTagException` / `PlatformException`), the app clears unreadable keys safely without crashing and displays a recovery banner in Settings prompting re-entry.
- **Backups Disabled:** `android:allowBackup="false"`, `backup_rules.xml`, and `dataExtractionRules.xml` exclude encrypted preferences, Keystore data, and local databases from cloud backups and device transfers.

## 3. Transport & Payload Safety
- **TLS Only:** `android:usesCleartextTraffic="false"` enforces HTTPS/WSS-only connections across the app.
- **Bounded Downloads & Cache:** MP3 downloads (ElevenLabs) and WebSocket audio streams (Edge TTS) enforce a strict `2 MB` size cap. Synthesized cache files live exclusively in app-private cache storage with a `25 MB` LRU cap and a manual `Clear Voice Cache` button in Settings.
- **Sanitized Logging:** `event_log` never stores API keys or full task text.

## 4. Failure & Quota Safety
- Any ElevenLabs (`400`, `401`, `404`, `422`, `429`, `5xx`, timeout, offline) or Edge TTS (`403`, handshake, empty audio) failure switches cleanly to the next tier without crashing.
- Subscription quota checks (`GET /v1/user/subscription`) failing with `401`/`403` (missing `user_read` scope) silently fall back to the local ledger and never disable TTS playback.
