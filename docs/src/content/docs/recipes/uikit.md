---
title: UIKit
description: Walk a UIKit app with VoiceOver and find the places where it says nothing.
---

This recipe takes you from a UIKit app in the iOS Simulator to the words VoiceOver says in it.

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

## From properties to speech

A row that removes an item when you tap it, made of a plain `UIView`:

```swift
import UIKit

final class BasketViewController: UIViewController {
    let titleLabel = UILabel()
    let removeRow = UIView()

    override func viewDidLoad() {
        super.viewDidLoad()
        titleLabel.text = "Basket"
        titleLabel.accessibilityTraits.insert(.header)

        removeRow.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(removeMilk)))
        removeRow.isAccessibilityElement = true
        removeRow.accessibilityLabel = "Remove milk"
        removeRow.accessibilityTraits = .button
        // Layout left out.
    }

    @objc func removeMilk() {}
}
```

`insert(.header)` adds the heading and keeps the traits the label has already. A plain `UIView` is no stop for VoiceOver until `isAccessibilityElement` is `true`. Then it needs words, from `accessibilityLabel`, and a role, from `accessibilityTraits`.

The label comes first, then the role word. That is how VoiceOver spoke in Settings: "Settings Heading", "General Button". So the expected shape here, not a recorded one, is "Basket Heading" and "Remove milk Button". Leave out the label and the trait, and expect a stop where VoiceOver says nothing.

## Read what VoiceOver said

Find the stops where VoiceOver said nothing:

```sh
jq -c 'select(.type == "step" and .utterance == null) | {index, ring}' walk.jsonl
```

For the walk of Apple's Settings app, it prints nothing: VoiceOver said something at every stop. A silent stop prints a line like this one:

```json
{"index":2,"ring":{"x":16,"y":170.67,"width":96,"height":96}}
```

There, someone who listens hears nothing and does not know what is in front of them. The `ring` is the frame of the element, in points from the top left of the screen, so you can find it in your app.
