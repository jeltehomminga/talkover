---
title: SwiftUI
description: Walk a SwiftUI app with VoiceOver and find what it says at its headings and buttons.
---

This recipe takes you from a SwiftUI app in the iOS Simulator to the words VoiceOver says in it. For an Android app, see [Android](/talkover/android/).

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

For Apple's Settings app, the list begins like this:

```text
1. Settings Heading
2. Apple Account , Sign in to access your iCloud data, the App Store, Apple services, and more. Button
3. General Button
4. Accessibility Button
5. Action Button Button
```

Find the headings: VoiceOver says "Heading" after their words. Someone who uses VoiceOver can jump from heading to heading, so a screen without one is harder to find their way in. VoiceOver says its role words in the language of the simulator.
