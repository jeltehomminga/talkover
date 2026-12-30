#!/bin/bash
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Checks the runner without a simulator, in about 30 seconds: tests/main.swift, run.sh as a copy next
# to a dummy project, with fakes of xcodebuild, xcrun, getconf, mktemp and osascript first on PATH, and
# install.sh from a release in a folder. The fake xcodebuild plays the Swift runner as
# docs/src/content/docs/json-output.md describes it.
set -u
cd "$(dirname "$0")" || exit 1
repo=$(cd .. && pwd)

work=$(mktemp -d)
runner=$work/runner
export FAKE=$work/fake # where the fakes keep their state
export FAKE_MODE="" FAKE_STEPS=3
unset TALKOVER_UDID
A=AAAAAAAA-0000-0000-0000-00000000000A # booted, iOS 27.2
B=BBBBBBBB-0000-0000-0000-00000000000B # booted, iOS 27.2
C=CCCCCCCC-0000-0000-0000-00000000000C # booted, iOS 27.0
D=DDDDDDDD-0000-0000-0000-00000000000D # not booted
mkdir -p "$work/bin" "$FAKE" "$runner/TalkOver.xcodeproj/"{xcuserdata,xcshareddata} "$runner/TalkOverRunner"
cp run.sh "$runner/"
mkdir -p "$work/checkout/bin" && cp ../bin/talkover "$work/checkout/bin/" && cp -R ../lib "$work/checkout/" &&
  ln -s "$runner" "$work/checkout/ios"
ln -s "$work/checkout/bin/talkover" "$work/bin/talkover" # as an installed command
echo project > "$runner/TalkOver.xcodeproj/project.pbxproj"
echo source > "$runner/TalkOverRunner/VoiceOverTests.swift"
# A release for install.sh, of these files before any walk: v9.9.9, and v9.9.8 with a wrong checksum.
mkdir -p "$work/release/"v9.9.{8,9} "$work/talkover-9.9.9" && cp -R "$runner" "$work/talkover-9.9.9/ios" &&
  cp -R ../bin ../lib "$work/talkover-9.9.9/" && tar -czf "$work/release/v9.9.9/talkover-9.9.9.tar.gz" -C "$work" talkover-9.9.9
(cd "$work/release/v9.9.9" && shasum -a 256 talkover-9.9.9.tar.gz > talkover-9.9.9.tar.gz.sha256)
cp "$work/release/v9.9.9/talkover-9.9.9.tar.gz" "$work/release/v9.9.8/talkover-9.9.8.tar.gz"
echo "0000  talkover-9.9.8.tar.gz" > "$work/release/v9.9.8/talkover-9.9.8.tar.gz.sha256"
mkdir "$work/.git" # the runner is in a clone, which builds in its own ios/build
echo 27.2 > "$FAKE/xcode"
echo 27.2 > "$FAKE/ios" # of A and B, and of the runtime
touch "$FAKE/pids"

cleanup() {
  local pid
  while read -r pid; do kill "$pid" 2> /dev/null; done < "$FAKE/pids"
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

failed=0
xcrun --sdk macosx swiftc -O -swift-version 6 TalkOverRunner/{JSONLines,NotReached,Ring,Standstill}.swift tests/main.swift \
  -o "$work/checks" && "$work/checks" || failed=1

cat > "$work/bin/getconf" << 'END'
#!/bin/bash
echo "$FAKE" # the folder for the locks
END

cat > "$work/bin/mktemp" << 'END'
#!/bin/bash
exec /usr/bin/mktemp -d "$FAKE/run.XXXXXX"
END

cat > "$work/bin/xcrun" << 'END'
#!/bin/bash
echo "$*" >> "${FAKE%/*}/asked" # not in $FAKE, which doctor must leave as it was
[[ $FAKE_MODE != warns ]] || echo "warning: something odd" >&2
case "$2 $3${4:+ $4}" in
  "getenv C"*) echo 27.0 ;;
  "getenv D"*) echo "Unable to lookup in current state: Shutdown" >&2; exit 149 ;;
  "getenv "*) cat "$FAKE/ios" ;;
  "listapps "*) echo '{"com.example.app": {}, "com.example.behind": {}}' ;;
  "spawn "*" launchctl") # the app, a service that simctl does not list, an app behind, and one that ended
    printf '70\t0\tcom.apple.SpringBoard\n'
    printf '%s\t0\tUIKitApplication:%s[6568][rb-legacy]\n' 47 com.example.app 47 com.example.service 4 com.example.behind - com.example.ended ;;
  "spawn "*" log")
    echo "$(date +%s) $*" >> "$FAKE/log-reads"
    case $FAKE_MODE in
      slow-boot*) [[ $* != *"--last boot"* ]] || sleep 3.1 ;; # as after days without a restart
      slow-log) [[ ! -e $FAKE/opened ]] || sleep 3.1 ;;
    esac
    cat "$FAKE/links" 2> /dev/null ;;
  "openurl "*) # SpringBoard's log, with the process number of the simulator's start that is up now
    [[ $FAKE_MODE != no-app ]] || { echo "Simulator device failed to open $4." >&2; exit 115; }
    printf '%s\n' "$#" "$4" > "$FAKE/opened"
    now=$(date) question='[com.apple.SpringBoard:AlertItems] Received request to activate alertItem: <SBUserNotificationAlert: 0x1b; title: Openen met App?; source: lsd; pid: 9>'
    case $FAKE_MODE in
      asks) echo "$now Df SpringBoard[70:1] $question" >> "$FAKE/links" ;;
      no-answer) ;;
      other-opens) echo "$now Df SpringBoard[70:1] Received request to open \"com.example.behind\" with url \"x:<private>\" from lsd:9 on behalf of CoreSimulatorBr:7." >> "$FAKE/links" ;;
      *) echo "$now $RANDOM Df SpringBoard[70:1] Received request to open \"com.example.app\" with url \"x:<private>\" from lsd:9 on behalf of CoreSimulatorBr:7." >> "$FAKE/links" ;;
    esac ;;
  "io "*" screenshot")
    [[ $FAKE_MODE != no-picture ]] || exit 1
    [[ $FAKE_MODE != asks-later ]] || echo 'Df SpringBoard[70:1] Received request to activate alertItem: <SBUserNotificationAlert: 0x2c; title: Open in “B”?; source: lsd; pid: 9>' >> "$FAKE/links"
    [[ $FAKE_MODE != stopped-* ]] || kill -${FAKE_MODE#stopped-} "$PPID"
    [[ $FAKE_MODE != one-picture || ! -e $FAKE/shot ]] || exit 1
    touch "$FAKE/shot"
    [[ $FAKE_MODE == moves ]] && echo $RANDOM > "$5" || echo still > "$5" ;;
  "spawn "*) cat "$FAKE/voiceover-$3" ;; # no file: VoiceOver was never on, and defaults read fails
  "list runtimes") echo "iOS $(cat "$FAKE/ios") (27.2 - 24B8117) - com.apple.CoreSimulator.SimRuntime.iOS-27-2" ;;
  "list devices"*)
    printf '%s\n' "== Devices ==" "-- iOS 27.0 --" "    iPhone (CCCCCCCC-0000-0000-0000-00000000000C) (Booted) " "-- iOS $(cat "$FAKE/ios") --"
    [[ $FAKE_MODE == none-booted ]] || echo "    iPhone (AAAAAAAA-0000-0000-0000-00000000000A) (Booted) "
    [[ $FAKE_MODE != two-booted ]] || echo "    iPhone (BBBBBBBB-0000-0000-0000-00000000000B) (Booted) " ;;
