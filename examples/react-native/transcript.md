# A walk of a React Native screen

What VoiceOver said, and what to see in it: [Transcripts](https://jeltehomminga.github.io/talkover/transcripts/#a-react-native-screen) on the docs site.

## How it was made

On 2026-12-21, with TalkOver shortly before 0.10.1 (the runner says 0.10.0), Xcode 27.3 and an iPhone 18 Pro simulator with iOS 27.2:

```sh
xcrun simctl launch "$UDID" com.example.basket -screen basket
bin/talkover walk --udid "$UDID" --bundle-id com.example.basket --pause 3 --pictures pictures --out lines.jsonl
```

[`lines.jsonl`](lines.jsonl) holds the JSON lines as `run.sh` wrote them. The pictures are not in the repo.

## The app

[`App.js`](App.js) is the whole app, with the screens of three walks. To build it, with Expo SDK 58:

```sh
npx create-expo-app@latest basket --template blank
cd basket
npx expo install @expo/vector-icons expo-font
```

Put `App.js` in place of the one there, add `"bundleIdentifier": "com.example.basket"` under `ios` in `app.json`, and run `npx expo run:ios --configuration Release`.
