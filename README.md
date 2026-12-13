# Jewish Radio (Windows + Android)

One Flutter codebase builds both apps. The screen is a vertical list of station buttons, each with a short description. Tap to play, tap again to stop. While playing, the live "now playing" text sent by the station (ICY metadata) appears under the station name.

## Setup

1. Install Flutter: https://docs.flutter.dev/get-started/install
   - For Windows builds also install Visual Studio with the "Desktop development with C++" workload.
   - For Android builds install Android Studio.
2. Create the project shell, then copy these files over it:

```
flutter create jewish_radio
cd jewish_radio
# replace lib/main.dart and pubspec.yaml with the ones from this folder
flutter pub get
```

3. Android only: open `android/app/src/main/AndroidManifest.xml`.
   - Add inside `<manifest>`: `<uses-permission android:name="android.permission.INTERNET"/>`
   - Add to the `<application ...>` tag: `android:usesCleartextTraffic="true"` (many radio streams are plain http)

## Run / build

```
flutter run -d windows
flutter run -d <android device>

flutter build windows            # build/windows/x64/runner/Release
flutter build apk --release      # build/app/outputs/flutter-apk/JewishRadio.apk
```

## Stations

Edit the `stations` list at the top of `lib/main.dart`.

- If you have a station's official stream URL, add `streamUrl: 'https://...'`. This is the most reliable option.
- Otherwise the app searches the free Radio Browser directory by name and uses the most-voted match. Check each station once and set `streamUrl` for any that match the wrong stream. Toker in particular needs checking.

## Notes

- "Now playing" only shows if the station sends ICY metadata. Most Icecast and Shoutcast streams do.
- Playback stops when the Android app is closed or the screen is locked for a long time. To keep it playing in the background, add the `audio_service` package (foreground service plus lock-screen controls). This is a good second step.
- Check each station's terms before publishing the app to the Play Store or Microsoft Store. Some stations only allow listening through their own apps.