esac
END

cat > "$work/bin/ps" << 'END'
#!/bin/bash
[[ $2 == pri= ]] || exec /bin/ps "$@"
case $FAKE_MODE in # the fake launchctl gives the priority as the pid
  home) echo 4 ;;
  slow-boot-late) [[ $4 != 47 || -e $FAKE/came ]] && echo "$4" || { touch "$FAKE/came"; echo 4; } ;; # one look too early
  two-in-front) echo 47 ;;
  switching) [[ $4 == 47 || ! -e $FAKE/switched ]] && echo 47 || echo 4; [[ $4 == 47 ]] || touch "$FAKE/switched" ;;
  *) echo "$4" ;;
esac
END

cat > "$work/bin/osascript" << 'END'
#!/bin/bash
echo false # the Mac's sound is not muted
END

cat > "$work/bin/xcodebuild" << 'END'
#!/bin/bash
if [[ $1 == -version ]]; then
  [[ $FAKE_MODE != warns ]] || echo "warning: something odd" >&2
  printf 'Xcode %s\nBuild version 27B52\n' "$(cat "$FAKE/xcode")"
  exit
fi
echo $$ >> "$FAKE/pids"
echo "fake xcodebuild $*"

if [[ $1 == build-for-testing ]]; then
  echo build >> "$FAKE/builds"
  mkdir "$FAKE/building" || { echo "error: database is locked"; exit 65; } # two builds at once
  trap 'rmdir "$FAKE/building"' EXIT
  sleep 60 > /dev/null 2>&1 & # a service that a build leaves behind
  echo $! >> "$FAKE/pids"
  case $FAKE_MODE in
    build-fails) echo "VoiceOverTests.swift:3:1: error: no such thing"; exit 65 ;;
    edit-during-build) echo edit >> TalkOverRunner/VoiceOverTests.swift ;;
    slow-build) sleep 1.5 ;;
  esac
  derived=${!#} # the folder after -derivedDataPath, the last argument
  mkdir -p "$derived/Build/Products" TalkOver.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/configuration
  touch "$derived/Build/Products/Fake.xctestrun"
  exit
fi

# test-without-building. The real one takes the prefix off too.
for name in ${!TEST_RUNNER_@}; do
  export "${name#TEST_RUNNER_}=${!name}"
done
while (($#)); do
  case $1 in
    -xctestrun) [[ -e $2 ]] || exit 66 ;;
    -destination) udid=${2##*id=} ;;
    -only-testing:TalkOverRunner/VoiceOverTests/*) method=${1##*/} ;;
  esac
  shift
done
echo "$method" >> "$FAKE/methods"
if [[ $method == testTurnOff ]]; then
  [[ $FAKE_MODE == crash-for-good ]] || echo 0 > "$FAKE/voiceover-$udid"
  exit
fi

env | grep ^TALKOVER_ | sort > "$FAKE/parameters"
say() {
  printf '%s\n' "$1" | tee -a "$FAKE/said-$udid" >> "$TALKOVER_OUTPUT"
}
: > "$FAKE/said-$udid"
say "{\"type\":\"start\",\"schemaVersion\":1,\"runner\":\"0.3.1\",\"xcode\":\"$TALKOVER_XCODE\",\"ios\":\"27.2\"}"
if [[ $method == testTurn ]]; then
  while [[ $FAKE_MODE == late-stop && ! -e $TALKOVER_STOP ]]; do sleep 0.05; done
  say "{\"type\":\"end\",\"schemaVersion\":1,\"reason\":\"done\",\"orientation\":\"$TALKOVER_ORIENTATION\"}"
  exit
fi
if [[ $method == testTree ]]; then
  say '{"type":"tree","schemaVersion":1,"root":{"type":"application","children":[]}}'
  say '{"type":"end","schemaVersion":1,"reason":"done","elements":1}'
  exit
fi
if [[ $method == testAudit ]]; then
  echo 0 > "$FAKE/voiceover-$udid"
  end='"reason":"done"' count=issues
else
  echo 1 > "$FAKE/voiceover-$udid"
  end='"reason":"stayed"' count=steps
fi
for ((step = 1; step <= FAKE_STEPS; step++)); do
  sleep 0.1
  if [[ -e $TALKOVER_STOP ]] || ! kill -0 "$TALKOVER_PID" 2> /dev/null; then
    [[ $FAKE_MODE != crash-on-stop ]] || exit 65
    end='"reason":"error","message":"stopped"'
    break
  fi
  if [[ $method == testAudit ]]; then
    say '{"type":"issue","schemaVersion":1,"kind":"contrast","summary":"Contrast failed","detail":"…","element":null}'
    continue
  fi
  # Escapes, a letter of two bytes, and more than one sysread of text.
  say "{\"type\":\"step\",\"schemaVersion\":1,\"index\":$step,\"utterance\":\"\\u00e9 é \\\"a\\\" \\n 50% $(printf '%09000d' 0)\"}"
  [[ $FAKE_MODE != crash* ]] || exit 65
done
[[ $FAKE_MODE != again ]] || say '{"type":"step","schemaVersion":1,"index":4,"utterance":"View","moved":null,"repeat":1}'
if [[ $FAKE_MODE == stays ]]; then
  say '{"type":"step","schemaVersion":1,"index":4,"utterance":null}'
  for words in new new '\uf5f6\udb80\udc01 \u00e9 \ud83d\ude00\u2028Button'; do
    sleep 0.2 # each in a batch of its own
    say "{\"type\":\"stay\",\"schemaVersion\":1,\"utterance\":\"$words\",\"possiblyTruncated\":true}"
  done
fi
[[ $FAKE_MODE != error ]] || end='"reason":"error","message":"The app \"x\" is not running."'
if [[ $FAKE_MODE == incomplete ]]; then
  say '{"type":"error","schemaVersion":1,"kind":"dynamicType","message":"no such thing"}'
  end='"reason":"incomplete"'
fi
element() { printf '{"type":"button","label":"%s","identifier":"","frame":{"x":1,"y":2,"width":3,"height":4}}' "$1"; }
case $FAKE_MODE in
  missed-above) end+=",\"notReached\":{\"before\":[$(element 'Ba\u001bck')],\"after\":[]}" ;;
  missed-below) end+=",\"notReached\":{\"before\":[],\"after\":[$(element Help),$(element '\uf5f6'),$(element Last)]}" ;;
  missed-both) end+=",\"notReached\":{\"before\":[$(element Back),$(element Top)],\"after\":[$(element Help),$(element Me),$(element Last)]}" ;;
  missed-limit) end="\"reason\":\"limit\",\"notReached\":{\"before\":[],\"after\":[$(element Help)]}" ;;
  missed-error) end="\"reason\":\"error\",\"message\":\"x\",\"notReached\":{\"before\":[],\"after\":[$(element Help)]}" ;;
