# 📱 SmartVote Mobile App Release (v2.0.1 - Play Store Edition, build 3)

Unified Live Voting App for Company Elections, University Class Representative (CR) Elections, Club Polls, and Campus Voting (`com.udayan.smartvote`, `versionCode: 3`).

### ✨ What's New in v2.0.1
- **Anti-Flicker Live Streams:** Cached Firestore streams and gapless asset rendering eliminate subtle screen auto-refresh flicker during live voting and countdowns.
- **Web Google Sign-In Support:** Seamless `signInWithPopup` flow when running in Chrome (`flutter run -d chrome`).
- **Fresh Release Artifact & Version Bump:** Bumped to `2.0.1+3` (`SmartVote-v2.0.1.apk`) so Android upgrades cleanly and GitHub serves the latest APK without CDN collisions.

---

### 📥 Direct Download Links
- 👉 **[Download SmartVote-v2.0.1.apk (Android Release APK, 55.89 MB)](https://github.com/udayan0079/online-voting-app/raw/main/apk/SmartVote-v2.0.1.apk)**
- 👉 **[Download SmartVote-v2.0.1-playstore.aab (Google Play Console Bundle, 55.85 MB)](https://github.com/udayan0079/online-voting-app/raw/main/playstore_assets/SmartVote-v2.0.1-playstore.aab)**

---

### 🚀 What's New in v2.0.0:
1. **📧 Main Gmail Sign-In & Employee/Student ID Profile:**
   - Sign in with Google (`Continue with Main Gmail`) or Gmail & Password.
   - Select **Employee ID** or **Student ID** during setup so election hosts can authorize you to vote.
2. **🗳️ Create Any Election & Auto-Generated Election Code:**
   - Host Company HR/Team polls or University CR elections and receive a unique 6-character **Election Code**.
   - Share your code directly with participants via Copy or Share Sheet.
3. **🔒 Allowed Voter IDs Only (Anti-Outsider Gate):**
   - Only Employee/Student IDs added by the election creator (Single Add or Bulk Paste) can cast ballots.
   - Dual anti-double-vote protection locks both Gmail UID and Employee/Student ID.
4. **📊 Real-Time Live Counts & Winner Announcement:**
   - Live vote tally progress bars and countdown timers update instantaneously across devices.
   - Automatic Winner / Tie announcement when the timer expires or when concluded early by the creator.
5. **🔗 Cryptographic Receipts & Blockchain Audit Explorer:**
   - Instant `VOTE-XXXXXXXX` verification receipt and SHA-256 tamper-evident blockchain ledger.
