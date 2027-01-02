#!/bin/bash
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Checks the runner without a simulator, in about a minute: tests/main.swift and tests/walk/, run.sh as a copy next
# to a dummy project, with fakes of xcodebuild, xcrun, getconf, mktemp and osascript first on PATH, and install.sh
# from a release in a folder. The fake xcodebuild plays the Swift runner as docs/src/content/docs/json-output.md
# describes it.
# The checks are in groups that run side by side, as most of their time is waiting. One of them alone:
# ios/test-run.sh a_web_page. A name that does not exist gives the list.
set -u
cd "$(dirname "$0")" || exit 1
repo=$(cd .. && pwd)
# A $(…) in the name of a check sets $? before `check` can look at it: then it always says ok.
if grep -n -E '(check) "(.*[^\\])?(\$\([^(]|`)' test-run.sh; then
  echo "FAIL  a check has a command in its name"
  exit 1
fi

all=$(mktemp -d) # with a folder for each group, which is its $work
export FAKE="" FAKE_MODE="" FAKE_STEPS=3 # FAKE: where the fakes of a group keep their state
unset TALKOVER_UDID
A=AAAAAAAA-0000-0000-0000-00000000000A # booted, iOS 27.2
B=BBBBBBBB-0000-0000-0000-00000000000B # booted, iOS 27.2
C=CCCCCCCC-0000-0000-0000-00000000000C # booted, iOS 27.0
D=DDDDDDDD-0000-0000-0000-00000000000D # not booted
mkdir "$all/bin"
failed=0 jobs_of=()

cleanup() {
  local pid try
  trap '' INT TERM HUP
  for pid in $(jobs -rp); do kill -9 -- "-$pid"; done 2> /dev/null
  wait 2> /dev/null # or bash prints a line for each
  # What a walk starts has a process group of its own, and this folder in its command line.
  for try in {1..50}; do
    LC_ALL=C pgrep -f "${all##*/}/" > "$all/left" || break
    while read -r pid; do kill -9 -- "-$pid"; kill -9 "$pid"; done < "$all/left" 2> /dev/null
    sleep 0.1
  done
  rm -rf "${all:?}"
}
trap cleanup EXIT
trap '(($? != 127)) || failed=1' ERR # a command that does not exist, out here; the last loop finds those in the groups
trap 'exit 1' INT TERM HUP

cat > "$all/bin/getconf" << 'END'
#!/bin/bash
echo "$FAKE" # the folder for the locks
END

cat > "$all/bin/mktemp" << 'END'
#!/bin/bash
exec /usr/bin/mktemp -d "$FAKE/run.XXXXXX"
END

cat > "$all/bin/xcrun" << 'END'
#!/bin/bash
echo "$*" >> "${FAKE%/*}/asked" # not in $FAKE, which doctor must leave as it was
[[ $FAKE_MODE != warns ]] || echo "warning: something odd" >&2
case "$2 $3${4:+ $4}" in
  "getenv C"*) echo 27.0 ;;
  "getenv D"*) echo "Unable to lookup in current state: Shutdown" >&2; exit 149 ;;
  "getenv "*) cat "$FAKE/ios" ;;
  "listapps "*) echo '{"com.example.app": {}, "com.example.behind": {}, "com.apple.mobilesafari": {}}' ;;
  "get_app_container "*) echo "$FAKE/Safari.app" ;;
  "terminate "*) echo "$4" >> "$FAKE/terminated" ;;
  "spawn "*" defaults") # VoiceOver, and the Caption Panel with every change of it; no file: defaults read fails
    file=$FAKE/voiceover-$3
    [[ $7 != VoiceOverCaptionPanelEnabled ]] || file=$FAKE/captions-$3
    [[ $5 == read ]] || echo "$5${9:+ $9}" >> "$FAKE/captions-said"
    [[ $FAKE_MODE != "stopped-panel-$5" || $file != *captions* ]] || { kill -INT -- "-$(ps -o pgid= -p $$ | tr -d ' ')"; sleep 0.3; }
    case $5 in
      read)
        [[ $FAKE_MODE != broken-read || $file != *captions* ]] || exit 142
        cat "$file" ;;
      write) [[ $FAKE_MODE != no-captions ]] && { [[ $9 == true ]] && echo 1 || echo 0; } > "$file" ;;
      delete) rm "$file" ;;
    esac ;;
  "spawn "*" launchctl") # the app, a service that simctl does not list, an app behind, and one that ended
    [[ $5 != stop ]] || { echo "$6" >> "$FAKE/captions-said"; [[ $FAKE_MODE != no-drawing ]]; exit; }
    printf '70\t0\tcom.apple.SpringBoard\n'
    [[ -z ${FAKE_OLD-} || -e $FAKE/terminated ]] || printf '%s\t0\tUIKitApplication:com.apple.mobilesafari[6568][rb-legacy]\n' "$FAKE_OLD"
    app=com.example.app
    [[ ! -e $FAKE/safari ]] || app=com.apple.mobilesafari
    printf '%s\t0\tUIKitApplication:%s[6568][rb-legacy]\n' 47 $app 47 com.example.service 4 com.example.behind - com.example.ended ;;
  "spawn "*" log")
    if [[ $5 == stream ]]; then # lives on when nobody ends it, as the real one
      echo "$*" > "$FAKE/stream"
      exec /bin/bash -c 'while :; do sleep 1; done' "$FAKE $*"
    elif [[ $* == *com.apple.WebKit* ]]; then # one more line of the page at each read, and then again all of them
      count=$(cat "$FAKE/page-reads" 2> /dev/null || echo 0)
      echo $((count + 1)) > "$FAKE/page-reads"
      head -n $(((count + 1) * ${FAKE_PAGE_STEP:-99})) "$FAKE/page"
      if [[ -e $FAKE/shot && -n ${FAKE_LATER-} ]]; then # and these, one by one, when the screen has been looked at
        echo >> "$FAKE/later-reads"
        head -n "$(wc -l < "$FAKE/later-reads")" <<< "$FAKE_LATER"
      fi
      exit
    fi
    echo "$(date +%s) $*" >> "$FAKE/log-reads"
    case $FAKE_MODE in
      slow-boot*) [[ $* != *"--last boot"* ]] || sleep 3.1 ;; # as after days without a restart
      slow-log) [[ ! -e $FAKE/opened ]] || sleep 3.1 ;;
    esac
    [[ $* != *"--last boot"* ]] || cat "$FAKE/links-before" 2> /dev/null # --start leaves older lines out
    cat "$FAKE/links" 2> /dev/null ;;
  "openurl "*) # SpringBoard's log, with the process number of the simulator's start that is up now
    [[ $FAKE_MODE != no-app ]] || { printf '%s\n' "Simulator device failed to open $4." "Invalid URL: ${4//#/%23}" >&2; exit 115; }
    printf '%s\n' "$#" "$4" > "$FAKE/opened"
    now=$(date) question='[com.apple.SpringBoard:AlertItems] Received request to activate alertItem: <SBUserNotificationAlert: 0x1b; title: Openen met App?; source: lsd; pid: 9>'
    case $FAKE_MODE in
      asks) echo "$now Df SpringBoard[70:1] $question" >> "$FAKE/links" ;;
      no-answer) ;;
      quiet-page) touch "$FAKE/safari" ;; # Safari opens it, and the log does not say so
      page) touch "$FAKE/safari"; echo "$now $RANDOM Df SpringBoard[70:1] Received request to open \"com.apple.mobilesafari\" with url \"x:<private>\" from lsd:9 on behalf of CoreSimulatorBr:7." >> "$FAKE/links" ;;
      other-opens) echo "$now Df SpringBoard[70:1] Received request to open \"com.example.behind\" with url \"x:<private>\" from lsd:9 on behalf of CoreSimulatorBr:7." >> "$FAKE/links" ;;
      *) echo "$now $RANDOM Df SpringBoard[70:1] Received request to open \"com.example.app\" with url \"x:<private>\" from lsd:9 on behalf of CoreSimulatorBr:7." >> "$FAKE/links" ;;
    esac ;;
  "io "*" screenshot")
    [[ $FAKE_MODE != forgets ]] || : > "$FAKE/links"
    [[ $FAKE_MODE != no-picture ]] || exit 1
    [[ $FAKE_MODE != asks-later ]] || echo 'Df SpringBoard[70:1] Received request to activate alertItem: <SBUserNotificationAlert: 0x2c; title: Open in “B”?; source: lsd; pid: 9>' >> "$FAKE/links"
    [[ $FAKE_MODE != stopped-* ]] || kill -${FAKE_MODE#stopped-} "$PPID"
    [[ $FAKE_MODE != one-picture || ! -e $FAKE/shot ]] || exit 1
    touch "$FAKE/shot"
    [[ $FAKE_MODE == moves ]] && echo $RANDOM > "$5" || echo still > "$5" ;;
  "list runtimes") echo "iOS $(cat "$FAKE/ios") (27.2 - 24B8117) - com.apple.CoreSimulator.SimRuntime.iOS-27-2" ;;
  "list devices"*)
    printf '%s\n' "== Devices ==" "-- iOS 27.0 --" "    iPhone (CCCCCCCC-0000-0000-0000-00000000000C) (Booted) " "-- iOS $(cat "$FAKE/ios") --"
    [[ $FAKE_MODE == none-booted ]] || echo "    iPhone (AAAAAAAA-0000-0000-0000-00000000000A) (Booted) "
    [[ $FAKE_MODE != two-booted ]] || echo "    iPhone (BBBBBBBB-0000-0000-0000-00000000000B) (Booted) " ;;