esac
[[ $FAKE_MODE != slow-off ]] || sleep 1.5
echo 0 > "$FAKE/voiceover-$udid"
[[ $FAKE_MODE == no-end ]] || say "{\"type\":\"end\",\"schemaVersion\":1,$end,\"$count\":$((step - 1))}"
END

chmod +x "$work"/bin/*
export PATH=$work/bin:$PATH

check() { # prints how the command just before it went
  if (($? == 0)); then
    echo "ok    $1"
  else
    echo "FAIL  $1"
    sed 's/^/      stderr: /' "$work/err"
    failed=1
  fi
}

walk() { # a walk of simulator $1, with further options
  "$runner/run.sh" walk --bundle-id com.example.app --udid "$@" > "$work/out" 2> "$work/err"
}

audit() { # an audit of simulator $1, with further options
  "$runner/run.sh" audit --bundle-id com.example.app --udid "$@" > "$work/out" 2> "$work/err"
}

in_terminal() { # a short walk of simulator A with stdout and stderr in a terminal
  FAKE_STEPS=1 /usr/bin/script -q /dev/null "$runner/run.sh" walk --bundle-id x --udid $A < /dev/null 2> "$work/err" | tr -d '\r' > "$work/out"
  return ${PIPESTATUS[0]}
}

walk_on() { # starts a long walk of simulator A with the command in front of it, and waits for VoiceOver
  echo 0 > "$FAKE/voiceover-$A"
  FAKE_STEPS=300 "$@" "$runner/run.sh" walk --bundle-id com.example.app --udid $A > "$work/out" 2> "$work/err" &
  pid=$!
  if ! wait_for voiceover $A 1; then
    echo "FAIL  the walk did not start: $(cat "$work/err")"
    exit 1
  fi
}

wait_for() {
  local try
  for ((try = 0; try < 100; try++)); do
    "$@" && return
    sleep 0.05
  done
  return 1
}

voiceover() { [[ $(cat "$FAKE/voiceover-$1") == "$2" ]]; }
free() { lockf -s -k -t 0 "$FAKE/talkover-$A.lock" true; }
builds() { [[ $(grep -c build "$FAKE/builds" 2> /dev/null) == "$1" ]]; }
said() { grep -q -F -- "$1" "$work/err"; }
printed() { cmp -s "$work/out" "$FAKE/said-$A"; } # stdout is what the runner wrote, byte for byte
own_group=(/usr/bin/perl -e 'setpgrp; exec @ARGV') # for a signal to the whole group, like Ctrl-C

echo "# Refusals"
refused() { # the words to expect, then the arguments
  "$runner/run.sh" "${@:2}" > "$work/out" 2> "$work/err"
  [[ $? == 1 && ! -s $work/out ]] && said "$1"
  check "refused: run.sh ${*:2}"
}
unready() { # the same, with exit 2: this Mac or the simulator is not ready
  "$runner/run.sh" "${@:2}" > "$work/out" 2> "$work/err"
  [[ $? == 2 && ! -s $work/out ]] && said "$1"
  check "not ready, exit 2: ${FAKE_MODE:+$FAKE_MODE, }run.sh ${*:2}"
}
refused "Usage:"
refused "Usage:" run
refused "--bundle-id needs a value" walk --udid $A --bundle-id
refused "--udid needs a value" walk --udid --bundle-id x
refused "Unknown option: --kinds" walk --udid $A --bundle-id x --kinds contrast
refused "Unknown option: --max-moves" audit --udid $A --bundle-id x --max-moves 2
refused 'Unknown kind: "nonsense"' audit --udid $A --bundle-id x --kinds contrast,nonsense
refused 'Unknown kind: ""' audit --udid $A --bundle-id x --kinds contrast,
for number in 0 -3 1.5 two; do
  refused "--max-moves has to be a whole number" walk --udid $A --bundle-id x --max-moves $number
done
refused "--max-steps has to be a whole number from 1, not two." walk --udid $A --bundle-id x --max-steps two
refused "Give --max-steps or --max-moves, not both" walk --udid $A --bundle-id x --max-steps 3 --max-moves 3
for number in 11 10.5 -1 .5 1e1 two; do
  refused "--pause has to be a number of seconds from 0 to 10, not $number." walk --udid $A --bundle-id x --pause $number
done
refused "Unknown option: --out" turn --udid $A --orientation portrait --out x
refused "The file for the lines cannot be made: /nonexistent/x" walk --udid $A --bundle-id x --out /nonexistent/x
refused "The file for the lines cannot be made: /nonexistent/x" walk --udid $A --bundle-id x --text --out /nonexistent/x
refused "Unknown option: --text" tree --udid $A --bundle-id x --text
refused "Usage:" turn --udid $A
refused "--orientation has to be portrait or landscape, not upside-down" turn --udid $A --orientation upside-down
refused "not the UDID of a simulator" walk --udid booted --bundle-id x
FAKE_MODE=none-booted unready "No simulator with iOS 27.2 or later is booted." walk --bundle-id x
FAKE_MODE=two-booted unready "Give --udid: 2 simulators with iOS 27.2 or later are booted: $A (iOS 27.2), $B (iOS 27.2)." walk --bundle-id x
FAKE_MODE=home unready "No app is in front on the simulator. Open your app on the right screen, or give --bundle-id." walk
FAKE_MODE=two-in-front unready "Give --bundle-id: 2 apps are in front: com.example.app, com.example.behind." walk
unready "not booted or does not exist" walk --udid $D --bundle-id x
unready "$C has iOS 27.0" walk --udid $C --bundle-id x
for found in 27.1 26.5; do
  echo $found > "$FAKE/xcode"
  unready "needs Xcode 27.2 or later. xcodebuild -version says: Xcode $found" walk --udid $A --bundle-id x
  echo 27.2 > "$FAKE/xcode"
  echo $found > "$FAKE/ios"
  unready "needs a simulator with iOS 27.2 or later. $A has iOS $found." walk --udid $A --bundle-id x
  echo 27.2 > "$FAKE/ios"
done
said "On 27.0 VoiceOver breaks after it was turned off and on, which every walk does; 27.1 was never tried."
check "a refusal of a version says why"
for asked in "$runner/run.sh help" "$runner/run.sh -h" "talkover --help"; do
  me=${asked% *} diff="/bin/talkover diff --help$"
  [[ $me != talkover ]] || diff=": talkover diff --help$"
  $asked > "$work/out" 2> "$work/err"
  [[ $? == 0 && ! -s $work/err && $(grep -c "^  $me [a-z]" "$work/out") == 3 &&
    $(grep -c -E '^  (0|1|2|128\+n) ' "$work/out") == 4 ]] && grep -q "^Usage: $me walk" "$work/out" &&
    grep -q -F -- '"$TMPDIR/walk"' "$work/out" && grep -q "$diff" "$work/out" &&
    [[ $me != talkover || $(grep -c -E 'run\.sh|bin/' "$work/out") == 0 ]]
  check "${asked##*/}: the usage, three examples, where diff is and the exit codes on stdout, exit 0"
