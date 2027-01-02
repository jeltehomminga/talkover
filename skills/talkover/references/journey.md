# Several screens, or one that is deeper in the app

**Web pages:** each page has an address, and [web.md](web.md) has the loop, so you need no link and no launch argument. The rest counts for pages too: do not log in, pay, send or delete anything, and look at `before.png` before you report a walk.

TalkOver walks one screen. `--open <link>` opens it first; TalkOver taps nothing, so without a link you open each screen yourself. When the user did not name the screens, propose the few that nobody can do without. Ask everything in one message: the screens, the device, the walks, and stopping the app, which loses its state, such as a filled basket.

## Find a way to the screen

Look in the app's code first, and take the first way that is there:

1. **A link**, for `--open`. Search for `scheme` in `app.json` or `app.config.*`, `CFBundleURLSchemes` in an `Info.plist`, and `android:scheme` in `AndroidManifest.xml`; then for the names of the screens, such as the files in `app/` with Expo Router or `linking` with React Navigation.
2. **On iOS, a launch argument** that the app reads, such as `Settings.get('screen')` in React Native or `UserDefaults` in Swift.
3. **A tap**, with a tool that is there already. It has to be done before the walk starts.
4. **Ask the user** to open the screen, and wait for their answer.

When there is no link and no argument, you can propose to add one. Do not add it to the user's app without a yes.

| | iOS | Android |
|---|---|---|
| Stop the app | `xcrun simctl terminate <udid> <bundle-id>` | `adb -s <serial> shell am force-stop <package>` |
| Link, and a walk | `talkover walk --udid <udid> --bundle-id <bundle-id> --open 'basket://orders'` | `talkover walk --udid <serial> --bundle-id <package> --open 'basket://orders'` |
| Link, without a walk | `xcrun simctl openurl <udid> basket://orders` | `adb -s <serial> shell am start -W -a android.intent.action.VIEW -d basket://orders <package>` |
| Launch argument | `xcrun simctl launch <udid> <bundle-id> -screen orders` | Not in React Native without native code |
| Tap | a tool such as AXe, when it is there | `adb -s <serial> shell input tap <x> <y>`, in pixels |
| Picture of the screen | `xcrun simctl io <udid> screenshot "$TMPDIR/screen.png"` | `adb -s <serial> exec-out screencap -p > "$TMPDIR/screen.png"` |

- **`--open`** waits until the app is in front and the screen stands still, at most about 10 seconds. It does not stop the app, and does not know whether the content has loaded. Put the link in single quotes. For a screen of the app, always give `--bundle-id` with it: without it, a link that another app takes is walked in that app, with exit 0. An `https` link that the browser takes is then walked as a web page.
- **iOS asks "Open in “Basket”?" at the first link** on a simulator, and remembers a tap on Open. `--open` then makes no walk and ends with exit 2: ask the user to tap Open, and run it again. Without `--open`, a walk with that question up can read `Open in …`, `Cancel Button` and `Open Button` and end with exit 0, which is not a walk of the app; when the app was stopped, it ends with `… is not running` and exit 1.
- **A launch argument does nothing when the app runs already.** Stop it first.
- **With `adb shell am start` yourself**, keep `-a android.intent.action.VIEW`: without it, the command says `Activity not started`.
- **In an Expo development build, a link does not open a stopped app**, says Expo. Ask for a Release build, or open the app first and then the link.

## Before each walk

- Before the first walk, look at a picture of the screen: is it the right one, has it finished loading, does no question or keyboard cover it? A screen that still loads gives `Loading` as its first words, can lose its heading, and ends with exit 0 all the same.
- Do not log in, pay, send or delete anything to get to a screen, unless the user said so.

## Walk them all

Take a folder that does not exist yet: `--out` empties a file that is there. After exit 2 the old file can still be there: do not read it as the new walk. Three small screens take about 100 seconds. When your shell call has a shorter limit than the walks need, give each screen its own call, and write the values out: variables do not outlive a call.

On iOS:

```sh
app=<bundle-id>; device=<udid>; folder="$TMPDIR/talkover-journey-1"; mkdir -p "$folder"
for screen in basket orders; do
  xcrun simctl terminate $device $app
  talkover walk --udid $device --bundle-id $app --open "basket://$screen" --text --out "$folder/$screen.jsonl" --pictures "$folder/$screen" || { echo "exit $? at $screen"; break; }
done
```

On Android:

```sh
app=<package>; device=<serial>; folder="$TMPDIR/talkover-journey-1"; mkdir -p "$folder"
for screen in basket orders; do
  adb -s $device shell am force-stop $app
  talkover walk --udid $device --bundle-id $app --open "basket://$screen" --silent --text --out "$folder/$screen.jsonl" --pictures "$folder/$screen" || { echo "exit $? at $screen"; break; }
done
```

When a screen loads its content, open the link without a walk in place of `--open`, wait until it is there (`sleep 5`, or longer), and then walk. The same with a launch argument: `xcrun simctl launch $device $app -screen $screen`.

The loop does not wait for your eyes. So **before you report a walk, look at its `before.png`:** the right screen, loaded, with nothing over it. If not, that walk does not count.

On iOS a screen with the same words at every stop can end early with `repeat`: walk it again with `--max-repeats 10`.

A walk does not tell what is said after a tap, what the rotor and gestures give, or what is in a menu that nobody opened. Say so in the report, and that a person still has to do the journey once with the screen reader.

## Later

To keep the walks, ask the user for a folder outside the repo: `$TMPDIR` gets emptied. After a change to the app, walk into a new folder, and run `talkover diff` for each screen. A time, a date or a count that differs is not a change of the app.