esac
END

cat > "$all/bin/ps" << 'END'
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

cat > "$all/bin/nc" << 'END'
#!/bin/bash
echo "$*" > "$FAKE/nc"
[[ ${FAKE_NC:-0} != real ]] || exec /usr/bin/nc "$@"
exit "${FAKE_NC:-0}"
END

cat > "$all/bin/osascript" << 'END'
#!/bin/bash
echo false # the Mac's sound is not muted
END

cat > "$all/bin/xcodebuild" << 'END'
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
  (exec -a "$FAKE/service" sleep 60) > /dev/null 2>&1 & # a service that a build leaves behind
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
if [[ -n ${FAKE_LINES-} ]]; then # a walk of these lines, in more than one batch
  while IFS= read -r line; do say "$line"; sleep 0.05; done < "$FAKE_LINES"
  exit
fi
cp "$FAKE/captions-$udid" "$FAKE/captions-during" 2> /dev/null
say "{\"type\":\"start\",\"schemaVersion\":1,\"runner\":\"0.3.1\",\"xcode\":\"$TALKOVER_XCODE\",\"ios\":\"27.2\"}"
if [[ $method == testTurn ]]; then
  while [[ $FAKE_MODE == late-stop && ! -e $TALKOVER_STOP ]]; do sleep 0.05; done
  say "{\"type\":\"end\",\"schemaVersion\":1,\"reason\":\"done\",\"orientation\":\"$TALKOVER_ORIENTATION\"}"
  exit
fi
sleep "${FAKE_FIRST:-0}" # the way to the first element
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
  [[ $TALKOVER_BUNDLE_ID != com.apple.mobilesafari ]] || end='"reason":"page-end"'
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
  [[ $FAKE_MODE != crash && $FAKE_MODE != crash-for-good ]] || exit 65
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
[[ $FAKE_MODE != no-log ]] || touch "$TALKOVER_VOICE_LOG.lost"
echo 0 > "$FAKE/voiceover-$udid"
[[ $FAKE_MODE == no-end ]] || say "{\"type\":\"end\",\"schemaVersion\":1,$end,\"$count\":$((step - 1))}"
END

chmod +x "$all"/bin/*

alone() { # a group, with its own fakes and its own copy of the runner
  trap - EXIT INT TERM HUP
  set +m
  work=$all/$1 runner=$all/$1/runner
  export FAKE=$work/fake PATH=$work/bin:$all/bin:$PATH
  mkdir -p "$work/bin" "$FAKE" "$runner/TalkOver.xcodeproj/"{xcuserdata,xcshareddata} "$runner/TalkOverRunner"
  cp "$repo/ios/run.sh" "$runner/"
  mkdir -p "$work/checkout/bin" && cp "$repo/bin/talkover" "$work/checkout/bin/" && cp -R "$repo/lib" "$work/checkout/" &&
    ln -s "$runner" "$work/checkout/ios"
  ln -s "$work/checkout/bin/talkover" "$work/bin/talkover" # as an installed command
  echo project > "$runner/TalkOver.xcodeproj/project.pbxproj"
  echo source > "$runner/TalkOverRunner/VoiceOverTests.swift"
  mkdir "$work/.git" # the runner is in a clone, which builds in its own ios/build
  echo 27.2 > "$FAKE/xcode"
  echo 27.2 > "$FAKE/ios" # of A and B, and of the runtime
  touch "$FAKE/pids" "$work/err"
  mkdir "$FAKE/Safari.app" && plutil -create xml1 "$FAKE/Safari.app/Info.plist" &&
    plutil -insert CFBundleShortVersionString -string 27.9 "$FAKE/Safari.app/Info.plist"
  cd / || exit 1
  "$1"
  exit $failed
}
whole() { touch "$work/whole"; } # the last line of every group: without it the group ended too early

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
  FAKE_STEPS=300 "$@" "$runner/run.sh" walk --bundle-id com.example.app --udid $A ${with-} > "$work/out" 2> "$work/err" &
  pid=$!
  if ! wait_for voiceover $A 1; then
    echo "FAIL  the walk did not start: $(cat "$work/err")"
    exit 1
  fi
}

wait_for() {
  local end=$((SECONDS + 30)) # for a busy Mac
  until "$@"; do
    ((SECONDS < end)) || return 1
    sleep 0.05
  done
}

built() { walk $A; } # so that the walks after it do not build
voiceover() { [[ $(cat "$FAKE/voiceover-$1") == "$2" ]]; }
free() { lockf -s -k -t "${1:-1}" "$FAKE/talkover-$A.lock" true; } # on a busy Mac a process that ends can hold it a moment longer
builds() { [[ $(grep -c build "$FAKE/builds" 2> /dev/null) == "$1" ]]; }
said() { grep -q -F -- "$1" "$work/err"; }
printed() { cmp -s "$work/out" "$FAKE/said-$A"; } # stdout is what the runner wrote, byte for byte
own_group=(/usr/bin/perl -e 'setpgrp; exec @ARGV') # for a signal to the whole group, like Ctrl-C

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

parameters() { sed -E -e 's/(PID=)[0-9]+$/\1n/' -e 's|=/.*/run\.[^/]*|=run|' "$FAKE/parameters"; }

the_swift_parts() {
  cd "$repo/ios" || exit 1
  mkdir "$work/tmp" && export TMPDIR=$work/tmp # so that what the compiler leaves and starts is found at the end
  /usr/bin/xcrun --sdk macosx swiftc -O -swift-version 6 TalkOverRunner/{JSONLines,NotReached,Page,Ring,Standstill,VoiceLog}.swift tests/{Clock,main}.swift \
    -o "$work/checks" && "$work/checks" || failed=1
  whole
}

over_the_page() { # whole walks of the real Walk.swift, with a stand-in for XCTest; the scenes side by side
  local file scene started=()
  mkdir "$work/tmp" "$work/walk" && export TMPDIR=$work/tmp
  for file in JSONLines NotReached Page Ring Run Screen Standstill Tree VoiceLog Walk; do
    sed 's/^import XCTest$/import Foundation/' "$repo/ios/TalkOverRunner/$file.swift" > "$work/walk/$file.swift"
  done
  cp "$repo/ios/tests/Clock.swift" "$repo/ios/tests/walk/"*.swift "$work/walk/"
  if /usr/bin/xcrun --sdk macosx swiftc -swift-version 6 "$work/walk/"*.swift -o "$work/scene"; then
    for scene in alert limit late_tree first_tree huge anew late never in_an_app one_place same first back fits old slow; do
      "$work/scene" $scene > "$work/$scene.log" 2>&1 &
      started+=("$!:$scene")
    done
    for scene in "${started[@]}"; do
      wait "${scene%%:*}"
      (($? == 0)) || failed=1
      cat "$work/${scene#*:}.log"
    done
  else
    echo "FAIL  the walk does not build"
    failed=1
  fi
  whole
}

refusals() {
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
  refused "Unknown option: --captions" audit --udid $A --bundle-id x --captions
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
    [[ $? == 0 && ! -s $work/err && $(grep -c "^  $me [a-z]" "$work/out") == 4 &&
      $(grep -c -E '^  (0|1|2|128\+n) ' "$work/out") == 4 ]] && grep -q "^Usage: $me walk" "$work/out" &&
      grep -q -F -- '"$TMPDIR/walk"' "$work/out" && grep -q "$diff" "$work/out" &&
      [[ $me != talkover || $(grep -c -E 'run\.sh|bin/' "$work/out") == 0 ]]
    check "${asked##*/}: the usage, four examples, where diff is and the exit codes on stdout, exit 0"
  done
  refused "run.sh --help gives examples and the exit codes"
  rm -f "$work/asked"
  for me in "$runner/run.sh" talkover; do
    $me help > "$work/help"
    for asked in "walk --help" "walk --udid $A --text -h" "walk --captions --help" "audit -h" "tree --help" "turn --help" "doctor -h"; do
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
  whole
}

