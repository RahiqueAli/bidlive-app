# BidLive

A real-time auction app built with Flutter and Firebase. Users can browse live auctions, place bids, and see price updates instantly across devices.

## Features

- Live auction listings with real-time bid updates
- Place bids and see the current highest bidder instantly
- Countdown timer for each auction
- User authentication (sign up / log in)
- Create and manage your own auction listings
- Clean, responsive mobile UI

> Edit this list to match exactly what your app does.

## Tech Stack

| Layer | Technology |
|-------|------------|
| Framework | Flutter (Dart) |
| Backend / Database | Firebase (Cloud Firestore) |
| Authentication | Firebase Auth |
| Platforms | Android (iOS / Web optional) |

## Screenshots

| Home | Auction Detail | Place Bid |
|------|----------------|-----------|
| ![Home](screenshots/home.png) | ![Detail](screenshots/detail.png) | ![Bid](screenshots/bid.png) |

> Add your screenshots to a `screenshots/` folder and update the paths.

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
- Android Studio with an emulator, or a physical Android device
- A Firebase project

### Installation

```bash
# 1. Clone the repository
git clone https://github.com/<your-username>/bidlive.git
cd bidlive

# 2. Install dependencies
flutter pub get

# 3. Check your setup
flutter doctor
```

### Firebase Setup

1. Create a project in the [Firebase Console](https://console.firebase.google.com/).
2. Add an Android app with your package name.
3. Download `google-services.json` and place it in `android/app/`.
4. Enable **Authentication** and **Cloud Firestore** in the console.

### Run the App

```bash
flutter run
```

## Project Structure

```
lib/
├── main.dart          # App entry point
├── models/            # Data models (Auction, Bid, User)
├── screens/           # UI screens
├── services/          # Firebase / business logic
└── widgets/           # Reusable UI components
```

> Adjust this to match your actual folder layout.

## Troubleshooting

- **Build fails with import errors:** check that relative import paths in your Dart files match the actual folder structure.
- **Android toolchain issues:** run `flutter doctor -v` and fix anything marked with a red cross (SDK path, licenses via `flutter doctor --android-licenses`).
- **Emulator not detected:** start it from Android Studio's Device Manager, then run `flutter devices`.

## Future Improvements

- Push notifications for outbid alerts
- Payment integration
- Auction categories and search filters

## Author

**Abdur Rahique Ali**
B.Tech CSE, Institute of Engineering and Management, New Town

## License

This project is for educational and portfolio purposes. Add a license (e.g. MIT) if you plan to open-source it.