done
refused "run.sh --help gives examples and the exit codes"
rm -f "$work/asked"
for me in "$runner/run.sh" talkover; do
  $me help > "$work/help"
  for asked in "walk --help" "walk --udid $A --text -h" "audit -h" "tree --help" "turn --help" "doctor -h"; do
    $me $asked > "$work/out" 2> "$work/err" && [[ ! -s $work/err && ! -e $work/asked ]] && cmp -s "$work/out" "$work/help"
    check "${me##*/} $asked: the same help, exit 0, and simctl is not asked"
  done
done
refused "--out needs a value" walk --out --help
talkover walk --hlep > "$work/out" 2> "$work/err"
[[ $? == 1 && ! -s $work/out ]] && said "Unknown option: --hlep" && said "Usage: talkover walk" && ! said run.sh
check "a wrong option through bin/talkover: the usage says talkover"
[[ $("$repo/bin/talkover" --version) == "$(jq -r .version "$repo/package.json")" ]]
check "--version: the version of the release"
[[ ! -s $FAKE/pids ]]
check "a refusal builds and starts nothing"

echo "# A walk, and when it builds"
cd /
walk $A && printed && said "Building"
check "first walk, from another folder: builds, stdout byte for byte, exit 0"
log=$(sed -n 's/^Output of xcodebuild: //p' "$work/err")
grep -q "fake xcodebuild build-for-testing" "$log" && grep -q "fake xcodebuild test-without-building" "$log"
check "the log on stderr holds the output of the build and of the walk"
[[ $(ls "${log%/*}") == xcodebuild.log && $(cat "$FAKE/methods") == testWalk ]]
check "only the log stays, and nothing turned VoiceOver off a second time"
walk $A && printed && builds 1 && ! said "Building" && said "Output of xcodebuild: "
check "second walk: no build, the log named all the same, also after the folders that xcodebuild makes in the project, and no lock held"

expected="TALKOVER_BUNDLE_ID=com.example.app
TALKOVER_KINDS=contrast,elementDetection,hitRegion,sufficientElementDescription,dynamicType,textClipped,trait
TALKOVER_MAX_MOVES=200
TALKOVER_MAX_REPEATS=5
TALKOVER_MAX_SILENT=3
TALKOVER_ORIENTATION=
TALKOVER_OUTPUT=run/out.jsonl
TALKOVER_PAUSE=0
TALKOVER_PICTURES=
TALKOVER_PID=n
TALKOVER_STOP=run/stop
TALKOVER_XCODE=27.2"
parameters() { sed -E -e 's/(PID=)[0-9]+$/\1n/' -e 's|=/.*/run\.[^/]*|=run|' "$FAKE/parameters"; }
TEST_RUNNER_TALKOVER_MAX_MOVES=7 walk "$(tr A-F a-f <<< $A)" --max-repeats 5 && [[ $(parameters) == "$expected" ]]
check "the runner gets every parameter, none from the caller's environment; a UDID in small letters"
(cd "$work" && walk $A --pictures shots) && [[ -d $work/shots ]] && parameters | grep -qx "TALKOVER_PICTURES=$(cd "$work" && pwd -P)/shots"
check "--pictures: a folder relative to the caller, made by run.sh, handed over with its full path"
walk $A --max-steps 7 && printed && parameters | grep -qx TALKOVER_MAX_MOVES=7
check "--max-steps: handed over as the most moves"
"$runner/run.sh" walk --bundle-id com.example.app > "$work/out" 2> "$work/err" && printed &&
  said "No --udid: using $A (iOS 27.2), the one booted simulator with iOS 27.2 or later."
check "a walk without --udid: the one booted simulator with iOS 27.2 or later, named on stderr"
FAKE_MODE=switching "$runner/run.sh" walk > "$work/out" 2> "$work/err" && printed && parameters | grep -qx TALKOVER_BUNDLE_ID=com.example.app &&
  said "No --bundle-id: using com.example.app, the app in front."
check "a walk without --bundle-id: the app in front, also right after another app was, named on stderr"
FAKE_MODE=stays /usr/bin/script -q /dev/null "$runner/run.sh" walk --udid $A < /dev/null 2> "$work/err" | tr -d '\r' > "$work/out"
[[ $(grep -c '[123]\. é é "a"   50% 0*$' "$work/out") == 3 ]] && grep -qxF "The walk ended: VoiceOver did not move on, so it is at the last element or got stuck before it (stayed)." "$work/out" &&
  grep -q "known limit: https://.*/limits/" "$work/out" && ! grep -q '"type"' "$work/out" &&
  [[ $(grep -c "In the same place" "$work/out") == 2 ]] && grep -qx "   In the same place: new (may be cut off)" "$work/out"
check "a walk in a terminal: the words of each stop without control characters, new words in the same place, why it ended, and no JSON"
grep -qx "   In the same place: (icon U+F5F6)(icon U+F0001) é 😀 Button (may be cut off)" "$work/out"
check "a walk in a terminal: the characters of an icon font are written out, an accented letter and an emoji are not"
mv "$work/out" "$work/terminal"
FAKE_MODE=stays walk $A --text && [[ $(wc -l < "$work/out") -eq 8 ]] && grep -qx "4. (no speech)" "$work/out" && ! grep -vxF -f "$work/terminal" "$work/out"
check "--text, into a file: the lines of the list that a terminal gets"
mv "$work/out" "$work/list"
FAKE_MODE=stays walk $A --out "$work/lines.jsonl" --text && cmp -s "$work/out" "$work/list" && cmp -s "$work/lines.jsonl" "$FAKE/said-$A"
check "--text with --out: the list on stdout, the lines in the file byte for byte"
FAKE_MODE=again walk $A --text && grep -qx "4. View (the same again: maybe the same element)" "$work/out" && [[ $(grep -c "the same again" "$work/out") == 1 ]]
check "--text: a stop that can be the one before again says so"
echo old > "$work/lines.jsonl"
(cd "$work" && walk $A --out lines.jsonl) && [[ ! -s $work/out ]] && cmp -s "$work/lines.jsonl" "$FAKE/said-$A" &&
  (cd "$work" && audit $A --out lines.jsonl) && [[ ! -s $work/out ]] && cmp -s "$work/lines.jsonl" "$FAKE/said-$A"