a_walk() {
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

  expected="TALKOVER_BROWSER_VERSION=
TALKOVER_BUNDLE_ID=com.example.app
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
TALKOVER_VOICE_LOG=run/voice.ndjson
TALKOVER_XCODE=27.2"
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
  [[ $(grep -c '[123]\. é é "a"   50% 0*$' "$work/out") == 3 ]] && grep -qxF "The walk is done: VoiceOver went no further (stayed)." "$work/out" &&
    grep -q "^https://.*/limits/" "$work/out" && ! grep -q '"type"' "$work/out" &&
    [[ $(grep -c "In the same place" "$work/out") == 2 ]] && grep -qx "   In the same place: new (may be cut off)" "$work/out"
  check "a walk in a terminal: the words of each stop without control characters, new words in the same place, why it ended, and no JSON"
  grep -qx "   In the same place: (icon U+F5F6)(icon U+F0001) é 😀 Button (may be cut off)" "$work/out"
  check "a walk in a terminal: the characters of an icon font are written out, an accented letter and an emoji are not"
  mv "$work/out" "$work/terminal"
  FAKE_MODE=stays walk $A --text && [[ $(wc -l < "$work/out") -eq 9 ]] && grep -qx "4. (no speech)" "$work/out" && ! grep -vxF -f "$work/terminal" "$work/out"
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
  whole
}

the_caption_panel() {
  built
  [[ ! -e $FAKE/captions-said ]]
  check "without --captions nobody touches the Caption Panel"
  drawn=com.apple.AccessibilityUIServer
  panel() { # what it was, and what has to happen to it, one on a line
    rm -f "$FAKE"/captions-*
    [[ -z $1 ]] || echo "$1" > "$FAKE/captions-$A"
    walk $A --captions && printed && [[ $(cat "$FAKE/captions-during") == 1 && $(cat "$FAKE/captions-$A" 2> /dev/null) == "$1" &&
      $(cat "$FAKE/captions-said" 2> /dev/null) == "$2" ]]
  }
  panel "" "write true"$'\n'$drawn$'\n'delete$'\n'$drawn
  check "--captions: on for the walk, and its setting gone again where there was none"
  panel 0 "write true"$'\n'$drawn$'\n'"write false"$'\n'$drawn
  check "--captions, where it was off: off again"
  panel 1 ""
  check "--captions, where it was on: it stays on, and nothing is done to it"
  for signal in INT TERM HUP; do
    rm -f "$FAKE"/captions-*
    with=--captions walk_on env
    kill -$signal $pid
    wait $pid
    [[ $? == 1 && $(cat "$FAKE/captions-during") == 1 && ! -e $FAKE/captions-$A ]] && free
    check "--captions, SIG$signal: gone again"
  done
  for mode in crash crash-for-good error; do
    rm -f "$FAKE"/captions-*
    FAKE_MODE=$mode walk $A --captions
    [[ $? == 1 && $(cat "$FAKE/captions-during") == 1 && ! -e $FAKE/captions-$A ]]
    check "--captions, a walk that ends with $mode: gone again"
  done
  for mode in no-captions no-drawing; do
    rm -f "$FAKE"/captions-*
    FAKE_MODE=$mode walk $A --captions && said "The captions could not be turned on." && ! said "turned off" &&
      [[ ! -e $FAKE/captions-$A && $(tail -n 2 "$FAKE/captions-said") == delete$'\n'$drawn ]]
    check "--captions that cannot be turned on ($mode): the walk goes on, and says so, once"
  done
  rm -f "$FAKE"/captions-*
  echo 1 > "$FAKE/captions-$A"
  FAKE_MODE=broken-read walk $A --captions && said "The captions could not be turned on." && [[ $(cat "$FAKE/captions-$A") == 1 && ! -e $FAKE/captions-said ]]
  check "--captions, when the setting of before could not be read: nothing is done to it"
  interrupted() { FAKE_MODE=stopped-panel-$1 FAKE_STEPS=300 "${own_group[@]}" "$runner/run.sh" walk --bundle-id x --udid $A --captions > "$work/out" 2> "$work/err"; }
  echo 1 > "$FAKE/captions-$A"
  interrupted read
  [[ $? == 1 && $(cat "$FAKE/captions-$A") == 1 ]] && said "The walk ended with an error: stopped"
  check "--captions, a Ctrl-C while the setting of before is read: what was on stays on"
  rm -f "$FAKE"/captions-*
  interrupted write
  [[ $? == 1 && $(cat "$FAKE/captions-said") == "write true"$'\n'$drawn$'\n'delete$'\n'$drawn ]] && ! said "The captions could not"
  check "--captions, a Ctrl-C while it is turned on: that runs to its end, and is put back"
  whole
}

