# A walk of a React Native screen with mistakes, with TalkBack

What TalkBack said, and how it differs from VoiceOver: [Transcripts](https://jeltehomminga.github.io/talkover/transcripts/#the-same-screen-with-mistakes-with-talkback) on the docs site.

## How it was made

On 2026-12-23, with TalkOver 0.13.0, on an emulator with Android 17 and Google's TalkBack 17.0.0. No simulator was booted, so TalkOver found the emulator by itself:

```sh
adb shell am force-stop com.example.basket
adb shell am start -W -a android.intent.action.VIEW -d basket://problems
talkover walk --pause 5 --pictures pictures > lines.jsonl
```

[`lines.jsonl`](lines.jsonl) holds the JSON lines as `run.sh` wrote them. The pictures are not in the repo.

## The app

It is the screen `Problems` of [`App.js`](../react-native/App.js), the one that was walked [with VoiceOver](../react-native-problems/transcript.md). Two things are different in the app for Android:

- **How a screen is opened.** iOS gives the app the launch argument `-screen problems`. Android opens a link: `app.json` has `"scheme": "basket"`, and `App` reads the link with React Native's `Linking`:

  ```js
  const [screen, setScreen] = useState('basket');
  useEffect(() => { Linking.getInitialURL().then((url) => url && setScreen(url.split('://')[1])); }, []);
  ```

- **The picture.** It is a carton of milk in place of the app's icon. There is no word on it, because TalkBack also reads words that it finds in a picture without a label.

To build it, follow [the steps for iOS](../react-native/transcript.md#the-app) with these two changes, add `"package": "com.example.basket"` under `android` in `app.json`, and run `npx expo run:android --variant release`.
