---
title: SwiftUI
description: Walk a SwiftUI app with VoiceOver and find what it says at its headings and buttons.
---

This recipe takes you from a SwiftUI app in the iOS Simulator to the words VoiceOver says in it.

## Start the app

TalkOver needs Xcode 27.2 or later and a booted simulator with iOS 27.2 or later. List the booted simulators:

```sh
xcrun simctl list devices booted
```

Keep the UDID of yours, the long code in brackets, in a variable:

```sh
export UDID=<udid>
```

None booted yet? `xcrun simctl list devices available` lists them all, `xcrun simctl boot <udid>` starts one, and `open -a Simulator` shows it.

In Xcode, pick that simulator as the run destination and press Run. Or build, install and start the app from the shell:

```sh
xcodebuild -scheme Basket -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build build
xcrun simctl install "$UDID" build/Build/Products/Debug-iphonesimulator/Basket.app
xcrun simctl launch "$UDID" com.example.basket
```

Then go to the screen you want to hear. TalkOver brings the app to the front and does not restart it, so the app stays on that screen.

## Find the bundle id

It is the bundle identifier of the app's target, `PRODUCT_BUNDLE_IDENTIFIER` in its build settings. To see the bundle id of every app on the simulator:

```sh
xcrun simctl listapps "$UDID" | grep CFBundleIdentifier
```

## Walk the screen

With TalkOver installed, as in the [quick start](/talkover/quick-start/):

```sh
talkover walk --udid "$UDID" --bundle-id com.example.basket | tee walk.jsonl
```

VoiceOver comes on, moves forward from element to element, and is off again at the end. Every place where it stops is one JSON line, kept in `walk.jsonl`. The [JSON output page](/talkover/json-output/) explains every field.

## From modifiers to speech

```swift
import SwiftUI

struct BasketView: View {
    var body: some View {
        VStack(alignment: .leading) {
            Text("Basket")
                .font(.largeTitle)
                .accessibilityAddTraits(.isHeader)
            Button(action: removeMilk) {
                Image(systemName: "trash")
            }
            .accessibilityLabel("Remove milk")
        }
    }

    func removeMilk() {}
}
```

A large font only looks like a heading. `.accessibilityAddTraits(.isHeader)` makes it one for VoiceOver too. A `Button` is a button already, so `.accessibilityLabel(_:)` only gives it words: the trash icon shows that something goes, not what.

The label comes first, then the role word. That is how VoiceOver spoke in Settings: "Settings Heading", "General Button". So the expected shape here, not a recorded one, is "Basket Heading" and "Remove milk Button".

## Read what VoiceOver said

Find the headings:

```sh
jq -c 'select(.type == "step" and (.utterance // "" | endswith(" Heading"))) | {index, utterance}' walk.jsonl
```

For the walk of Apple's Settings app, it prints:

```json
{"index":1,"utterance":"Settings Heading"}
```

Someone who uses VoiceOver can jump from heading to heading, so a screen without one is harder to find their way in. VoiceOver says its role words in the language of the simulator: this filter is for English.
