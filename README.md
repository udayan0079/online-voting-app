<div align="center">
  <img src="playstore_assets/smartvote_icon_512.png" alt="SmartVote Logo" width="112" height="112" />
  <h1>SmartVote — Real-Time Live Election & Voting Platform</h1>
  <p>
    <strong>Create Company, University CR & Organization Elections • Share 6-Character Election Code • Strict ID Allowlist • Live Sync & Winner Announcement</strong>
  </p>
  <p>
    <a href="https://github.com/udayan0079/online-voting-app/raw/main/apk/SmartVote-v2.0.2.apk">
      <img src="https://img.shields.io/badge/Download_APK-v2.0.2_(55.89_MB)-1E3A8A?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK" />
    </a>
    <a href="playstore_assets/SmartVote-v2.0.2-playstore.aab">
      <img src="https://img.shields.io/badge/Play_Store_Bundle-.aab_build_4-10B981?style=for-the-badge&logo=googleplay&logoColor=white" alt="Play Store Bundle" />
    </a>
    <img src="https://img.shields.io/badge/Flutter-Dart_3-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Firebase-Auth_%26_Firestore-FFCA28?style=for-the-badge&logo=firebase&logoColor=black" alt="Firebase" />
  </p>
</div>

---

## 📱 App Screenshots

| Sign In (Gmail & Google) | Home & Join by Code | Create & Allowlist Voters | Live Voting Sync | Voted Confirmation |
| :---: | :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/01_auth_signin.jpg" alt="Sign In" width="175" /> | <img src="docs/screenshots/02_home_join_by_code.jpg" alt="Home Screen" width="175" /> | <img src="docs/screenshots/03_create_election_allowlist.jpg" alt="Create Election" width="175" /> | <img src="docs/screenshots/04_live_voting_sync.jpg" alt="Live Voting" width="175" /> | <img src="docs/screenshots/05_voted_confirmation.jpg" alt="Voted Status" width="175" /> |

---

## 📥 Download & Release (`v2.0.2`, Build `4`)

