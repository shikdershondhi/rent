# Repository Guidelines

## Project Structure & Module Organization

This is a Flutter app for rent and bill calculation. Application code lives in `lib/`: `main.dart` starts the app, `app.dart` wires app-level setup, `core/` contains shared theme logic, and `features/` groups UI, controllers, and widgets by area. Current feature folders include `home/`, `coaching/`, and `dashboard/`. Tests live in `test/`, with widget tests such as `test/widget_test.dart`. Image assets live in `assets/` and are declared in `pubspec.yaml`. Platform-specific code and build configuration are under `android/` and `ios/`.

## Build, Test, and Development Commands

- `flutter pub get` installs Dart and Flutter dependencies from `pubspec.yaml`.
- `flutter run` launches the app on the selected simulator, emulator, or device.
- `flutter test` runs the Flutter test suite in `test/`.
- `flutter analyze` checks Dart code for analyzer issues.
- `dart format lib test` formats application and test code.
- `flutter build apk --release` creates a release Android APK.

## Coding Style & Naming Conventions

Use standard Dart formatting with 2-space indentation and trailing commas where they improve Flutter widget readability. Keep filenames in `snake_case.dart`, classes and widgets in `PascalCase`, and variables, methods, and controllers in `lowerCamelCase`. Keep feature code inside the matching `lib/features/<feature>/` folder, placing reusable feature widgets under `widgets/`. Prefer small widgets and controllers over large screen files when behavior grows.

## Testing Guidelines

Use `flutter_test` for widget and unit coverage. Name test files with the `_test.dart` suffix and keep them under `test/`. Mock persistent app state, such as `SharedPreferences`, before pumping widgets when needed. Add or update tests when changing calculation behavior, validation, navigation, or theme persistence. Run `flutter test` before opening a pull request.

## Commit & Pull Request Guidelines

Recent history uses short Conventional Commit-style messages such as `feat: add rent ECC bundle (...)`; follow that pattern for new work (`feat:`, `fix:`, `test:`, `docs:`, `refactor:`). Keep each commit focused on one logical change. Pull requests should include a concise summary, testing performed, linked issue or task when available, and screenshots or screen recordings for visible UI changes.

## Security & Configuration Tips

Do not commit generated build output, local IDE state, signing keys, or device-specific secrets. Keep assets registered in `pubspec.yaml`, and verify Android/iOS permission changes on a real device when adding platform capabilities.
