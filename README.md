# কথা (Kotha) — Bangla Smart Voice Task & Rain Tracker

Local-first native Android Flutter app (`com.krittika.kotha`) delivering **voice-only Bengali task reminders** and **exact 3× daily rain tracking** (6:00 AM, 2:00 PM, 10:00 PM) with a 3-tier automatic Bengali TTS fallback chain (**ElevenLabs → Microsoft Edge TTS → Offline `flutter_tts` `bn-IN`**).

## Download APK from GitHub Actions
1. Open the **Actions** tab of this repository.
2. Select the latest green **Build Android APK** workflow run.
3. Download **`kotha-arm64-v8a-release-apk`** (recommended for modern Android phones) or **`kotha-universal-release-apk`**.
4. Install on your Android phone (sideload).

## First-Launch Setup & Permissions Checklist
Open **Settings → Permission & Battery Health** after installing:
- **Notifications** (`POST_NOTIFICATIONS`) — for persistent reminders (`Replay`, `Mark Done`, `Dismiss`).
- **Location (2-step on Android 11+):** grant *While using the app*, then jump to App Settings → *Allow all the time* for background weather checks.
- **Exact Alarms:** auto-granted via `USE_EXACT_ALARM` on Android 13–14+ (sideload); on Android 12/12L grant *Alarms & reminders*.
- **Battery Optimization (CRITICAL on Xiaomi / Realme / Vivo / Oppo / Samsung):** disable battery optimization and enable Auto-Start so background voice alarms are not killed.
- **Alarm Volume & DND:** reminders play on `USAGE_ALARM` (so muted media volume does not silence them); ensure Alarm volume is > 0.
- **Offline `bn-IN` Voice Pack:** if diagnostics reports Bengali offline voice missing, tap **Open TTS Settings** → Google Speech Services → download **Bengali (India)**.

## ElevenLabs Setup (Optional Primary Voice)
1. Sign up/log in at [elevenlabs.io](https://elevenlabs.io/app/settings/api-keys).
2. Create an API key (enable `text_to_speech`; optionally `user_read` for live quota sync).
3. Copy a multilingual-compatible Voice ID from your Voice Library.
4. Paste both into **Settings → ElevenLabs AI Voice**, select model (`eleven_flash_v2_5` uses half the credits per character), and tap **Save & Validate**.
*(Last verified: 2026-12-22.)*

## Persistent Release Signing (GitHub Secrets)
Without a persistent keystore, each CI runner uses an ephemeral debug key and future APKs cannot install in-place over prior builds. To keep upgrades seamless without losing local tasks:
1. Generate a keystore locally once: `keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. Add these GitHub Repository Secrets:
   - `ANDROID_KEYSTORE_BASE64`: `base64 -w 0 upload-keystore.jks`
   - `KEYSTORE_PASSWORD`
   - `KEY_ALIAS` (`upload`)
   - `KEY_PASSWORD`

## On-Device Smoke Verification Checklist
- [ ] Cold launch shows empty states (no fake tasks or weather) and privacy consent modal.
- [ ] Complete Permission & Battery Health checklist (verify `USAGE_ALARM` volume > 0 and `bn-IN` pack).
- [ ] Run **Settings → Diagnostics & Live Test → Fetch Live Weather** (verify HTTP 200 & 7-day forecast).
- [ ] Run **Test Voice Engine** for `Auto`, `Tier 1`, `Tier 2` (confirm live Edge TTS handshake or clean `403` → Tier 3 fallback), and `Tier 3`.
- [ ] Schedule a task `+2 minutes` ahead, mute media volume, lock screen, confirm voice-only reminder + `2× Repeat` + `Replay`/`Mark Done`/`Dismiss` notification actions.
- [ ] Pull-to-refresh **Watchlist** tab and inspect `event_log` in Settings.