elements_not_reached() {
  built
  in_terminal && ! grep -q "The tree of the app" "$work/out"
  check "none in the end line: no word of them in a terminal"
  missed() { # the mode, then the end of the sentence
    FAKE_MODE=$1 in_terminal && grep -qxF "The tree of the app has elements that VoiceOver was not on: $2" "$work/out"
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
  whole
}

stop() { echo "{\"type\":\"$1\",\"schemaVersion\":1,\"index\":1,\"utterance\":\"$2\",\"moved\":$3,\"ring\":$4}"; } # step or stay, its words, moved and ring
ended() { # what the list has to end with after "2. Pay", then the fields of the end line and the lines before it
  printf '%s\n' '{"type":"start","schemaVersion":1}' "${@:3}" "{\"type\":\"end\",\"schemaVersion\":1,$2}" > "$work/play"
  FAKE_LINES=$work/play walk $A --text && [[ $(sed '1,/Pay/d' "$work/out") == "$1" ]]
}
link=https://jeltehomminga.github.io/talkover/limits/#what-voiceover-can-get-wrong
ring='{"x":1,"y":2,"width":3,"height":4}' below=',"notReached":{"before":[],"after":[{"label":"Help"}]}'
sure="The walk is done: VoiceOver is at the last element (stayed)."
open="The walk is done: VoiceOver went no further (stayed).
Compare your screen with the list. After a scroll, a walk can end too early.
$link"
scrolls="On a screen that scrolls, a walk can end before the last element. That is a known limit: $link"
missed="The tree of the app has elements that VoiceOver was not on: 1 below the last stop (\"Help\")."
lower='{"x":1,"y":20,"width":3,"height":4}' # than the other rings, as without a scroll
first=$(stop step Basket false "$ring") pay=$(stop step Pay true "$lower") stay=$(stop stay Pay false "$lower")

how_a_walk_ended() {
  built
  ended "$sure" '"reason":"stayed"' "$first" "$pay" "$stay" "$stay"
  check "stayed, and nothing that says it can be too early: one line"
  ended "$sure" '"reason":"stayed"' "$first" "$(stop step '\"moved\":null' true '{"x":1,"y":10,"width":3,"height":4}')" "$pay" "$stay" "$stay"
  check "the same when only the words of a stop say \"moved\":null"
  ended "$sure" '"reason":"stayed"' "$first" "$(stop step Milk true null)" "$pay" "$stay" "$stay"
  check "the same when a stop between the first and the last one has no ring"
  ended "$open" '"reason":"stayed"' "$first" "$(stop step Milk null "$ring")" "$pay" "$stay" "$stay"
  check "a stop where the screen can have scrolled: it may be too early, with the link"
  ended "$open" '"reason":"stayed"' "$(stop step Basket null "$ring")" "$pay" "$stay" "$stay"
  check "the same when that is the first stop, which did not scroll: the list does not say that it did"
  at() { echo "{\"x\":$1,\"y\":$2,\"width\":$3,\"height\":$4}"; }
  while IFS='|' read -r words how before after; do
    ended "${!how}" '"reason":"stayed"' "$first" "$(stop step Milk true "$(at $before)")" "$(stop step Pay true "$(at $after)")" \
      "$(stop stay Pay false "$(at $after)")" "$(stop stay Pay false "$(at $after)")"
    check "every moved is true, $words: $how"
  done << 'END'
higher up in the list, so it scrolled|open|16 709.33 370 52|16 400 370 52
a little higher, over the place of the one before|open|16 678 370 52|16 629 370 52
in the same place|open|16 354 370 400|16 354 370 400
in the same place, rounded differently|open|16 354 370 400|16 354.67 370 400
a lower one in the same place|open|16 300 370 100|16 330 370 50
at the left, a little higher than the one at the right|open|200 700 100 100|16 650 100 100
at the right, wholly above|open|16 700 100 50|200 400 100 50
below|sure|16 345.33 370 52|16 397.33 370 52
at the left in the same row, after a tall button|sure|300.67 121.67 85.33 48|16 135.33 31 20.33
at the right in the same row, and taller|sure|16 317.33 69.67 20.33|323 313.67 63 28
the next tab, whose edge is rounded differently|sure|160.67 792 80.67 48|241.33 792 80.33 48
END
  ended "$open" '"reason":"stayed"' "$first" "$(stop step Pay true null)" "$(stop stay Pay false null)" "$(stop stay Pay false null)"
  check "the same when the last stop has no ring, so that nobody could look below it"
  ended "$open" '"reason":"stayed"' "$first" "$pay" "$stay" "$(stop stay Pay false null)"
  check "the same when only the last move has none, below which the runner looks"
  ended "$open" '"reason":"stayed"' "$(stop step Basket false null)" "$pay" "$stay" "$stay"
  check "the same when the first stop has no ring, so that nobody could look above it"
  ended "The walk ended, and VoiceOver did not get everywhere (stayed).
$missed
Walk again, unless your app hides them on purpose. What can be the cause:
$link" "\"reason\":\"stayed\"$below" "$first" "$pay" "$stay" "$stay"
  check "elements that VoiceOver was not on: that first, then which, and no word of the last element"
  ended "The walk ended: the same words came again and again, and the screen did not show whether VoiceOver moved (repeat).
When your screen goes on, walk again with --max-repeats 10.
$scrolls
$missed" "\"reason\":\"repeat\"$below" "$first" "$pay" &&
    ended "The walk ended: VoiceOver said nothing, several times in a row (silent).
When your screen goes on, walk again with --max-silent 10.
$scrolls" '"reason":"silent"' "$first" "$pay" &&
    ended "The walk ended: it made all the moves it was allowed (limit). The screen may go on." '"reason":"limit"' "$first" "$pay"
  check "repeat and silent: with the option that goes further; limit"
  heard='{"type":"heard","schemaVersion":1,"utterance":"Order \u001bis here"}'
  ended "   Said by itself: Order  is here
$sure" '"reason":"stayed"' "$first" "$pay" "$heard" "$stay" "$stay"
  check "what the app said by itself, and a stay after it that says the same as the stop is no news"
  text=x last='{"type":"step","utterance":"Pay"}' ended "$sure" '"reason":"stayed"' "$first" "$pay" "$stay" "$stay" && ! grep -q '^x' "$work/out"
  check "text and last of the caller's environment: not in the list"
  (export text=foo last=bar; walk $A --text) && [[ $(head -1 "$work/out") == "1. "* ]]
  check "the same when they are exported"
  for name in settings react-native react-native-problems ended-early; do
    FAKE_LINES=$repo/examples/$name/lines.jsonl walk $A --text && printed_page=$(< "$repo/docs/src/content/docs/transcripts.md") &&
      [[ $(wc -l < "$work/out") -gt 4 && $printed_page == *$'```text\n'"$(< "$work/out")"$'\n```'* ]]
    check "the page with transcripts has the list of examples/$name as it is now"
  done
  whole
}

the_way_to_the_first_element() {
  built
  slowly() { FAKE_FIRST=$1 walk $A "${@:2}" && printed; }
  not_yet="The walk is still busy: VoiceOver has not come to the first element yet."
  slowly 1.2 && ! said "$not_yet"
  check "over a second: no word"
  sed -i '' 's/^way_limit=20/way_limit=3/' "$runner/run.sh"
  export waited=1 began=0 # of the caller, and not of the walk
  slowly 4.5 && [[ $(grep -c "^$not_yet" "$work/err") == 1 ]]
  check "longer than the limit: one message on stderr, and the lines as always"
  slowly 0.5 && ! said "$not_yet" && FAKE_STEPS=40 walk $A && printed && ! said "$not_yet"
  check "a first element before the limit, also in a walk that goes on long after it: no word"
  FAKE_FIRST=4.5 audit $A && printed && ! said "$not_yet"
  check "nor in an audit"
  whole
}

voiceovers_own_log() {
  built
  listeners() { LC_ALL=C pgrep -f "talkover-log-$1\"" > /dev/null; } # of that run.sh
  gone() { ! listeners "$1"; }
  wait_for test -s "$FAKE/stream" # of the walk before, which may come late
  read_and_gone() {
    rm -f "$FAKE/stream"
    walk $A && wait_for grep -q 'log stream --level debug --style ndjson --predicate process == "vot"' "$FAKE/stream" &&
      wait_for gone "$(sed -n 's/.*talkover-log-\([0-9]*\)".*/\1/p' "$FAKE/stream")"
  }
  read_and_gone
  check "a walk reads it, and nothing of that stays"
  /usr/bin/perl -e 'sleep 60' $'\xff\xfe' & # bytes that are no text in UTF-8, over which pkill -f breaks off
  local odd=$! result
  LC_ALL=en_US.UTF-8 read_and_gone
  result=$?
  kill $odd
  wait $odd 2> /dev/null
  ((result == 0))
  check "the same while another program has odd bytes in its command"
  rm -f "$FAKE/stream"
  audit $A && [[ ! -e $FAKE/stream ]]
  check "an audit does not"
  lost="VoiceOver's own log could not be read."
  FAKE_MODE=no-log walk $A && printed && [[ $(grep -c "^$lost" "$work/err") == 1 && $(ls "$FAKE"/run.*/voice* 2> /dev/null | wc -l) -eq 0 ]] && walk $A && ! said "$lost"
  check "a log without the lines that we know: said once on stderr, the walk goes on, exit 0"
  walk_on "${own_group[@]}"
  wait_for listeners $pid
  check "during a walk"
  kill -9 -- -$pid
  wait $pid 2> /dev/null
  wait_for gone $pid && wait_for free
  check "after a kill -9 of the whole process group, nobody reads it any more"
  whole
}

question='Df SpringBoard[70:1] [com.apple.SpringBoard:AlertItems] Received request to activate alertItem: <SBUserNotificationAlert: 0x1a; title: Open in “App”?; source: lsd; pid: 9>'
answer='Df SpringBoard[70:1] [com.apple.SpringBoard:AlertItems] Will deactivate alertItem: <SBUserNotificationAlert: 0x1a; title: Open in “App”?; source: lsd> for reason: Button Pressed'
link_limits() { sed -i '' 's/^link_limit=10/link_limit=3/' "$runner/run.sh"; }
open_link() { # a walk with --open, after the lines that SpringBoard has logged before it
  printf '%s\n' "$1" > "$FAKE/links"
  rm -f "$FAKE/opened" "$FAKE/shot" "$FAKE/log-reads" "$FAKE/came"
  "$runner/run.sh" walk --udid $A --open "${@:2}" > "$work/out" 2> "$work/err"
}

not_opened() { # the words to expect, the lines before it, then the link and options
  open_link "${@:2}"
  [[ $? == 2 && ! -s $work/out ]] && said "$1"
  check "--open, not ready, exit 2: ${FAKE_MODE:-$1}"
}

a_link() {
  link_limits
  built
  link="app://a b?x=1&y='2'\"\$(touch $work/ran)\`touch $work/ran\`;é"
  open_link "" "$link" && printed && [[ $(cat "$FAKE/opened") == "4"$'\n'"$link" && ! -e $work/ran ]] &&
    parameters | grep -qx TALKOVER_BUNDLE_ID=com.example.app && said "using com.example.app, the app that the link opened." && ! said "stand still" && ! said "Reading"
  check "--open: the link as one argument, never as code, and then a walk of the app that it opened"
  for before in "$question"$'\n'"$answer" "${question/70:/69:}"; do
    open_link "$before" app://x && printed
    check "--open: a walk after a question that was answered, or that went with a restart: ${before:0:20}"
  done
  : > "$FAKE/methods"
  FAKE_MODE=asks not_opened 'iOS asks "Open in …?" on the simulator' "" app://x
  not_opened 'iOS asks "Open in …?" on the simulator' "$question" app://x
  [[ ! -e $FAKE/opened ]]
  check "a question that is up already: the link is not sent, which would only add one more"
  web_link=https://shop.example.com/orders
  echo "$question" > "$FAKE/links-before"
  for given in "$web_link --bundle-id com.example.app" "$web_link" app://x; do
    not_opened 'iOS asks "Open in …?" on the simulator' "" $given
    [[ ! -s $FAKE/methods && ( ! -e $FAKE/opened || $given == "$web_link" ) ]]
    check "  the question is from before this run: $given"
  done
  echo "$answer" >> "$FAKE/links-before"
  for given in "$web_link --bundle-id com.example.app" "$web_link"; do
    open_link "" $given && printed && parameters | grep -qx TALKOVER_BUNDLE_ID=com.example.app && [[ $(grep -c -e "--last boot" "$FAKE/log-reads") == 1 ]]
    check "--open: an app takes a web address, and the question of before was answered: a walk, after one look back: $given"
  done
  rm "$FAKE/links-before"
  : > "$FAKE/methods"
  FAKE_MODE=asks-later not_opened 'A question "Open in …?" came up over the app' "" app://x
  FAKE_MODE=no-app not_opened "simctl says: Simulator device failed to open x://y." "" x://y
  FAKE_MODE=forgets open_link "" app://x && printed && parameters | grep -qx TALKOVER_BUNDLE_ID=com.example.app
  check "--open: a link of an app whose lines are gone at the last look is still no page in Safari"
  : > "$FAKE/methods"
  FAKE_MODE=no-answer not_opened "iOS did not open the link within 3 seconds" "Df SpringBoard[70:1] Received request to open \"com.example.app\" with url" app://x
  not_opened "The link opened com.example.app, and not com.example.behind." "" app://x --bundle-id com.example.behind
  FAKE_MODE=other-opens not_opened "The link opened com.example.behind, but that app is not in front: com.example.app." "" app://x
  [[ ! -s $FAKE/methods ]]
  check "and nothing was started for any of them"
  whole
}

a_link_that_takes_long() {
  link_limits
  built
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
  whole
}

web_limits() { # and the fake nc
  sed -i '' -e 's/^link_limit=10/link_limit=3/' -e 's/^page_limit=30/page_limit=5/' -e 's|/usr/bin/nc |nc |' "$runner/run.sh"
}
web() { # a walk with these arguments, of a page with these lines in WebKit's log
  printf '%s\n' "$1" > "$FAKE/page"
  : > "$FAKE/links"
  rm -f "$FAKE/"{opened,shot,log-reads,came,page-reads,terminated,safari,nc,later-reads}
  FAKE_MODE=${FAKE_MODE:-page} "$runner/run.sh" walk --udid $A "${@:2}" > "$work/out" 2> "$work/err"
}
webkit() { # an event of the page in tab $1, and the rest of its line; $3 is the process
  echo "2027-01-01 10:45:09.085 Df MobileSafari[${3:-9}:1] [com.apple.WebKit:Loading] 0x1 - [pageProxyID=$1, webPageID=$(($1 + 1)), PID=4] WebPageProxy::$2"
}
answers() { echo "2027-01-01 10:45:09.085 Df MobileSafari[9:1] [com.apple.WebKit:Network] WebContent[4]: [webPageID=$(($1 + 1)), frameID=8, resourceID=2] WebResourceLoader::didReceiveResponse: (httpStatusCode=$2)"; }
main="frameID=8, isMainFrame=1"
asked=$(webkit 38 loadRequest:) starts=$(webkit 38 "didStartProvisionalLoadForFrame: $main") shows="$(webkit 38 "didCommitLoadForFrame: $main")
$(webkit 38 "didFinishDocumentLoadForFrame: $main")"
commits=${shows%%$'\n'*} htmls=${shows#*$'\n'} stopped=$(webkit 38 "didFailLoadForFrame: $main, domain=NSURLErrorDomain, code=-999")
ends=$(webkit 38 "didFinishLoadForFrame: $main") refused=$(webkit 38 "didFailProvisionalLoadForFrame: $main, domain=NSURLErrorDomain, code=-1004, isMainFrame=1, willInternallyHandleFailure=0")
moved_on=$(webkit 38 "didFailProvisionalLoadForFrame: $main, domain=NSURLErrorDomain, code=-999, isMainFrame=1, willInternallyHandleFailure=0")
own_error="$(webkit 38 loadAlternateHTML)
$starts
$shows
$ends"
good="$asked
$starts
$(answers 38 200)
$shows
$ends"
started() { printed && ! grep -qv '^No --bundle-id: using com.apple.mobilesafari\|^Output of xcodebuild' "$work/err"; } # a walk, and nothing else to say

not_there() { # the words to expect, then the lines and the arguments
  : > "$FAKE/methods"
  web "${@:2}"
  [[ $? == 2 && ! -s $work/out && ! -s $FAKE/methods ]] && said "$1"
  check "no walk, exit 2: $1"
}

a_web_page() {
  web_limits
  built
  for given in https://example.com HTTP://Example.com/a 'https://example.com/?a=1&b=$(touch x)' localhost localhost:3000/a 127.0.0.1:8080 'localhost?a=1'; do
    opened=$given
    [[ $given == [hH][tT][tT][pP]* ]] || opened=http://$given
    web "$good" "$given" && started && [[ $(cat "$FAKE/opened") == "4"$'\n'"$opened" && $(cat "$FAKE/terminated") == com.apple.mobilesafari ]] &&
      parameters | grep -qx TALKOVER_BUNDLE_ID=com.apple.mobilesafari && parameters | grep -qx TALKOVER_MAX_MOVES=500 && parameters | grep -qx TALKOVER_BROWSER_VERSION=27.9
    check "$given: opens $opened, in a Safari that was stopped first, 500 steps, with Safari's version"
  done
  web "$good" --max-steps 7 localhost:3000 --pause 0 && started && parameters | grep -qx TALKOVER_MAX_MOVES=7
  check "an address between the options, and --max-steps counts"
  web "$good" --open https://example.com && printed && parameters | grep -qx TALKOVER_MAX_MOVES=500 && parameters | grep -qx TALKOVER_BROWSER_VERSION=27.9 && [[ -s $FAKE/terminated ]]
  check "--open with a web address that Safari takes: the same"
  ! grep -q -e "--last boot" "$FAKE/log-reads"
  check "a page does not look back to the boot, which can take long"
  unsaid="iOS's log did not say that the page was opened"
  for given in https://example.com "--open https://example.com"; do
    FAKE_MODE=quiet-page web "$good" $given && printed && [[ $(grep -v '^No --bundle-id: using com.apple.mobilesafari\|^Output of xcodebuild' "$work/err") == "$unsaid, as can happen right after a start or on an iOS later than 27.3. The walk starts all the same." ]] &&
      parameters | grep -qx TALKOVER_MAX_MOVES=500
    check "$given: a log that does not say that it was opened, and Safari in front: a walk, and it is said once"
  done
  touch "$FAKE/safari" && rm -f "$FAKE/page-reads" "$FAKE/terminated" && "$runner/run.sh" walk --udid $A > "$work/out" 2> "$work/err" && started &&
    parameters | grep -qx TALKOVER_MAX_MOVES=500 && parameters | grep -qx TALKOVER_BROWSER_VERSION=27.9 && [[ ! -e $FAKE/page-reads && ! -e $FAKE/terminated ]]
  check "Safari in front without an address: the same, without a wait and without stopping it"
  rm -f "$FAKE/safari"
  whole
}

a_web_address() {
  web_limits
  built
  refused "Write https://example.com for a web page." walk --udid $A example.com
  refused "Write https://com.example.basket for a web page." walk --udid $A com.example.basket
  for given in 192.168.1.4:3000 0.0.0.0:3000/a 192.168.1.4 my-mac.local:3000 my-mac:3000 example.com:8080/a; do
    refused "Write http://$given for a web page." walk --udid $A "$given"
  done
  refused "Write https://1.2.3.example.com/a:3000 for a web page." walk --udid $A 1.2.3.example.com/a:3000
  refused "Give a link of an app to --open: --open basket://orders" walk --udid $A basket://orders
  for given in "example.com/a?token=secret" "me:secret@example.com/a#b"; do
    refused "Write https://example.com/a for a web page." walk --udid $A "$given"
    ! grep -q "secret" "$work/err"
    check "  without what is secret"
  done
  refused "Give a link of an app to --open: --open basket://orders" walk --udid $A "basket://orders?token=1"
  refused "Give one address, not two." walk --udid $A localhost https://example.com
  refused "Give an address or --open, not both." walk --udid $A localhost --open app://x
  refused "Unknown option: localhostile" walk --udid $A localhostile
  refused "Unknown option: localhost" tree --udid $A localhost
  refused "Unknown option: https://" walk --udid $A https://
  for given in "localhost:3000/a http://localhost:3000 localhost 3000" "http://localhost?token=1 http://localhost localhost 80" "https://127.0.0.1 https://127.0.0.1 127.0.0.1 443"; do
    read -r address origin asked_at <<< "$given"
    FAKE_NC=1 not_there "Nothing answers at $origin on this Mac." "$good" "$address"
    [[ ! -e $FAKE/opened && ! -e $FAKE/terminated && $(cat "$FAKE/nc") == "-z -G 5 $asked_at" ]] && ! grep -q token "$work/err"
    check "  asked only there, and without the rest of the address; Safari was left alone"
  done
  /usr/bin/perl -MIO::Socket::INET -e '$| = 1; $s = IO::Socket::INET->new(Listen => 5, LocalAddr => "127.0.0.1"); print $s->sockport, "\n"; sleep 600' "$work/server" > "$work/port" &
  server=$!
  wait_for test -s "$work/port"
  FAKE_NC=real web "$good" "localhost:$(cat "$work/port")/a" && started
  check "the real nc, and somebody listens there: a walk"
  kill $server
  closed() { ! /usr/bin/nc -z localhost "$(cat "$work/port")" 2> /dev/null; }
  wait_for closed
  FAKE_NC=real not_there "Nothing answers at http://localhost:$(cat "$work/port") on this Mac." "$good" "localhost:$(cat "$work/port")/a"
  FAKE_NC=1 web "$good" http://localhost.example.com && started && [[ ! -e $FAKE/nc ]]
  check "another host that only begins with localhost is not asked"
  whole
}

# tests/addresses.txt has made-up names and passwords, also in addresses that are not right.
nothing_secret() { # of address $2, in what the command $1 wrote, and in the logs that stay; not ok when the line before it was not
  local before=$? name
  name=$(printf %s "$2" | LC_ALL=C tr '\377' '?') # not in the words for check: it would see the status of tr
  ((before == 0)) && ! LC_ALL=C grep -r -q 'myname\|secret\|4711' "$work/out" "$work/err" $(ls -d "$FAKE"/run.*) < /dev/null && ! said "regex"
  check "nothing secret is said, $1: $name"
}
an_address_with_a_password() {
  web_limits
  built
  failed_page="$asked
$starts
$refused
$own_error"
  local count=0
  while IFS= read -r given; do
    ((count += 1))
    web "$failed_page" "$given"
    [[ $? != 0 && ! -s $work/out && -s $work/err ]]
    nothing_secret "no page" "$given"
    [[ $given != --* ]] || continue # no option takes it as a value
    FAKE_MODE=no-app web "$good" --open "$given"
    [[ $? == 2 ]] && said "The link was not opened."
    nothing_secret "--open" "$given"
    FAKE_MODE=app web "$good" https://example.com --udid "$given"
    [[ $? == 1 ]] && said "is not the UDID of a simulator"
    nothing_secret "--udid" "$given"
  done < <(cat "$repo/tests/addresses.txt"; printf 'https://myname:secret/secret@example.com/\377\n')
  ((count == $(wc -l < "$repo/tests/addresses.txt") + 1 && count > 20))
  check "every address of the list"
  for given in "https://myname:secret@example.com/a?token=secret" "https://myname:secret/secret@example.com/a" "https://secret,secret==@example.com"; do
    web "$good" "$given" && printed
    nothing_secret "a walk" "$given"
    for option in --bundle-id --max-steps --pause; do
      FAKE_MODE=app web "$good" https://example.com $option "$given"
      [[ $? != 0 && -s $work/err ]]
      nothing_secret "$option" "$given"
    done
    TALKOVER_UDID=$given "$runner/run.sh" tree > "$work/out" 2> "$work/err"
    [[ $? == 1 ]] && said "from TALKOVER_UDID"
    nothing_secret "TALKOVER_UDID" "$given"
    for asked_for in "audit --udid $A --kinds" "turn --udid $A --orientation" "doctor"; do
      "$runner/run.sh" $asked_for "$given" > "$work/out" 2> "$work/err"
      [[ $? == 1 && -s $work/err ]]
      nothing_secret "$asked_for" "$given"
    done
  done
  refused 'Unknown kind: "contrast"' audit --udid $A --kinds "contrast?token=secret"
  refused "--bundle-id has to be the ID of an app" audit --udid $A --bundle-id "https://myname:secret@example.com"
  refused "A link has no line breaks." walk --udid $A --open $'shop://myname:secret#\nsecret\nx@orders'
  refused "Give one address, not two." walk --udid $A "https://myname:secret" "secret.x/@example.com"
  for given in "myname:secret#x@example.com" "myname:4711/4711@example.com"; do
    "$runner/run.sh" walk --udid $A "$given" > "$work/out" 2> "$work/err"
    [[ $? == 1 ]] && said "Write the whole address, such as https://example.com. In a name and a password, write / as %2F, ? as %3F and # as %23."
    check "and it says what to write: $given"
  done
  for given in "https://mastodon.social/@name https://mastodon.social/@name" "https://example.com/?mail=me@example.com https://example.com/" \
    "localhost:3000/a http://localhost:3000/a" "https://example.com:8080/a https://example.com:8080/a"; do
    web "$failed_page" "${given% *}"
    [[ $? == 2 ]] && said "Safari could not get the page, so no walk was made: ${given#* } (NSURLErrorDomain -1004)"
    check "an address of every day is shown: ${given% *}"
  done
  for file in ios android; do sed -n '/^public() {/,/^}/p' "$repo/$file/run.sh" > "$work/$file"; done
  [[ -s $work/ios ]] && cmp -s "$work/ios" "$work/android"
  check "iOS and Android have the same rule"
  whole
}

a_page_that_does_not_come() {
  web_limits
  built
  for given in https://example.com "--open https://example.com"; do
    FAKE_MODE=no-answer not_there "iOS did not open the page in Safari within 3 seconds: in front is com.example.app. Open the page in Safari yourself, and walk without an address." "$good" $given
  done
  FAKE_MODE=no-answer not_there "iOS did not open the link within 3 seconds, or its log did not say so" "$good" --open https://example.com --bundle-id com.example.app
  check "  an address that an app has to take: as for a link of an app"
  [[ ! -e $FAKE/terminated ]]
  check "  and Safari, with what somebody typed in it, was left alone"
  FAKE_MODE=app web "" --open https://example.com --bundle-id com.example.app && printed && parameters | grep -qx TALKOVER_BUNDLE_ID=com.example.app && [[ ! -e $FAKE/terminated ]]
  check "a walk of an app that takes an address: Safari is not stopped for it"
  FAKE_MODE=app not_there "The link opened com.example.app, and not com.apple.mobilesafari. To walk the app, use --open." "$good" https://example.com
  not_there "Safari could not get the page, so no walk was made: http://localhost:3000/a (NSURLErrorDomain -1004)" "$asked
$starts
$refused
$own_error" 'http://me:secret@localhost:3000/a?token=1#b'
  ! grep -q 'secret\|token' "$work/err"
  check "  without the password and the token of the address"
  not_there "The page did not load within 5 seconds: https://example.com/a" "$asked
$starts" https://example.com/a
  not_there "The page did not load within 5 seconds: http://localhost" "$asked
$starts
$commits" localhost
  check "  of which the HTML never ends, and which Safari would take away after a minute"
  not_there "Safari could not get the page, so no walk was made: http://localhost (NSURLErrorDomain -1005)" "$asked
$starts
$commits
$(webkit 38 "didFailLoadForFrame: $main, domain=NSURLErrorDomain, code=-1005")" localhost
  FAKE_PAGE_STEP=1 web "$good" localhost && started && (($(cat "$FAKE/page-reads") > 5))
  check "a page that comes line by line: a walk when it is there"
  whole
}

a_page_that_comes() {
  web_limits
  built
  for given in "an old tab that still loads, and started first|$(webkit 12 "didStartProvisionalLoadForFrame: $main")
$good" "an old tab that could not load|$good
$(webkit 12 "didStartProvisionalLoadForFrame: $main")
$(webkit 12 "didFailProvisionalLoadForFrame: $main, domain=NSURLErrorDomain, code=-1004")" \
    "a page that comes when Safari tries again after its error page|$asked
$starts
$refused
$own_error
$starts
$shows
$ends" "a page whose script stops it|$asked
$starts
$commits
$stopped" "a page that goes on before its HTML is in|$asked
$starts
$commits
$starts
$stopped
$shows
$ends" "a second call before the first one is called off|$asked
$starts
$starts
$moved_on
$shows
$ends" "a page that is there, and then a download that starts by itself|$good
$starts
${refused/NSURLErrorDomain, code=-1004/WebKitErrorDomain, code=102}" "a page that is there, and then one that is called off|$good
$starts
$moved_on" \
    "a page that goes on to another one|$asked
$starts
$shows
$starts
$moved_on
$starts
$shows
$ends" "a page that broke off after its HTML was in|$asked
$starts
$shows
$(webkit 38 "didFailLoadForFrame: $main, domain=NSURLErrorDomain, code=-1005")" "no loadRequest: the tab that starts first|${good#*$'\n'}" \
    "a first try that Safari repeats|$asked
$starts
${refused/Failure=0/Failure=1}
$starts
$shows
$ends" "a redirect, and a missing picture|$asked
$starts
$(answers 38 302)
$(answers 38 200)
$shows
$(answers 38 404)
$ends" "an old tab that the server does not know|$asked
$starts
$(answers 12 404)
$(answers 38 200)
$shows
$ends"; do
    web "${given#*|}" localhost && started
    check "a walk, and no word more: ${given%%|*}"
  done
  whole
}

what_safaris_log_does_not_say() {
  web_limits
  built
  web "$asked
$starts
$(answers 38 404)
$shows
$(answers 38 200)
$ends" localhost && printed && said "The server answered 404. The walk is of the page that it sent with it."
  check "a page that the server does not have: a walk, and it is said"
  web "$asked
$starts
$shows" localhost && printed && [[ $(grep -c "^The page is there, and still loads something. The walk starts all the same." "$work/err") == 1 ]]
  check "a page that never stops loading: a walk, and it is said"
  web "nothing that we know" localhost && printed && [[ $(grep -c "^Safari's log did not say whether the page is there" "$work/err") == 1 ]]
  check "another log than we know: a walk, and it is said"
  for line in didCommit "didCommit\|didFinishLoad"; do
    web "$(grep -v "$line" <<< "$good")" localhost && printed && [[ $(grep -c "^Safari's log did not say whether the page is there" "$work/err") == 1 ]]
    check "only the line that the page began is another one: a walk, and it is said: without $line"
  done
  not_there "Safari could not get the page, so no walk was made: http://localhost (NSURLErrorDomain -1004)" "$(grep -v didCommit <<< "$asked
$starts
$refused
$own_error")" localhost
  web "$asked" localhost && printed && [[ $(grep -c "^Safari's log did not say whether the page is there" "$work/err") == 1 ]]
  check "only the line that the address was asked for: a walk, and it is said"
  not_there "The page did not load within 5 seconds: http://localhost" "$(grep -v didCommit <<< "$good
$starts")" localhost
  check "  without the line that a page began: a page that goes on to one that does not answer"
  whole
}

an_old_page_in_safaris_log() {
  web_limits
  built
  not_there "The page did not load within 5 seconds: http://localhost" "$(webkit 38 "didStartProvisionalLoadForFrame: $main")
$ends
$asked
$starts" localhost
  check "  nor does an old page say anything about the one of the address"
  not_there "The page did not load within 5 seconds: http://localhost" "$asked
$starts
$moved_on" localhost
  old_refused=$(sed 's/pageProxyID=38, webPageID=39/pageProxyID=12, webPageID=13/' <<< "$starts
$refused
$own_error")
  not_there "The page did not load within 5 seconds: http://localhost" "$(sed -n 1,3p <<< "$old_refused")
$asked
$starts
$(sed -n 4p <<< "$old_refused")" localhost
  check "  an old tab that shows its error page at the same time"
  web "$(grep -v didCommit <<< "$old_refused
$good")" localhost && printed && said "Safari's log did not say whether the page is there"
  check "  without the line that a page began, and with an old tab that could not load: a walk, and it is said"
  not_there "The page did not load within 5 seconds: http://localhost" "$(webkit 12 "didStartProvisionalLoadForFrame: $main")
$commits
$asked
$starts
$htmls" localhost
  check "  that line of any tab is enough to know that this iOS has it"
  FAKE_PAGE_STEP=3 web "$starts
$shows
$asked" localhost && printed && said "Safari's log did not say whether the page is there" && ! said "still loads"
  check "  an old page that was there says nothing about the one that was asked for"
  whole
}

a_page_after_another() {
  web_limits
  built
  before=$(sed 's/\[9:1\]/[8:1]/' <<< "$good")
  FAKE_OLD=9 web "$good" localhost && printed && said "Safari's log did not say whether the page is there"
  check "a page of the Safari from before the stop is not the one that we wait for"
  FAKE_OLD=8 web "$before
$good" localhost && started && web "$before
$good" localhost && started
  check "but the one after it is"
  other=$(webkit 12 "didFinishLoadForFrame: $main")
  FAKE_PAGE_STEP=6 web "$good
$starts
$other
$other
$other
$other
$other
$shows
$ends" localhost && started && [[ $(cat "$FAKE/page-reads") == 3 ]]
  check "a page that goes on to another one when it stood still already: waits for that one too"
  FAKE_PAGE_STEP=3 web "$asked
$starts
$moved_on
$starts
$shows
$ends" localhost && started
  check "a first page that is called off, and nothing else yet: waits for the next one"
  FAKE_PAGE_STEP=3 web "$asked
$starts
${refused/Failure=0/Failure=1}
$starts
$shows
$ends" localhost && started
  check "the same while Safari is about to try again"
  for given in "its late picture comes in|$asked
$starts
$shows
$starts
$ends" "its HTML comes in|$asked
$starts
$commits
$starts
$htmls
$ends" "two others, and one of them is called off|$good
$starts
$starts
$moved_on"; do
    not_there "The page did not load within 5 seconds: http://localhost" "${given#*|}" localhost
    check "  a page that goes on to one that does not answer: still waiting when ${given%%|*}"
  done
  whole
}

a_page_that_takes_long() {
  web_limits
  built
  sed -i '' 's/^page_limit=5/page_limit=30/' "$runner/run.sh" # the second page needs its time on a busy Mac too
  FAKE_LATER="$starts
$shows" web "$asked
$starts
$shows" localhost && printed && [[ $(grep -c "^The page is there, and still loads something." "$work/err") == 1 ]]
  check "two pages that never stop loading, one after the other: said once"
  SECONDS=0
  web "$(grep -v didCommit <<< "$good")" localhost && printed && said "Safari's log did not say whether the page is there" && ((SECONDS < 20))
  check "a log that does not say it is waited for as long as a link, and not as long as a page"
  sed -i '' 's/^page_limit=30/page_limit=5/' "$runner/run.sh"
  FAKE_PAGE_STEP=6 not_there "Safari could not get the page, so no walk was made: http://localhost (NSURLErrorDomain -1004)" "$good
$starts
$refused
$own_error" localhost
  web "$good" app://x --bundle-id com.apple.mobilesafari 2> /dev/null
  [[ $? == 1 ]] && web "$good" --open app://x && printed && [[ ! -e $FAKE/terminated ]]
  check "a link that is no web address: Safari is not stopped"
  grep -q -e "--last boot" "$FAKE/log-reads" && web "$good" localhost && started && ! grep -q -e "--last boot" "$FAKE/log-reads" &&
    web "$good" --open https://example.com && ! grep -q -e "--last boot" "$FAKE/log-reads"
  check "only for such a link the log is read back to the boot, and not for a web address"
  whole
}

the_list_of_a_page() {
  web_limits
  built
  ended "The walk is done: VoiceOver is at the last element of the page (page-end)." '"reason":"page-end"' "$first" "$pay" &&
    ended "The walk is done: VoiceOver is at the last element of the page (page-end).
$missed" "\"reason\":\"page-end\"$below" "$first" "$pay"
  check "the list at the end of a page"
  printf '%s\n' '{"type":"start","schemaVersion":1}' "$first" '{"type":"end","schemaVersion":1,"reason":"limit"}' > "$work/play"
  FAKE_LINES=$work/play web "$good" localhost --text && [[ $(tail -1 "$work/out") == "The walk ended: it made all the moves it was allowed (limit). The page may go on: --max-steps 1000 goes further." ]]
  check "the list at the limit of a page"
  printf '%s\n' '{"type":"start","schemaVersion":1}' "$first" "$pay" "$stay" "$stay" "{\"type\":\"end\",\"schemaVersion\":1,\"reason\":\"stayed\"$below}" > "$work/play"
  FAKE_LINES=$work/play web "$good" localhost --text
  [[ $? == 1 ]] && said "The page was not walked to its end: VoiceOver did not go on. Walk again." && [[ $(sed '1,/Pay/d' "$work/out") == "The walk ended, and VoiceOver did not get to the end of the page (stayed).
$missed
Walk again. What can be the cause:
${scrolls##* }" ]]
  check "VoiceOver went no further on a page: exit 1, said on stderr, and never that it is at the last element"
  for reason in repeat silent limit page-end; do
    printf '%s\n' '{"type":"start","schemaVersion":1}' "$first" "{\"type\":\"end\",\"schemaVersion\":1,\"reason\":\"$reason\"}" > "$work/play"
    expected=$([[ $reason == [rs]* ]] && echo 1 || echo 0)
    FAKE_LINES=$work/play web "$good" localhost
    [[ $? == "$expected" ]] && { ((expected)) || ! said "not walked to its end"; }
    check "a page that ends with $reason: exit $expected"
  done
  rm -f "$FAKE/safari"
  ended "$sure" '"reason":"stayed"' "$first" "$pay" "$stay" "$stay" && ! said "not walked to its end"
  check "an app that ends with stayed: exit 0, as always"
  rm -f "$FAKE/safari"
  sed -i '' -e 's/^link_limit=3/link_limit=10/' -e 's/^page_limit=5/page_limit=30/' -e 's|^  nc |  /usr/bin/nc |' "$runner/run.sh"
  cmp -s "$repo/ios/run.sh" "$runner/run.sh"
  check "run.sh is as it was"
  whole
}

the_device_in_the_environment() {
  built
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
  whole
}

every_way_out() {
  built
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
  whole
}

more_than_one_run() {
  built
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
  held() { ! free 0; }
  wait_for held && walk $A && printed
  check "a run waits for a lock that another tool holds for a moment"
  whole
}

a_runner_that_fails() {
  built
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
  whole
}

an_audit() {
  built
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
  whole
}

a_tree_dump() {
  built
  : > "$FAKE/methods"
  "$runner/run.sh" tree --bundle-id com.example.app --udid $A > "$work/out" 2> "$work/err" && printed &&
    [[ $(cat "$FAKE/methods") == testTree ]]
  check "a tree dump: stdout byte for byte, exit 0, and nothing but testTree was started"
  whole
}

a_turn() {
  built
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
  whole
}

doctor() {
  built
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
  whole
}

an_install() {
  # A release for install.sh, of these files before any walk: v9.9.9, and v9.9.8 with a wrong checksum.
  mkdir -p "$work/release/"v9.9.{8,9} "$work/talkover-9.9.9" && cp -R "$runner" "$work/talkover-9.9.9/ios" &&
    cp -R "$repo/bin" "$repo/lib" "$work/talkover-9.9.9/" && tar -czf "$work/release/v9.9.9/talkover-9.9.9.tar.gz" -C "$work" talkover-9.9.9
  (cd "$work/release/v9.9.9" && shasum -a 256 talkover-9.9.9.tar.gz > talkover-9.9.9.tar.gz.sha256)
  cp "$work/release/v9.9.9/talkover-9.9.9.tar.gz" "$work/release/v9.9.8/talkover-9.9.8.tar.gz"
  echo "0000  talkover-9.9.8.tar.gz" > "$work/release/v9.9.8/talkover-9.9.8.tar.gz.sha256"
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
  whole
}

a_diff() {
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
  jq -c '., if .index == 2 or .index == 5 then {type: "heard", schemaVersion: 1, utterance: "Your order is here"} else empty end' "$walk" > "$work/heard.jsonl"
  jq -c '., if .index == 4 then {type: "heard", schemaVersion: 1, utterance: "No network"} else empty end' "$walk" > "$work/heard-elsewhere.jsonl"
  diffed 0 same.jsonl "$walk" "$work/heard.jsonl" && talkover diff "$work/heard.jsonl" "$work/heard-elsewhere.jsonl" | tail -1 | grep -q '"type":"same"'
  check "diff, what was said by itself, at other places and in another number: the same"
  saved_with() { # the version and the walk
    jq -c --arg runner "$1" 'if .type == "start" then .runner = $runner else . end' "$2"
  }
  cut_off=", which cut long texts off at 64 characters. Look at the differences once, and save the walk again."
  saved_with 0.15.1 "$walk" > "$work/0.15.1.jsonl"
  saved_with 0.16.0 "$work/changed.jsonl" > "$work/0.16.0.jsonl"
  talkover diff "$work/0.15.1.jsonl" "$work/0.16.0.jsonl" > "$work/out" 2> "$work/err"
  [[ $? == 1 && $(cat "$work/err") == "$work/0.15.1.jsonl was saved with TalkOver 0.15.1$cut_off" ]] && cmp -s "$work/out" "$repo/tests/diff/changed.jsonl"
  check "diff, other words and one walk of 0.15.1: stderr names it, the lines and the exit code as always"
  talkover diff <(saved_with 1.0.0 "$walk") <(saved_with 0.9.1 "$work/changed.jsonl") 2>&1 > /dev/null | grep -q "was saved with TalkOver 0.9.1$cut_off"
  check "diff, the same with 0.9.1 as the second walk, both through a pipe: versions are numbers"
  diffed 0 same.jsonl "$work/0.15.1.jsonl" <(saved_with 0.16.0 "$walk")
  check "diff, a walk of 0.15.1 and one of 0.16.0 with the same words: nothing on stderr"
  diffed 1 changed.jsonl <(saved_with 0.9.1 "$walk") <(saved_with 0.15.1 "$work/changed.jsonl") &&
    diffed 1 changed.jsonl <(saved_with 0.16.0 "$walk") <(saved_with 1.0.0 "$work/changed.jsonl")
  check "diff, other words and both walks old, or both new: nothing on stderr"
  android() { jq -c 'if .type == "start" then .platform = "android" else . end' "$1"; }
  no_start() { jq -c 'if .type == "start" then empty else . end' "$1"; }
  diffed 1 changed.jsonl <(android "$work/0.15.1.jsonl") <(android "$work/0.16.0.jsonl") &&
    ! talkover diff <(no_start "$work/0.15.1.jsonl") "$work/0.16.0.jsonl" 2>&1 > /dev/null | grep -q .
  check "diff, other words on Android, or without a start line: nothing on stderr"
  jq -c 'if .index == 3 then .type = "herd" else . end' "$walk" > "$work/unknown.jsonl"
  talkover diff "$walk" "$work/unknown.jsonl" > "$work/out" 2> "$work/err"
  [[ $? == 2 && ! -s $work/out ]] && said "line 4 is not a line of a walk"
  check "diff with a line of a type that it does not know: exit 2, and which line"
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
  whole
}

# The groups side by side, each in a process group of its own, and what they print one after the other.
most=12 # at a time
groups=(the_swift_parts over_the_page refusals a_walk the_caption_panel elements_not_reached how_a_walk_ended the_way_to_the_first_element
  voiceovers_own_log a_link a_link_that_takes_long a_web_page a_web_address an_address_with_a_password a_page_that_does_not_come
  a_page_that_comes what_safaris_log_does_not_say an_old_page_in_safaris_log a_page_after_another
  a_page_that_takes_long the_list_of_a_page the_device_in_the_environment every_way_out more_than_one_run
  a_runner_that_fails an_audit a_tree_dump a_turn doctor an_install a_diff)
for group in "$@"; do
  [[ " ${groups[*]} " == *" $group "* ]] || { echo "There is no group $group. The groups: ${groups[*]}" >&2; exit 1; }
done
(($# == 0)) || groups=("$@")
for group in "${groups[@]}"; do
  until running=($(jobs -rp)); ((${#running[@]} < most)); do sleep 0.1; done
  set -m # only here; bash and the group both make the process group, and the later one can complain
  { (alone "$group") < /dev/null > "$all/$group.log" 2>&1 & } 2> /dev/null
  set +m
  jobs_of+=($!)
done
for i in "${!groups[@]}"; do
  wait "${jobs_of[i]}" || failed=1
  echo "# ${groups[i]//_/ }"
  cat "$all/${groups[i]}.log"
  [[ -e $all/${groups[i]}/whole ]] || { echo "FAIL  the group ended before its last check"; failed=1; }
  ! grep -q ': command not found$' "$all/${groups[i]}.log" || { echo "FAIL  a command does not exist"; failed=1; }
done
exit $failed