check "--out, relative to the caller: the lines of a walk and an audit go into that file, overwritten, and not to stdout"
(cd "$work" && talkover walk --udid $A --bundle-id x --out -h > "$work/out" 2> "$work/err") && [[ ! -s $work/out ]] && cmp -s "$work/-h" "$FAKE/said-$A"
check "--out -h: a file with that name, and no help"
/usr/bin/script -q /dev/null "$runner/run.sh" walk --udid $A --bundle-id x --out "$work/lines.jsonl" < /dev/null > "$work/out" 2> "$work/err" &&
  ! grep -q "1\. " "$work/out" && cmp -s "$work/lines.jsonl" "$FAKE/said-$A"
check "--out without --text, in a terminal: the lines go into the file and no list comes"
for seconds in 2.5 10; do
  walk $A --pause $seconds && printed && parameters | grep -qx "TALKOVER_PAUSE=$seconds"
  check "--pause $seconds: handed over as it was given, stdout byte for byte"
done
for found in 27.10 28.0; do
  echo $found > "$FAKE/xcode"
  echo $found > "$FAKE/ios"
  walk $A && printed && head -1 "$work/out" | grep -q -F "\"xcode\":\"$found\""
  check "Xcode and iOS $found: a walk, and the start line names Xcode $found"
done
echo 27.2 > "$FAKE/xcode"
echo 27.2 > "$FAKE/ios"

FAKE_MODE=warns walk $A && printed && head -1 "$work/out" | grep -q -F '"xcode":"27.2"'
check "a warning before the versions of Xcode and iOS: a walk"
touch "$runner/TalkOver.xcodeproj/xcuserdata/state"
walk $A && builds 1
check "no build after a change in xcuserdata"
touch "$runner/TalkOver.xcodeproj/project.pbxproj"
FAKE_MODE=build-fails walk $A
[[ $? == 1 && ! -s $work/out ]] && builds 2 && said "VoiceOverTests.swift:3:1: error: no such thing" && said "build failed"
check "a build that fails: its errors on stderr, exit 1"
FAKE_MODE=edit-during-build walk $A && builds 3
check "the walk after a failed build builds again"
walk $A && builds 4
check "the walk after an edit during a build builds again"
echo edit >> "$runner/TalkOverRunner/VoiceOverTests.swift"
FAKE_MODE=slow-build "$runner/run.sh" walk --bundle-id x --udid $A > "$work/out" 2> "$work/err" &
pid=$!
wait_for builds 5
kill $pid
wait $pid 2> /dev/null
[[ $? == 143 ]] && free
check "SIGTERM during the build ends run.sh at once"
walk $A && builds 6
check "the walk after that waits for that build, and builds again"
cache=$(cd "$work" && pwd -P)/cache
(cd "$work" && TALKOVER_BUILD_DIR=cache walk $A) && printed && builds 7 && said "Building the runner first, in $cache." &&
  [[ -e $cache/.built ]] && (cd "$work" && TALKOVER_BUILD_DIR=cache "$runner/run.sh" doctor > "$work/out") &&
  grep -q -F "\"name\":\"runner\",\"ok\":true,\"detail\":\"Built in $cache," "$work/out"
check "TALKOVER_BUILD_DIR, relative to the caller: the walk builds there, and doctor looks there"
in_terminal && ! grep -q "Output of xcodebuild" "$work/out"
check "a walk in a terminal without a build: no line with the log"
touch "$runner/TalkOverRunner/VoiceOverTests.swift"
in_terminal && builds 8 && grep -q "Output of xcodebuild: /" "$work/out"
check "a walk in a terminal that builds: the line with the log"

echo "# Elements that VoiceOver was not on"
in_terminal && ! grep -q "The tree of the app" "$work/out"
check "none in the end line: no word of them in a terminal"
missed() { # the mode, then the end of the sentence
  FAKE_MODE=$1 in_terminal && [[ $(tail -1 "$work/out") == "The tree of the app has elements that VoiceOver was not on: $2" ]]
  check "$1, in a terminal: $2"
}
missed missed-above '1 above the first stop ("Ba ck").'
missed missed-below '3 below the last stop ("Help", "(icon U+F5F6)", "Last").'
missed missed-both '2 above the first stop and 3 below the last stop ("Back", "Top", "Help", and more).'
missed missed-limit '1 below the last stop ("Help").'
FAKE_MODE=missed-error in_terminal
[[ $? == 1 ]] && ! grep -q "The tree of the app" "$work/out" && grep -q "Output of xcodebuild: /" "$work/out"
check "an end with an error: no word of them in a terminal, but the line with the log, exit 1"
FAKE_MODE=missed-both walk $A && printed && grep -q '"notReached"' "$work/out"
check "the end line with them, to a pipe: byte for byte, exit 0"

echo "# A link"
sed -i '' 's/^link_limit=10/link_limit=3/' "$runner/run.sh"
question='Df SpringBoard[70:1] [com.apple.SpringBoard:AlertItems] Received request to activate alertItem: <SBUserNotificationAlert: 0x1a; title: Open in “App”?; source: lsd; pid: 9>'
answer='Df SpringBoard[70:1] [com.apple.SpringBoard:AlertItems] Will deactivate alertItem: <SBUserNotificationAlert: 0x1a; title: Open in “App”?; source: lsd> for reason: Button Pressed'
open_link() { # a walk with --open, after the lines that SpringBoard has logged before it
  printf '%s\n' "$1" > "$FAKE/links"
  rm -f "$FAKE/opened" "$FAKE/shot" "$FAKE/log-reads" "$FAKE/came"
  "$runner/run.sh" walk --udid $A --open "${@:2}" > "$work/out" 2> "$work/err"
}
link="app://a b?x=1&y='2'\"\$(touch $work/ran)\`touch $work/ran\`;é"
open_link "" "$link" && printed && [[ $(cat "$FAKE/opened") == "4"$'\n'"$link" && ! -e $work/ran ]] &&
  parameters | grep -qx TALKOVER_BUNDLE_ID=com.example.app && said "using com.example.app, the app that the link opened." && ! said "stand still" && ! said "Reading"
