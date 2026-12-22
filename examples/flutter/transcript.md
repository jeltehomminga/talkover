# A walk of a Flutter screen

What VoiceOver said, and what to see in it: [Flutter](https://jeltehomminga.github.io/talkover/recipes/flutter/) on the docs site.

## How it was made

On 2026-12-22, with TalkOver shortly before 0.11.0 (the runner says 0.10.1), Flutter 3.50.4, Xcode 27.3 and an iPhone 18 Pro simulator with iOS 27.2:

```sh
xcrun simctl launch "$UDID" com.example.basket --route=/basket
bin/talkover walk --udid "$UDID" --bundle-id com.example.basket --pictures pictures --out lines.jsonl
```

[`lines.jsonl`](lines.jsonl) holds the JSON lines as `run.sh` wrote them. The pictures are not in the repo.

## The app

[`main.dart`](main.dart) is the whole app, with four more screens: `/lost-label`, `/problems`, `/orders` and `/same-words`. To build it, with Flutter 3.50.4:

```sh
flutter create --platforms ios --org com.example --project-name basket --empty basket
cd basket
mkdir assets
cp ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png assets/icon.png
```

Put `main.dart` in place of `lib/main.dart`, and add the picture under `flutter:` in `pubspec.yaml`:

```yaml
  assets:
    - assets/icon.png
```

Then run `flutter build ios --simulator --debug` and `xcrun simctl install "$UDID" build/ios/iphonesimulator/Runner.app`. Flutter has no release build for the simulator.
