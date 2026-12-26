# Several screens, or one that is deeper in the app

TalkOver walks the screen that is in front. It opens no screen and taps nothing, so you open each screen first. When the user did not name the screens, propose the few that nobody can do without. Ask everything in one message: the screens, the device, the walks, and stopping the app, which loses its state, such as a filled basket.

## Find a way to the screen

Look in the app's code first, and take the first way that is there:

1. **On iOS, a launch argument** that the app reads, such as `Settings.get('screen')` in React Native or `UserDefaults` in Swift. iOS asks nothing then.
2. **A link.** Search for `scheme` in `app.json` or `app.config.*`, `CFBundleURLSchemes` in an `Info.plist`, and `android:scheme` in `AndroidManifest.xml`; then for the names of the screens, such as the files in `app/` with Expo Router or `linking` with React Navigation.
3. **A tap**, with a tool that is there already. It has to be done before the walk starts.
4. **Ask the user** to open the screen, and wait for their answer.

When there is no link and no argument, you can propose to add one. Do not add it to the user's app without a yes.

| | iOS | Android |
|---|---|---|
| Stop the app | `xcrun simctl terminate <udid> <bundle-id>` | `adb -s <serial> shell am force-stop <package>` |
| Link | `xcrun simctl openurl <udid> basket://orders` | `adb -s <serial> shell am start -W -a android.intent.action.VIEW -d basket://orders <package>` |
| Launch argument | `xcrun simctl launch <udid> <bundle-id> -screen orders` | Not in React Native without native code |
| Tap | a tool such as AXe, when it is there | `adb -s <serial> shell input tap <x> <y>`, in pixels |
| Picture of the screen | `xcrun simctl io <udid> screenshot "$TMPDIR/screen.png"` | `adb -s <serial> exec-out screencap -p > "$TMPDIR/screen.png"` |

- **iOS asks "Open in “Basket”?" at the first link** on a simulator, and remembers a tap on Open. Open one link before the first walk, and ask the user to tap Open. With the question up, a walk of a stopped app ends with `… is not running` and exit 1; with the app running behind it, the walk reads `Open in …`, `Cancel Button` and `Open Button`, and ends with exit 0: that is not a walk of the app.
- **A launch argument does nothing when the app runs already.** Stop it first.
- **On Android, keep `-a android.intent.action.VIEW`.** Without it, the command says `Activity not started`.
- **In an Expo development build, a link does not open a stopped app**, says Expo. Ask for a Release build, or open the app first and then the link.

## Before each walk

- Before the first walk, look at a picture of the screen: is it the right one, has it finished loading, does no question or keyboard cover it? A screen that still loads gives `Loading` as its first words, can lose its heading, and ends with exit 0 all the same.
- Do not log in, pay, send or delete anything to get to a screen, unless the user said so.

## Walk them all

Take a folder that does not exist yet: `--out` empties a file that is there, also when the walk then does not start. Three small screens take about 100 seconds. When your shell call has a shorter limit than the walks need, give each screen its own call, and write the values out: variables do not outlive a call.

On iOS. This opens each screen with a link. When the app reads a launch argument instead, write `xcrun simctl launch $device $app -screen $screen` in place of the line with `openurl`:

```sh
app=<bundle-id>; device=<udid>; folder="$TMPDIR/talkover-journey-1"; mkdir -p "$folder"
for screen in basket orders; do
  xcrun simctl terminate $device $app
  xcrun simctl openurl $device basket://$screen
  sleep 5
  talkover walk --udid $device --bundle-id $app --out "$folder/$screen.jsonl" --pictures "$folder/$screen" || { echo "exit $? at $screen"; break; }
done
```

On Android:

```sh
app=<package>; device=<serial>; folder="$TMPDIR/talkover-journey-1"; mkdir -p "$folder"
for screen in basket orders; do
  adb -s $device shell am force-stop $app
  adb -s $device shell am start -W -a android.intent.action.VIEW -d basket://$screen $app
  sleep 5
  talkover walk --udid $device --bundle-id $app --silent --out "$folder/$screen.jsonl" --pictures "$folder/$screen" || { echo "exit $? at $screen"; break; }
done
```

Then read them all:

```sh
for file in "$TMPDIR"/talkover-journey-1/*.jsonl; do echo "$file"; jq -a -c 'del(.ring, .seconds, .picture)' "$file"; done
```

The loop does not wait for your eyes. So **before you report a walk, look at its `before.png`:** the right screen, loaded, with nothing over it. If not, that walk does not count.

On iOS a screen with the same words at every stop can end early with `repeat`: walk it again with `--max-repeats 10`.

A walk does not tell what is said after a tap, what the rotor and gestures give, or what is in a menu that nobody opened. Say so in the report, and that a person still has to do the journey once with the screen reader.

## Later

To keep the walks, ask the user for a folder outside the repo: `$TMPDIR` gets emptied. After a change to the app, walk into a new folder, and run `talkover diff` for each screen. A time, a date or a count that differs is not a change of the app.