check "--open: the link as one argument, never as code, and then a walk of the app that it opened"
for before in "$question"$'\n'"$answer" "${question/70:/69:}"; do
  open_link "$before" app://x && printed
  check "--open: a walk after a question that was answered, or that went with a restart: ${before:0:20}"
done
not_opened() { # the words to expect, the lines before it, then the link and options
  open_link "${@:2}"
  [[ $? == 2 && ! -s $work/out ]] && said "$1"
  check "--open, not ready, exit 2: ${FAKE_MODE:-$1}"
}
: > "$FAKE/methods"
FAKE_MODE=asks not_opened 'iOS asks "Open in …?" on the simulator' "" app://x
not_opened 'iOS asks "Open in …?" on the simulator' "$question" app://x
[[ ! -e $FAKE/opened ]]
check "a question that is up already: the link is not sent, which would only add one more"
FAKE_MODE=asks-later not_opened 'A question "Open in …?" came up over the app' "" app://x
FAKE_MODE=no-app not_opened "simctl says: Simulator device failed to open x://y." "" x://y
FAKE_MODE=no-answer not_opened "iOS did not open the link within 3 seconds" "Df SpringBoard[70:1] Received request to open \"com.example.app\" with url" app://x
not_opened "The link opened com.example.app, and not com.example.behind." "" app://x --bundle-id com.example.behind
FAKE_MODE=other-opens not_opened "The link opened com.example.behind, but that app is not in front: com.example.app." "" app://x
[[ ! -s $FAKE/methods ]]
check "and nothing was started for any of them"
FAKE_MODE=moves open_link "" app://x && printed && said "The screen did not stand still within 3 seconds after the link."
check "--open: a screen that never stands still is said, and walked"
for mode in slow-boot slow-boot-late slow-log; do
  FAKE_MODE=$mode open_link "" app://x && printed && ! said "stand still" && { [[ $mode == slow-log ]] || said "Reading the simulator's log for a question"; }
  check "--open: a log that takes long costs the app and the screen none of their time: $mode"
done
FAKE_MODE=slow-boot open_link "" app://x
read -r began _ < "$FAKE/log-reads"
[[ $(grep -c -e "--last boot" "$FAKE/log-reads") == 1 && $(grep -c -e "--start @" "$FAKE/log-reads") -ge 2 ]] &&
  (($(sed -n 's/.*--start @\([0-9]*\).*/\1/p' "$FAKE/log-reads" | sort -n | tail -1) <= began))
check "--open: only the first read goes back to the boot, and the later ones to the moment that one began"
for mode in no-picture one-picture; do
  FAKE_MODE=$mode open_link "" app://x && printed && said "The screen did not stand still within 3 seconds after the link." && ! said md5
  check "--open: the same when nobody could see whether it stood still: $mode"
done
temps=$(ls "$FAKE" | grep -c '^run\.')
for signal in INT TERM HUP; do
  FAKE_MODE=stopped-$signal open_link "" app://x
  [[ $? != 0 && ! -s $work/out && $(ls "$FAKE" | grep -c '^run\.') == "$temps" ]]
  check "SIG$signal while the screen is watched: no walk, and no picture of the app stays behind"
done
refused "--open needs a value" walk --udid $A --open ""
refused "Unknown option: --open" audit --udid $A --open app://x
sed -i '' 's/^link_limit=3/link_limit=10/' "$runner/run.sh"

echo "# The device in TALKOVER_UDID"
export FAKE_MODE=two-booted
TALKOVER_UDID=$A "$runner/run.sh" walk --bundle-id x > "$work/out" 2> "$work/err" && printed && said "No --udid: using $A, from TALKOVER_UDID."
check "a walk without --udid: that one, named on stderr"
TALKOVER_UDID=$D "$runner/run.sh" walk --bundle-id x --udid $A > "$work/out" 2> "$work/err" && printed && ! said TALKOVER_UDID
check "--udid wins"
TALKOVER_UDID="" unready "Give --udid: 2 simulators" walk --bundle-id x
FAKE_MODE="" TALKOVER_UDID=$D unready "not booted or does not exist" walk --bundle-id x
FAKE_MODE="" TALKOVER_UDID=emulator-5000 refused "emulator-5000, from TALKOVER_UDID, is not the UDID of a simulator" tree --bundle-id x
FAKE_MODE=""
TALKOVER_UDID=$A "$runner/run.sh" doctor 2> "$work/err" | grep -q -F "\"name\":\"simulator\",\"ok\":true,\"detail\":\"$A is booted"
check "doctor checks that one"

echo "# Every way out"
for signal in INT TERM HUP; do
  walk_on env
  kill -$signal $pid
  wait $pid
  [[ $? == 1 ]] && voiceover $A 0 && free && printed && said "Turning VoiceOver off" && said "stopped"
  check "SIG$signal during the walk: exit 1, VoiceOver off, lock free, end line printed"
done

export FAKE_MODE=slow-off
walk_on "${own_group[@]}"
for signal in INT INT TERM HUP INT; do
  kill -$signal -- -$pid
  sleep 0.2
done
wait $pid
[[ $? == 1 && $(grep -c Stopping "$work/err") == 1 ]] && voiceover $A 0 && free && printed
check "five signals to the whole process group: the same, with one message"

walk_on env
kill -9 $pid
wait $pid 2> /dev/null
walk $A && wait_for free && printed && voiceover $A 0
check "kill -9 of run.sh: a new run waits until VoiceOver is off, then runs"
export FAKE_MODE=""

walk_on "${own_group[@]}"
[[ $(ps -o ppid= -p "$(tail -1 "$FAKE/pids")") -eq 1 ]]
check "xcodebuild is not a descendant of run.sh"
kill -9 -- -$pid
wait $pid 2> /dev/null
wait_for voiceover $A 0 && wait_for free
check "kill -9 of the whole process group: VoiceOver off, lock free"

walk_on /bin/bash -c '"$@"; true' caller
kill -9 $pid
wait $pid 2> /dev/null
wait_for voiceover $A 0 && wait_for free && printed
check "kill -9 of the caller: VoiceOver off, run.sh gone"

FAKE_STEPS=300 "$runner/run.sh" walk --bundle-id x --udid $A 2> "$work/err" | head -1 > "$work/out"
[[ ${PIPESTATUS[0]} == 1 && $(wc -l < "$work/out") -eq 1 ]] && voiceover $A 0 && free
check "run.sh | head -1: one line, VoiceOver off"
FAKE_STEPS=300 "$runner/run.sh" walk --bundle-id x --udid $A --text --out "$work/lines.jsonl" 2> "$work/err" | head -1 > "$work/out"
[[ ${PIPESTATUS[0]} == 1 && $(wc -l < "$work/out") -eq 1 ]] && voiceover $A 0 && free && cmp -s "$work/lines.jsonl" "$FAKE/said-$A" &&
  tail -1 "$work/lines.jsonl" | grep -q '"stopped"' && ! said "jq:"
