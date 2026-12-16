# FrumRadio (Windows + Android)

One Flutter codebase builds both apps. The screen is a vertical list of station buttons, each with a short description. Tap to play, tap again to stop. While playing, the live "now playing" text sent by the station (ICY metadata) appears under the station name.

All stations are free to listen to without time limits on both Windows and Android.

## Setup

1. Install Flutter: https://docs.flutter.dev/get-started/install
   - For Windows builds also install Visual Studio with the "Desktop development with C++" workload.
   - For Android builds install Android Studio.
2. From the project folder, install dependencies:

```
flutter pub get
```

The Android manifest already includes internet access and allows the HTTP streams
used by some stations.

## Run / build

```
flutter run -d windows
flutter run -d <android device>

flutter build windows --release --split-debug-info=build/symbols/windows
                                # build/windows/x64/runner/Release
flutter build appbundle --release --split-debug-info=build/symbols/android
                                # build/app/outputs/bundle/release/app-release.aab
```

## Android release builds

The Android App Bundle lets Google Play deliver only the native libraries needed
by each device, unlike a universal APK. For direct installation, build an APK
for the device architecture, for example:

```
flutter build apk --release --target-platform android-arm64 --split-debug-info=build/symbols/android-apk
```

Keep the generated `build/symbols` files for each release; they are needed to
symbolize production Dart stack traces.

## Microsoft Store MSIX

The Windows app is configured for x64 MSIX packaging with the FrumRadio logo.
Generate the platform launcher icons and a development MSIX with:

```
dart run flutter_launcher_icons
dart run msix:create
```

The development package uses a test identity, is written to
`build/windows/x64/runner/Release/FrumRadio.msix`, and is not ready to upload
to the Microsoft Store. Sideload testing requires trusting its test certificate.
First reserve FrumRadio in Partner Center, then update `msix_config` in
`pubspec.yaml` with the exact
`identity_name`, `publisher`, and `publisher_display_name` from Product identity.
Set `store: true` and use a four-part `msix_version` that is higher than any
previous submission, then run `dart run msix:create` again.

## Stations

Edit the `stations` list at the top of `lib/main.dart`.

- If you have a station's official stream URL, add `streamUrl: 'https://...'`. This is the most reliable option.
- Otherwise the app searches the free Radio Browser directory by name and uses the most-voted match. Check each station once and set `streamUrl` for any that match the wrong stream. Toker in particular needs checking.

## Notes

- "Now playing" only shows if the station sends ICY metadata. Most Icecast and Shoutcast streams do.
- Playback stops when the Android app is closed or the screen is locked for a long time. To keep it playing in the background, add the `audio_service` package (foreground service plus lock-screen controls). This is a good second step.
- Check each station's terms before publishing the app to the Play Store or Microsoft Store. Some stations only allow listening through their own apps.
