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

[`App.js`](App.js) is the whole app, with the screens of three walks. The code for links came in after these walks; the screens are the same. To build it, with Expo SDK 58:

```sh
npx create-expo-app@latest basket --template blank
cd basket
npx expo install @expo/vector-icons expo-font
```

Put `App.js` and [`app.json`](app.json) in place of the ones there, and run `npx expo run:ios --configuration Release`, or `npx expo run:android --variant release` for Android. `app.json` has the app's ID on both, and `"scheme": "basket"`, which makes links such as `basket://orders` open the app.