check "the same with --text and --out: the file has every line, also the end"

echo "# More than one run"
walk_on env
"$runner/run.sh" walk --bundle-id x --udid $A > "$work/out2" 2> "$work/err2"
[[ $? == 1 && ! -s $work/out2 ]] && grep -q "already up" "$work/err2" && voiceover $A 1 && kill -0 $pid
check "a second run on the same simulator is refused after 5 seconds, and the first goes on"
FAKE_STEPS=5 "$runner/run.sh" walk --bundle-id x --udid $B > "$work/out2" 2> "$work/err2"
[[ $? == 0 ]] && cmp -s "$work/out2" "$FAKE/said-$B" && voiceover $B 0 && voiceover $A 1
check "a run on another simulator goes on next to it"
kill $pid
wait $pid
printed && voiceover $A 0
check "and the first still prints only its own lines"
lockf -k "$FAKE/talkover-$A.lock" sleep 1 &
held() { ! free; }
wait_for held && walk $A && printed
check "a run waits for a lock that another tool holds for a moment"

echo "# A runner that fails"
: > "$FAKE/methods"
FAKE_MODE=crash walk $A
[[ $? == 1 && $(tail -1 "$FAKE/methods") == testTurnOff ]] && printed && voiceover $A 0 && said "ended early"
check "a crash with VoiceOver on: testTurnOff turns it off, exit 1"
: > "$FAKE/methods"
FAKE_MODE=crash-on-stop FAKE_STEPS=300 "$runner/run.sh" walk --bundle-id x --udid $A 2>&1 | head -1 > /dev/null
[[ $(tail -1 "$FAKE/methods") == testTurnOff ]] && voiceover $A 0
check "the same when nobody reads stdout and stderr any more"
FAKE_MODE=crash-on-stop walk_on env
echo edit >> "$runner/TalkOverRunner/VoiceOverTests.swift"
FAKE_MODE=build-fails "$runner/run.sh" walk --bundle-id x --udid $B > "$work/out2" 2> "$work/err2"
kill $pid
wait $pid
voiceover $A 0
check "the same when another run has built in the meantime"
walk $A
FAKE_MODE=crash-for-good walk $A
[[ $? == 1 ]] && said "VoiceOver is still on"
check "VoiceOver that stays on: says so, exit 1"
FAKE_MODE=no-end walk $A
[[ $? == 1 ]] && said "ended early"
check "no end line: exit 1"
FAKE_MODE=error walk $A
[[ $? == 1 && $(grep -c "Output of xcodebuild" "$work/err") == 1 ]] && printed && said 'The app "x" is not running.'
check "an end line with an error: its message on stderr, the log named once, exit 1"

FAKE_MODE=error walk $A --text
[[ $? == 1 && $(tail -1 "$work/out") == 'The walk broke off, so this list is not whole: The app "x" is not running.' ]] &&
  { FAKE_MODE=crash walk $A --text; [[ $? == 1 && $(tail -1 "$work/out") == "The walk broke off, so this list is not whole: the runner ended early" ]]; }
check "--text: the list says itself that the walk broke off, with an end line and without"

echo "# An audit"
: > "$FAKE/methods"
audit $A && printed && [[ $(cat "$FAKE/methods") == testAudit ]]
check "an audit: stdout byte for byte, exit 0, and nothing but testAudit was started"
audit $A --kinds trait,contrast,trait && parameters | grep -qx TALKOVER_KINDS=trait,contrast
check "the runner gets the kinds as they were asked for, each one once"
FAKE_MODE=incomplete audit $A && printed && said "The audit is incomplete."
check "an audit of which a kind failed: says so on stderr, exit 0"
: > "$work/out" # or the wait below may see the lines of the audit before this one
FAKE_STEPS=300 "$runner/run.sh" audit --bundle-id x --udid $A > "$work/out" 2> "$work/err" &
pid=$!
wait_for grep -q issue "$work/out"
kill -INT $pid
wait $pid
[[ $? == 1 ]] && free && printed && said "The audit ended with an error: stopped" && ! said "Turning VoiceOver off"
check "SIGINT during an audit: exit 1, lock free, end line printed, and no word of VoiceOver"

echo "# A tree dump"
: > "$FAKE/methods"
"$runner/run.sh" tree --bundle-id com.example.app --udid $A > "$work/out" 2> "$work/err" && printed &&
  [[ $(cat "$FAKE/methods") == testTree ]]
check "a tree dump: stdout byte for byte, exit 0, and nothing but testTree was started"

echo "# A turn"
: > "$FAKE/methods"
"$runner/run.sh" turn --orientation landscape --udid $A > "$work/out" 2> "$work/err" && printed &&
  [[ $(cat "$FAKE/methods") == testTurn ]] && parameters | grep -qx TALKOVER_ORIENTATION=landscape
check "a turn, without an app: stdout byte for byte, exit 0, only testTurn, with the orientation"
: > "$work/out"
FAKE_MODE=late-stop "$runner/run.sh" turn --orientation portrait --udid $A > "$work/out" 2> "$work/err" &
pid=$!
wait_for grep -q start "$work/out"
kill -INT $pid
wait $pid
[[ $? == 1 ]] && free && printed && grep -q '"reason":"done"' "$work/out"
check "a stop that the runner did not see: exit 1, also after an end line with done"

echo "# Doctor"
"$runner/run.sh" doctor > "$work/out" 2> "$work/err" && ! grep -q '"ok":false' "$work/out" &&
  ! grep -qv '^{"type":"[a-z]*","schemaVersion":1,' "$work/out" && grep -q '"name":"lock","ok":true' "$work/out" &&
  [[ $(tail -1 "$work/out") == '{"type":"end","schemaVersion":1,"ok":true,'* ]] && said "checks passed" &&
  grep -q -F "\"name\":\"simulator\",\"ok\":true,\"detail\":\"Booted with iOS 27.2 or later: $A (iOS 27.2).\"" "$work/out"
check "doctor, one booted simulator with iOS 27.2: every check passes, also its lock, schemaVersion 1 on every line, exit 0"
echo 27.10 > "$FAKE/xcode"
echo 27.10 > "$FAKE/ios"
talkover doctor --udid $A > "$work/out" 2> "$work/err" &&
  grep -q -F '"name":"xcode","ok":true,"detail":"Xcode 27.10"' "$work/out" &&
  grep -q -F '"name":"runtime","ok":true,"detail":"Installed: iOS 27.10."' "$work/out" &&
  grep -q -F "\"name\":\"simulator\",\"ok\":true,\"detail\":\"$A is booted, with iOS 27.10.\"" "$work/out"