* **Android Release APK (Direct Install):** [`Download SmartVote-v2.0.2.apk (55.89 MB)`](https://github.com/udayan0079/online-voting-app/raw/main/apk/SmartVote-v2.0.2.apk)
* **Google Play Console Bundle:** [`SmartVote-v2.0.2-playstore.aab (55.84 MB)`](https://github.com/udayan0079/online-voting-app/raw/main/playstore_assets/SmartVote-v2.0.2-playstore.aab)
* **Package ID:** `com.udayan.smartvote`
* See [`apk/README.md`](apk/README.md) for release notes and install instructions.

---

## 🌟 Core Features

### 1. Gmail Authentication + Employee / Student ID Identity
* Sign in with **Google (`Continue with Main Gmail`)** or **Gmail & Password** via Firebase Authentication.
* During onboarding, users select **Employee ID** or **Student ID** and bind their official ID (`22235103355`, `EMP-101`, etc.) to their verified Gmail profile.

### 2. Instant Election Hosting & 6-Character Election Code
* Any signed-in user can create an election for **Company HR / Team Polls**, **University Class Representative (CR)** elections, **Club / Society Leaders**, or custom polls.
* Publishes an automatically generated unique **6-character Election Code** (e.g., `U7RVJ9`) that participants search directly to join and vote.

### 3. Strictly Allowlisted Voters & Anti-Double-Vote Protection
* Election creators add eligible voters via **Single ID Add** or **Bulk Paste IDs** (stored in normalized uppercase batches) and can manage/update allowed IDs.
* **Outsiders Blocked:** Only accounts matching an authorized Employee/Student ID for that election can cast a ballot.
* **Dual Firestore Transaction Lock:** Atomic `runTransaction` voting enforces both `votes_by_uid` and `votes_by_member` locks so a user can vote **only once per election**.

### 4. Real-Time Live Sync & Automatic Winner Announcement
* Real-time Firestore snapshot streams update total turnout, candidate vote counts, vote percentages, and countdown timers across devices.
* Automatically computes final results, handles ties cleanly, and announces the winner when the scheduled end time expires or when concluded early by the creator.

### 5. SHA-256 Vote Receipts & Tamper-Evident Ledger
* Every cast vote generates a unique **SHA-256 cryptographic receipt** (e.g., `VOTE-...`) and appends a chained block verified inside the **Blockchain Explorer** screen.

### 6. 50-Language Interactive User Guide & AI Assistant
* Built-in **How To Use** guide covering onboarding, allowlist management, and voting across **50 languages**.
* Built-in **Admin AI Assistant** (`AdminAiChatbotScreen`) for real-time troubleshooting and election setup help.

---

## 🛠️ Tech Stack

* **Frontend:** Flutter & Dart (`provider`, `shared_preferences`, `intl`, `image_picker`, `share_plus`)
* **Backend / Cloud:** Firebase Core, Firebase Authentication (`google_sign_in` + Email/Password), Cloud Firestore (`runTransaction` + real-time listeners)
* **Security & Integrity:** SHA-256 cryptographic receipts & hash chaining (`crypto`), normalized Employee/Student ID allowlist gating, release V2 APK & Play Store App Bundle signing

---

## 🏗️ Repository Structure

```text
online-voting-app/
├── apk/
│   ├── SmartVote-v2.0.2.apk            # Signed Android Release APK
│   └── README.md                       # Release notes & direct download links
├── docs/
│   └── screenshots/                    # App walkthrough screenshots
├── playstore_assets/
│   ├── SmartVote-v2.0.2-playstore.aab  # Signed Play Console Android App Bundle
│   └── smartvote_icon_512.png          # 512x512 Play Store app icon
├── ovs/                                # Main Flutter Application (com.udayan.smartvote)
│   ├── lib/
│   │   ├── main.dart
│   │   ├── firebase_options.dart
│   │   ├── core/
│   │   │   ├── constants/              # app_constants.dart, app_theme.dart
│   │   │   ├── services/               # voting_firebase_service.dart, blockchain_service.dart, ai_bot_service.dart, ai_trained_knowledge_engine.dart
│   │   │   └── storage/                # storage_service.dart
│   │   ├── data/                       # how_to_use_data.dart (50-language guide)
│   │   ├── models/                     # user_model.dart, election_model.dart, candidate_model.dart, allowed_voter_model.dart, blockchain_model.dart, ai_message_model.dart
│   │   ├── providers/                  # auth_provider.dart, election_provider.dart, voting_provider.dart
│   │   ├── screens/
│   │   │   ├── splash_screen.dart
│   │   │   ├── auth/                   # auth_screen.dart, complete_profile_screen.dart
│   │   │   ├── home/                   # main_home_screen.dart
│   │   │   ├── election/               # create_election_screen.dart, election_detail_screen.dart, allowed_voters_screen.dart
│   │   │   ├── blockchain/             # blockchain_explorer_screen.dart
│   │   │   ├── help/                   # how_to_use_screen.dart
│   │   │   └── admin/                  # admin_ai_chatbot_screen.dart
│   │   └── widgets/                    # candidate_tile.dart, countdown_timer_widget.dart, custom_button.dart, custom_text_field.dart, empty_state.dart, status_badge.dart
│   └── test/widget_test.dart           # Unit & widget tests (Blockchain, Election parsing, AuthScreen)
├── backend/                            # Legacy Node.js / Express / MongoDB prototype (v1)
├── firebase.json
└── firestore.rules
```

---

## 🚀 Running Locally

```bash
cd ovs
flutter pub get

# Run automated unit & widget tests
flutter test

# Run on Chrome (Web)
flutter run -d chrome

# Or run on a connected Android device / emulator
flutter run
```

*(Ensure **Google** and **Email/Password** sign-in methods are enabled in your Firebase project Authentication settings.)*
