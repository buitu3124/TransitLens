# taiwan_bus_tracker_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## API keys (not in git)

Keys are kept out of the repository. After cloning:

1. Copy `sign_ai.local.example.json` to `sign_ai.local.json` and fill in
   `GOOGLE_MAPS_API_KEY` (Maps + Directions) and, for the AI chat / AI sign
   translation, `OPENAI_API_KEY` (or `ANTHROPIC_API_KEY`).
2. Add the Maps key for the Android map to `android/local.properties`:
   `GOOGLE_MAPS_API_KEY=AIza...`
3. Run with the keys:
   `flutter run --dart-define-from-file=sign_ai.local.json`
   (in VS Code, use the "Taiwan Bus Tracker (sign AI)" launch configuration).

Both files are git-ignored. Restrict the Maps key to this app in Google Cloud Console.