check "doctor, Xcode and iOS 27.10: the checks of Xcode, the runtime and the simulator name 27.10, exit 0"
echo 27.2 > "$FAKE/ios"
echo 27.0 > "$FAKE/xcode"
before=$(ls -l "$FAKE" "$runner")
talkover doctor --udid $D > "$work/out" 2> "$work/err"
[[ $? == 2 && $(ls -l "$FAKE" "$runner") == "$before" ]] && grep -q '"name":"xcode","ok":false,.*"fix":' "$work/out" &&
  [[ $(tail -1 "$work/out") == *'"failed":["xcode","simulator"]}' ]] && said "2 of"
check "doctor through a symlink to bin/talkover, Xcode 27.0, a simulator not booted: the fixes, nothing changed, exit 2"
echo 27.2 > "$FAKE/xcode"
/usr/bin/script -q /dev/null "$runner/run.sh" doctor --udid $D < /dev/null > "$work/out" 2>&1
[[ $? == 2 ]] && tr -d '\r' < "$work/out" > "$work/words" && grep -qx "ok  xcode: Xcode 27.2" "$work/words" &&
  grep -q "^simulator: Simulator $D is not booted" "$work/words" && grep -q "^  Boot a simulator" "$work/words" &&
  grep -q "checks failed: simulator" "$work/words" && ! grep -q '"type"' "$work/words"
check "doctor in a terminal: a list of what passed, what failed with its fix, and no JSON, exit 2"
touch "$runner/TalkOverRunner/VoiceOverTests.swift"
"$runner/run.sh" doctor > "$work/out" 2> "$work/err"
grep -q -F '"name":"runner","ok":true,"detail":"Not built for these sources' "$work/out" && ! said "find:"
check "doctor from another folder, after a source of the built runner changed: not built, and no error of find"

echo "# install.sh, and where an install builds"
home=$work/home
installer() { # the version
  HOME=$home TALKOVER_DOWNLOAD=file://$work/release bash "$repo/install.sh" --version "$1" > "$work/out" 2> "$work/err"
}
temps=$(ls "$FAKE" | grep -c '^run\.')
installer v9.9.8
[[ $? == 1 && ! -e $home && $(ls "$FAKE" | grep -c '^run\.') == "$temps" ]] && said "does not match its sha256"
check "install.sh, a wrong checksum: exit 1, nothing installed, and its temp folder is gone"
installer 9.9.9 && grep -q -F 'export PATH="$HOME/.local/bin:$PATH"' "$work/out" &&
  "$home/.local/bin/talkover" --help | grep -q '^Usage:'
check "install.sh without ~/.local/bin: makes it, links talkover there, says what to add to PATH"
"$home/.local/bin/talkover" walk --udid $A --bundle-id x > "$work/out" 2> "$work/err" && printed &&
  said "Building the runner first, in $FAKE/talkover/" && [[ ! -e $home/.local/share/talkover/9.9.9/ios/build ]]
check "a walk from the install builds in the cache, not in the install"
"$home/.local/bin/talkover" doctor > "$work/out" 2> "$work/err" &&
  grep -q -F "\"name\":\"runner\",\"ok\":true,\"detail\":\"Built in $FAKE/talkover/" "$work/out"
check "doctor from the install looks for the runner where the walk built it"
touch "$home/.local/share/talkover/9.9.9/left-over"
PATH=$home/.local/bin:$PATH installer v9.9.9 && [[ ! -e $home/.local/share/talkover/9.9.9/left-over ]] &&
  ! grep -q PATH "$work/out"
check "install.sh a second time: replaces the first, and no word of PATH when ~/.local/bin is on it"

echo "# A diff"
walk=$repo/examples/settings/lines.jsonl
jq -c 'if .index == 3 then .utterance = "General settings Button" else . end' "$walk" > "$work/changed.jsonl"
jq -c 'select(.index != 5) | if .index > 5 then .index -= 1 elif .type == "end" then .steps -= 1 else . end' "$walk" \
  > "$work/without-5.jsonl"
jq -c 'if .index == 3 then .ring.x += 2 elif .index == 4 then .ring.y -= 2.01 else . end' "$walk" > "$work/ring.jsonl"
printf '{"type":"start"\n' > "$work/bad.jsonl"
diffed() { # the exit code and the file in tests/diff with the lines to expect, then the arguments
  talkover diff "${@:3}" > "$work/out" 2> "$work/err"
  [[ $? == "$1" && ! -s $work/err ]] && cmp -s "$work/out" "$repo/tests/diff/$2"
}
diffed 0 same.jsonl "$walk" "$walk"
check "diff of a walk with itself, through a symlink to bin/talkover: same, exit 0"
diffed 1 changed.jsonl "$walk" "$work/changed.jsonl"
check "diff, one text changed: one changed line, exit 1"
diffed 1 removed.jsonl "$walk" "$work/without-5.jsonl"
check "diff, stop 5 gone: one removed line, the 12 others the same, exit 1"
diffed 1 added.jsonl "$work/without-5.jsonl" "$walk"
check "diff, stop 5 back: one added line, exit 1"
diffed 0 same.jsonl "$walk" "$work/ring.jsonl" && diffed 1 ring.jsonl --ring "$walk" "$work/ring.jsonl"
check "diff, rings 2 and 2.01 points off: the same; with --ring, only the second changed"
jq -c 'if .index == 3 then .moved = null else . end' "$walk" > "$work/moved.jsonl"
diffed 0 same.jsonl --words "$walk" "$work/moved.jsonl" && ! talkover diff "$walk" "$work/moved.jsonl" > /dev/null
check "diff, only moved differs: different; with --words, the same"
jq -c 'if .index == 3 then .utterance = "a\u2028b\u2029c" else . end' "$walk" > "$work/separators.jsonl"
talkover diff "$walk" "$work/separators.jsonl" | grep -q -F '"a\u2028b\u2029c"'
check "diff, a text with line separators: escaped, as in a walk"
for file in "$work/bad.jsonl" /dev/null "$work/missing.jsonl"; do
  talkover diff "$walk" "$file" > "$work/out" 2> "$work/err"
  [[ $? == 2 && ! -s $work/out ]] && said "$file"
  check "diff with ${file##*/}: exit 2, nothing on stdout, stderr names the file"
done
talkover diff --rings "$walk" "$walk" > "$work/out" 2> "$work/err"
[[ $? == 2 && ! -s $work/out ]] && said "Unknown option: --rings"
check "diff with a wrong option: exit 2"
talkover diff --help > "$work/out" 2> "$work/err" && [[ ! -s $work/err && $(grep -c -E '^  [012]  ' "$work/out") == 3 ]]
check "diff --help: the usage, an example and the exit codes on stdout, exit 0"

exit $failed
