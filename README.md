<div align="center">

# 🔨 BidLive

### Real-time auctions, in your pocket.

A cross-platform live auction platform built with **Flutter** and **Firebase** — bid, watch prices move instantly, and manage listings from a dedicated admin app.

<br />

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)
![TypeScript](https://img.shields.io/badge/API-TypeScript-3178C6?style=for-the-badge&logo=typescript&logoColor=white)

[Features](#-features) • [Architecture](#-architecture) • [Getting Started](#-getting-started) • [Project Structure](#-project-structure) • [Roadmap](#-roadmap)

</div>

---

## 📖 Overview

**BidLive** lets users take part in live auctions with instant bid updates across every connected device. No refreshing, no stale prices — when someone outbids you, you see it immediately.

The project is split into three Flutter apps plus a separate backend:

| Component | Purpose |
|-----------|---------|
| 📱 **`bidlive`** | The bidder app: browse auctions, place bids, track items |
| 🛠️ **`bidlive_admin`** | The admin app: create and manage auction listings |
| 🧱 **`bidlive_scaffold`** | Base project / shared scaffold |
| ⚙️ **[`bidlive-api`](https://github.com/RahiqueAli/bidlive-api)** | TypeScript backend service (separate repository) |

---

## ✨ Features

- ⚡ **Live bidding:** bid updates appear in real time for all users
- ⏱️ **Countdown timers:** every auction shows its remaining time
- 🏆 **Highest bidder tracking:** always see who is currently leading
- 🔐 **Authentication:** secure sign up and login with Firebase Auth
- 📦 **Listing management:** create and manage your own auctions
- 🧑‍💼 **Admin dashboard:** a dedicated app for moderating auctions
- 📱 **Responsive UI:** clean interface built for mobile

---

## 🏗️ Architecture

```mermaid
flowchart LR
    A[📱 Bidder App<br/>bidlive] --> F[(🔥 Firebase<br/>Auth + Firestore)]
    B[🛠️ Admin App<br/>bidlive_admin] --> F
    A --> API[⚙️ bidlive-api<br/>TypeScript]
    B --> API
    API --> F
```

---

## 🧰 Tech Stack

| Layer | Technology |
|-------|------------|
| **Framework** | Flutter (Dart) |
| **Database** | Cloud Firestore |
| **Authentication** | Firebase Auth |
| **Backend** | TypeScript (see `bidlive-api`) |
| **Platforms** | Android (iOS and Web optional) |

---

## 🚀 Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
- Android Studio with an emulator, or a physical Android device
- A [Firebase](https://console.firebase.google.com/) project

### 1. Clone the repository

```bash
git clone https://github.com/RahiqueAli/bidlive-app.git
cd bidlive-app
```

### 2. Install dependencies

```bash
cd bidlive
flutter pub get
```

### 3. Configure Firebase

1. Create a project in the [Firebase Console](https://console.firebase.google.com/).
2. Add an Android app with your package name.
3. Download `google-services.json` and place it in `bidlive/android/app/`.
4. Enable **Authentication** and **Cloud Firestore** in the console.

### 4. Run the app

```bash
flutter run
```

> 💡 To run the admin app, repeat steps 2 to 4 inside the `bidlive_admin` folder.

---

## 📂 Project Structure

```
bidlive-app/
├── bidlive/            # 📱 Bidder app
├── bidlive_admin/      # 🛠️ Admin app
├── bidlive_scaffold/   # 🧱 Base project / shared scaffold
└── .gitignore
```

---

<!--
## 📸 Screenshots

Add images to a screenshots/ folder, then uncomment this section.

| Home | Auction Detail | Place Bid |
|------|----------------|-----------|
| ![Home](screenshots/home.png) | ![Detail](screenshots/detail.png) | ![Bid](screenshots/bid.png) |
-->

## 🛠️ Troubleshooting

<details>
<summary><b>Build fails with import errors</b></summary>

Check that the relative import paths in your Dart files match the actual folder structure, then run `flutter clean && flutter pub get`.

</details>

<details>
<summary><b>Android toolchain problems</b></summary>

Run `flutter doctor -v` and fix anything marked with a red cross. For licence issues:

```bash
flutter doctor --android-licenses
```

</details>

<details>
<summary><b>Emulator not detected</b></summary>

Start it from Android Studio's Device Manager, then confirm it appears with `flutter devices`.

</details>

---

## 🗺️ Roadmap

- [x] Real-time bidding
- [x] User authentication
- [x] Admin app for listings
- [ ] Push notifications for outbid alerts
- [ ] Payment integration
- [ ] Auction categories and search filters
- [ ] iOS and Web release

---

## 👨‍💻 Author

**Abdur Rahique Ali**
B.Tech CSE, Institute of Engineering and Management, New Town

[![GitHub](https://img.shields.io/badge/GitHub-RahiqueAli-181717?style=flat&logo=github)](https://github.com/RahiqueAli)

---

<div align="center">

⭐ If you found this project useful, consider giving it a star!

</div>
