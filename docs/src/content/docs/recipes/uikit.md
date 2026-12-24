---
title: UIKit
description: Walk a UIKit app with VoiceOver and find the places where it says nothing.
---

This recipe takes you from a UIKit app in the iOS Simulator to the words VoiceOver says in it. For an Android app, see [Android](/talkover/android/).

## Start the app

In Xcode 27.2 or 27.3, pick an iPhone simulator with iOS 27.2 as the run destination, and press Run. Newer versions were not tried. To do this from the shell, see the workflow in the [CI recipe](/talkover/recipes/ci/#walk-and-compare-with-github-actions).

Then go to the screen you want to hear. TalkOver walks the app in front and does not restart it, so the app stays on that screen.

## Walk the screen

With TalkOver installed, as in the [quick start](/talkover/quick-start/):

```sh
talkover walk
```

TalkOver finds the booted simulator by itself. Is more than one booted? Then [say which one](/talkover/quick-start/#more-than-one-simulator).

VoiceOver comes on, moves forward from element to element, and is off again at the end. The terminal shows what it said at every stop.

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

A stop where VoiceOver said nothing shows as `(no speech)`:

```text
2. (no speech)
```

There, someone who listens hears nothing and does not know what is in front of them. To find the element in your app, write JSON lines, in which `ring` is its frame, in points from the top left of the screen:

```sh
talkover walk --out walk.jsonl
jq -c 'select(.type == "step" and .utterance == null) | {index, ring}' walk.jsonl
```

```json
{"index":2,"ring":{"x":16,"y":170.67,"width":96,"height":96}}
```
