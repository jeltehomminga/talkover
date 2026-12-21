# A walk that ended early

What VoiceOver said, and what to see in it: [Transcripts](https://jeltehomminga.github.io/talkover/transcripts/#a-walk-that-ended-early) on the docs site.

## How it was made

On 2026-12-21, with TalkOver shortly before 0.10.1 (the runner says 0.10.0), Xcode 27.3 and an iPhone 18 Pro simulator with iOS 27.2:

```sh
xcrun simctl launch "$UDID" com.example.basket -screen orders
bin/talkover walk --udid "$UDID" --bundle-id com.example.basket --pause 4 --pictures pictures --out lines.jsonl
```

[`lines.jsonl`](lines.jsonl) holds the JSON lines as `run.sh` wrote them. The pictures are not in the repo.

The app is [`App.js`](../react-native/App.js); [how to build it](../react-native/transcript.md#the-app).
