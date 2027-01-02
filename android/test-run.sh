#!/bin/bash
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Checks run.sh and device.sh without a device, in about a minute. The fake adb runs what run.sh sends to `adb shell`
# in a shell of this Mac, with fakes of Android's settings, dumpsys, pm and uinput first on PATH: so device.sh is the
# real one, also when it puts the settings back. The fake dumpsys plays the helper, as Reader.java describes it.
# The checks are in groups that run side by side. One of them alone: android/test-run.sh a_page. A name that does not
# exist gives the list.
set -u
unset TALKOVER_UDID
cd "$(dirname "$0")" || exit 1
# A $(…) in the name of a check sets $? before `check` can look at it: then it always says ok.
if grep -n -E '(check|first_of) "(.*[^\\])?(\$\([^(]|`)' test-run.sh; then
  echo "FAIL  a check has a command in its name"
  exit 1
fi

work=$(mktemp -d)
export FAKE="" FAKE_MODE="" # the folder of one fake device, and how it behaves
D=emulator-5999
mkdir -p "$work/bin" "$work/android-bin" "$work/repo/bin" "$work/repo/ios/TalkOverRunner" "$work/repo/android"
cp ../bin/talkover "$work/repo/bin/"
cp -R adb.zsh device.sh run.sh helper "$work/repo/android/"
echo 'static let version = "9.9.9"' > "$work/repo/ios/TalkOverRunner/Run.swift"
printf '#!/bin/bash\necho "ios $*"\n' > "$work/repo/ios/run.sh" && chmod +x "$work/repo/ios/run.sh"
cp -R "$work/repo" "$work/as-it-is"
# The clock of run.sh is a file, in hundredths of a second, that only its own pauses and the fakes move: so no limit in
# it runs out because a Mac is busy. The group the_clock_of_the_mac has run.sh as it is.
sed -i '' -E 's/^( *)SECONDS=0$/\1echo 0 > "$FAKE\/clock"/; s/\$?SECONDS/$(($(< "$FAKE\/clock") \/ 100.0))/g
  s/\$?EPOCHREALTIME/$((1700000000 + $(< "$FAKE\/clock") \/ 100.0))/g; s/alarm 5;/alarm 10;/' "$work/repo/android/run.sh"
export TALKOVER_BUILD_DIR=$work/build
mkdir -p "$TALKOVER_BUILD_DIR/android" && echo built > "$TALKOVER_BUILD_DIR/android/helper.apk" # newer than its sources

failed=0 jobs_of=()

cleanup() {
  local pid try
  trap '' INT TERM HUP
  for pid in $(jobs -rp); do kill -9 -- "-$pid"; done 2> /dev/null
  wait 2> /dev/null # or bash prints a line for each
  # What a walk starts has a process group of its own, and this folder in its command line.
  for try in {1..50}; do
    LC_ALL=C /usr/bin/pgrep -f "${work##*/}/" > "$work/left" || break
    while read -r pid; do kill -9 -- "-$pid"; kill -9 "$pid"; done < "$work/left" 2> /dev/null
    /bin/sleep 0.1
  done
  rm -rf "${work:?}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
trap '(($? != 127)) || failed=1' ERR # a command that does not exist, out here; the last loop finds those in the groups

cat > "$work/bin/getconf" << 'END'
#!/bin/bash
echo "$FAKE" # the folder for the locks
END

# The folder of a walk, which stays when it ends with an error.
printf '#!/bin/bash\nexec /usr/bin/mktemp -d "$FAKE/run.XXXXXX"\n' > "$work/bin/mktemp"

cat > "$work/bin/adb" << 'END'
#!/bin/bash
[[ $1 != devices ]] || { echo asked >> "$FAKE/asked"; printf 'List of devices attached\n'; cat "$FAKE/devices"; exit; }
[[ $1 != start-server ]] || exit 0
serial=$2
shift 2
case $1 in
  get-state) grep -q "^$serial" "$FAKE/devices" && echo device || { echo "error: device '$serial' not found" >&2; exit 1; } ;;
  install)
    # Android turns the service off when its app is replaced.
    ! grep -q talkover "$FAKE/settings/enabled_accessibility_services" 2> /dev/null || touch "$FAKE/unsafe"
    cp "${!#}" "$FAKE/installed.apk" ;;
  exec-out) echo picture ;;
  reverse)
    echo "${*:2}" >> "$FAKE/reverses"
    case $2 in
      --list) cat "$FAKE/reverse" 2> /dev/null; echo ;;
      --remove) [[ $FAKE_MODE != *slow-remove ]] || { touch "$FAKE/removing"; "${0%/*}/../android-bin/held"; }
        grep -v " $3 " "$FAKE/reverse" > "$FAKE/left"; mv "$FAKE/left" "$FAKE/reverse" ;;
      *) [[ $FAKE_MODE != no-reverse && $FAKE_MODE != taken-between ]] || { echo "adb: error: cannot bind listener: Permission denied" >&2; exit 1; }
        echo "host-12 $3 $4" >> "$FAKE/reverse"
        [[ $FAKE_MODE != slow-reverse ]] || "${0%/*}/../android-bin/held" ;;
    esac ;;
  shell)
    shift
    text=$* # as adb: the words together, for the shell of the device
    [[ $FAKE_MODE != hangs || $text != ps* ]] || { printf 'NAME\ndev.talkover.helper\n'; exec /usr/bin/perl -e 'sleep 60; open F, ">", "$ENV{FAKE}/waited"'; }
    # Once a shell read on for ever from a FIFO that the walk had closed: so this looks again twice a second.
    [[ $text != command=walk* ]] || exec < <(exec 9>&-; exec /usr/bin/perl -e 'fcntl STDIN, 4, 4 | fcntl STDIN, 3, 0; # O_NONBLOCK
      while (1) { vec($in = "", 0, 1) = 1; select $in, undef, undef, 0.5; $n = sysread STDIN, $text, 65536;
        last if defined $n && !$n; !defined $n || syswrite STDOUT, $text or last }' "$FAKE/")
    PATH=$(dirname "$0")/../android-bin:/usr/bin:/bin /bin/sh -c "${text//\/data\/local\/tmp/$FAKE/data}" <&0 9>&- &
    [[ $text != command=walk* ]] || echo $$ $! > "$FAKE/adb-pids"
    wait $! ;;
esac
END

# A Mac with Xcode but without a booted simulator, unless $FAKE says otherwise.
printf '#!/bin/bash\n[[ ! -e $FAKE/no-xcode ]]\n' > "$work/bin/xcode-select"
printf '#!/bin/bash\necho "$*" >> "$FAKE/simctl"\n[[ ! -e $FAKE/no-xcode ]] || touch "$FAKE/window"\n[[ ! -e $FAKE/booted ]] || echo "    iPhone (A) (Booted) "\n' > "$work/bin/xcrun"
printf '#!/bin/bash\n[[ -e $FAKE/booting ]]\n' > "$work/bin/pgrep"

printf '#!/bin/bash\n[[ ! -e $FAKE/real-time ]] || exec /bin/sleep "$1"\n[[ $1 != 0.25 ]] || echo pause >> "$FAKE/pauses"\nexec "${0%%/*}/../android-bin/pass" "$1"\n' > "$work/bin/sleep"
# While $FAKE/hold is there, a walk stands still where a fake calls `held`. While $FAKE/no-time is there, no limit comes nearer.
printf '#!/bin/bash\nwhile [[ -e $FAKE/hold ]]; do /bin/sleep 0.05; done\n' > "$work/android-bin/held"
cat > "$work/android-bin/pass" << 'END'
#!/bin/bash
[[ ! -e $FAKE/no-time ]] || exec /bin/sleep 0.05
part=
[[ $1 != *.* ]] || part=${1#*.}
part=${part}00
echo $(($(< "$FAKE/clock") + ${1%%.*} * 100 + 10#${part:0:2})) > "$FAKE/clock"
END

cat > "$work/android-bin/settings" << 'END'
#!/bin/bash
file=$FAKE/settings/$3
[[ $1 == get || -e $FAKE/data/talkover-before ]] || touch "$FAKE/unsafe" # a change before the old values are written
[[ $FAKE_MODE != get-fails || "$1 $3" != "get enabled_accessibility_services" ]] || exit 1
case $1 in
  get) if [[ -e $file ]]; then cat "$file"; else echo null; fi ;;
  delete) [[ ! -e $file ]] || mv "$file" "$FAKE/deleted" ;;
  put)
    # Android writes the list once more, over the first try to put it back.
    if [[ $FAKE_MODE == writes-late && -e $FAKE/swipes && ! -e $FAKE/late && $3 == enabled_accessibility_services ]]; then
      touch "$FAKE/late"
    elif [[ $FAKE_MODE == uninstalled ]]; then
      echo "${4/com.example\/.Other/}" > "$file"
    elif [[ $FAKE_MODE == forgets-about && $3 == enabled* && ! -e $FAKE/forgot ]]; then # Android does not know the helper yet
      touch "$FAKE/forgot"
      echo "$4" | sed 's/dev.talkover[^:]*:*//' > "$file"
    else
      echo "$4" > "$file"
    fi ;;
esac
END

cat > "$work/android-bin/pm" << 'END'
#!/bin/bash
[[ $FAKE_MODE != pm-gone ]] || exit 1
case $1 in
  path) echo "package:$FAKE/installed.apk" ;;
  set-permission-flags) echo "$1" >> "$FAKE/pm"; echo USER_FIXED > "$FAKE/flags" ;;
  clear-permission-flags) echo "$1" >> "$FAKE/pm"; echo USER_SENSITIVE > "$FAKE/flags" ;;
esac
END

printf '#!/bin/bash\nif (($# == 0)); then /sbin/md5 -q; elif [[ -e $1 ]]; then /sbin/md5 -r "$1"; fi\n' > "$work/android-bin/md5sum"
printf '#!/bin/bash\nshift\nexec "$@"\n' > "$work/android-bin/timeout"
# The app runs, unless $FAKE/gone is there, or only its second process.
cat > "$work/android-bin/ps" << 'END'
#!/bin/bash
[[ $1 == -A ]] || exec /bin/ps "$@"
echo asked >> "$FAKE/ps"
[[ $FAKE_MODE != no-answer ]] || exit 127
printf '%s\n' NAME init com.example.app2 com.example
[[ $FAKE_MODE == own-only ]] || echo dev.talkover.helper
[[ $FAKE_MODE != second-process ]] || echo com.example.app:player
[[ -e $FAKE/gone ]] || echo com.example.app
END
printf '#!/bin/bash\n[[ $FAKE_MODE != no-picture ]] || exit 1\n[[ $FAKE_MODE == moves ]] && echo $RANDOM || echo still\n' > "$work/android-bin/screencap"
printf '#!/bin/bash\n[[ $FAKE_MODE == *-standard ]] && echo "  launchMode=LAUNCH_MULTIPLE flags=0x1" || echo "  launchMode=LAUNCH_SINGLE_TASK flags=0x1"\n' > "$work/android-bin/cmd"
sed -i '' '2s/^/pass 0.01; [[ $FAKE_MODE != covered ]] || echo com.android.permissioncontroller > "$FAKE\/top"; /' "$work/android-bin/screencap"
cat > "$work/android-bin/am" << 'END'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE/am"
[[ "$*" != *com.android.chrome* && $FAKE_MODE != chrome* ]] || {
  echo com.android.chrome > "$FAKE/top"; echo com.android.chrome > "$FAKE/front"
  [[ $FAKE_MODE != chrome-slow-am ]] || held
  [[ $FAKE_MODE != *first-run* ]] && screen=org.chromium.chrome.browser.ChromeTabbedActivity || screen=org.chromium.chrome.browser.firstrun.FirstRunActivity
  printf 'Status: ok\nLaunchState: COLD\nActivity: com.android.chrome/%s\nComplete\n' $screen
  exit
}
[[ $FAKE_MODE != no-app ]] || { echo "Error: Activity not started, unable to resolve Intent { act=android.intent.action.VIEW dat=$6 flg=0x10000000 }"; echo "Starting: Intent { dat=${6//#/%23} }"; echo "Error: no app for $6"; exit 1; }
[[ $FAKE_MODE != running* ]] || echo "Warning: Activity not started, intent has been delivered to currently running top-most instance."
[[ $FAKE_MODE == no-front || $FAKE_MODE == late-front ]] || echo com.example.app > "$FAKE/top"
[[ $FAKE_MODE != silent-am ]] || { echo "Starting: Intent"; exit 124; }
[[ $FAKE_MODE != no-activity ]] || { printf 'Starting: Intent { dat=%s }\nStatus: ok\n' "$6"; exit; }
[[ $FAKE_MODE != brought* ]] || echo "Warning: Activity not started, its current task has been brought to the front"
[[ $FAKE_MODE != new-chooser ]] || { echo com.android.intentresolver > "$FAKE/top"; printf 'Status: ok\nActivity: com.android.intentresolver/.ResolverActivity\n'; exit; }
[[ $FAKE_MODE != chooser ]] || { echo android > "$FAKE/top"; printf 'Status: ok\nActivity: android/com.android.internal.app.ResolverActivity\n'; exit; }
printf 'Status: ok\nLaunchState: COLD\nActivity: com.example.app/.Main\nComplete\n'
END
printf '#!/bin/bash\ncase $1 in *sdk) cat "$FAKE/sdk" ;; *) cat "$FAKE/release" ;; esac\n' > "$work/android-bin/getprop"
# A run that was killed can hold it a moment longer, on a busy Mac; one from another Mac keeps it. The first try on a
# device fails, so that there has to be a second one.
printf '#!/bin/bash\n[[ -e $FAKE/asked-lock ]] || { touch "$FAKE/asked-lock"; exit 1; }\n[[ -e $FAKE/other-mac ]] && most=0 || most=30\nexec /usr/bin/lockf -s -t $most "$2"\n' > "$work/android-bin/flock"
printf '#!/bin/bash\nls "$FAKE/data" >> "$FAKE/synced"; echo . >> "$FAKE/synced"\n' > "$work/android-bin/sync"
# The pauses of device.sh take no time. In the one of 3 Android writes its settings: what is there then. In that of 0.5
# uinput has to end.
cat > "$work/android-bin/sleep" << 'END'
#!/bin/bash
case $1 in
  3) cat "$FAKE/data/talkover-before" "$FAKE/settings/tts_default_synth" "$FAKE/flags" > "$FAKE/pause" ;;
  0.5) for try in {1..40}; do [[ ! -e $FAKE/uinput-ended ]] || break; /bin/sleep 0.05; done ;;
esac
END

# The app: a line per element with its top, its words, its hint and its package. $FAKE/at is where TalkBack is.
cat > "$work/android-bin/uinput" << 'END'
#!/bin/bash
rm -f "$FAKE/uinput-ended" # of a walk before
notes=$FAKE/notes
note() { echo "{\"at\":$1,$2}" >> "$notes"; }
go() { # to an element; mark=true: the one of before, drawn at another place
  IFS='|' read -r top words hint app _ <<< "$(sed -n "$1p" "$FAKE/app")"
  [[ $1 == "$(< "$FAKE/at")" ]] && same=true || same=false
  echo $1 > "$FAKE/at"
  page=
  [[ $app != com.android.chrome ]] || page=',"page":false'
  [[ $app != page ]] || app=com.android.chrome page=",\"page\":true,\"words\":\"$([[ -e $FAKE/words-$1 ]] && cat "$FAKE/words-$1" || echo "${words%%. *}")\""
  [[ $app != lost && ${FAKE_GONE:-0} != $(grep -c . "$FAKE/swipes") ]] || app=com.android.chrome page=',"page":null'
  [[ ! -e $FAKE/says-early-$1 ]] || cat "$FAKE/says-early-$1" >> "$notes"
  [[ ! -e $FAKE/says-before-$1 ]] || { cat "$FAKE/says-before-$1" >> "$notes"; words=; }
  frame="{\"x\":21,\"y\":$top,\"width\":210,\"height\":100}"
  [[ $FAKE_MODE != *second-low || $1 != 2 ]] || frame=${frame/:100\}/:60\}}
  [[ $top != - ]] || frame=null
  for same in $same ${FAKE_MODE:+$([[ $FAKE_MODE != *focus-twice ]] || echo true)}; do
    note 600 "\"made\":550,\"type\":\"focus\",\"package\":\"${app:-com.example.app}\",\"same\":$same,\"element\":${mark:-$same},\"frame\":$frame$page"
  done
  [[ ! -e $FAKE/says-first-$1 ]] || cat "$FAKE/says-first-$1" >> "$notes"
  [[ -z $words ]] || note 600 "\"type\":\"speech\",\"text\":\"$words\""
  [[ -z $hint ]] || note 900 "\"type\":\"speech\",\"text\":\"$hint\""
  [[ ! -e $FAKE/says-$1 ]] || cat "$FAKE/says-$1" >> "$notes"
  [[ ! -e $FAKE/says-later-$1 ]] || cat "$FAKE/says-later-$1" >> "$FAKE/later"
}
low() { # the element of before is drawn again further down, and said again
  note 600 '"type":"focus","package":"com.example.app","same":false,"element":true,"frame":{"x":21,"y":700,"width":210,"height":100}'
  note 600 "\"type\":\"speech\",\"text\":\"$1\""
}
forward() { # as the screen is turned, and as it reads
  local way
  case $(< "$FAKE/rotation") in
    0) way='3,53,2500,3,54,5500' ;;
    1) way='3,53,4500,3,54,2500' ;;
    3) way='3,53,5500,3,54,7499' ;;
  esac
  if [[ -e $FAKE/rtl ]]; then [[ $line != *"3,57,1,$way"* ]]; else [[ $line == *"3,57,1,$way"* ]]; fi
}
edge=
while read -r line; do
  [[ $line == *'"events":[3,47'* ]] || continue
  echo swipe >> "$FAKE/swipes"
  at=$(< "$FAKE/at") last=$(grep -c . "$FAKE/app")
  [[ ! -e $FAKE/later ]] || { cat "$FAKE/later" >> "$notes"; mv "$FAKE/later" "$FAKE/was-later"; }
  [[ $FAKE_MODE != hint-before || $at != 2 ]] || { note 480 '"type":"speech","text":" "'; note 490 '"type":"speech","text":"Double-tap to activate"'; }
  note 500 '"type":"down"'
  [[ $FAKE_MODE != late-hint-drawn || $at != 2 ]] || note 510 '"made":505,"type":"focus","package":"com.example.app","same":false,"element":true,"frame":{"x":21,"y":240,"width":210,"height":100}'
  [[ $FAKE_MODE != touch ]] || note 500 '"type":"explore"'
  [[ $FAKE_MODE != late-hint* || $at != 2 ]] || note 520 '"type":"speech","text":"Double-tap to activate"'
  [[ $FAKE_MODE != late-words* || ! -s $FAKE/was-later || $at != 3 || -e $FAKE/said ]] || { touch "$FAKE/said"; note 520 '"type":"speech","text":"C"'; }
  [[ $FAKE_MODE != early-words || $at != 2 ]] || note 580 '"type":"speech","text":"To pay"'
  [[ $FAKE_MODE != late-start || $(grep -c . "$FAKE/swipes") != 1 ]] || note 500 '"type":"speech","text":"Remove milk"'
  echo false > "$FAKE/round"
  forward && to=$((at + 1)) || to=$((at - 1))
  if ((to > at)); then
    if [[ :${FAKE_STILL-}: == *:$(grep -c . "$FAKE/swipes"):* || $FAKE_MODE == no-element-none || $FAKE_MODE == no-element-one && $at == 1 ]]; then :
    elif [[ $FAKE_MODE == slow-scroll && $at == 2 && ! -e $FAKE/slow ]]; then touch "$FAKE/slow"
    elif [[ $FAKE_MODE == late-move* && $at == ${FAKE_LATE:-2} && ! -e $FAKE/slow ]]; then
      touch "$FAKE/slow"
      notes=$FAKE/later; go $((at + 1)); notes=$FAKE/notes
    elif [[ $FAKE_MODE == late-row && $at == 2 && ! -e $FAKE/slow ]]; then
      touch "$FAKE/slow"
      notes=$FAKE/later
      note 600 '"type":"focus","package":"com.example.app","same":false,"frame":{"x":21,"y":700,"width":210,"height":100}'
      go 3; notes=$FAKE/notes
      sed -i '' '2s/"same":false/"same":false,"view":true/' "$FAKE/later"
    elif [[ $FAKE_MODE == late-words && $at == 2 && ! -e $FAKE/slow ]]; then
      touch "$FAKE/slow"
      notes=$FAKE/later; go 3; notes=$FAKE/notes
      sed -i '' '/speech/d' "$FAKE/later"
    elif [[ $FAKE_MODE == two-late && $at == 2 && ! -e $FAKE/slow ]]; then
      touch "$FAKE/slow"
      notes=$FAKE/later; go 3; go 4; notes=$FAKE/notes
    elif [[ $FAKE_MODE == late-scroll && $at == 2 && ! -e $FAKE/slow ]]; then
      touch "$FAKE/slow"
      notes=$FAKE/later
      note 600 '"type":"focus","package":"com.example.app","same":false,"element":false,"frame":{"x":21,"y":700,"width":210,"height":100}'
      mark=true go 3; notes=$FAKE/notes
    elif [[ $FAKE_MODE == late-drawn && $at == 2 && ! -e $FAKE/slow ]]; then
      touch "$FAKE/slow"
      notes=$FAKE/later; go 3; low "Pay. Button"; notes=$FAKE/notes
    elif [[ $FAKE_MODE == drawn-low-still && $(grep -c . "$FAKE/swipes") == 5 ]]; then :
    elif [[ $FAKE_MODE == jump* && $at == 2 ]]; then go 4; edge=
    elif [[ $FAKE_MODE == stuck && $at == 5 || $FAKE_MODE == stuck-app && $at == 2 ]]; then :
    elif [[ $FAKE_MODE == *skips-always && $at == 2 ]]; then go ${FAKE_SKIP:-4}; edge=
    elif [[ $FAKE_MODE == *skips-first && $at == 2 && ! -e $FAKE/slow ]]; then touch "$FAKE/slow"; go ${FAKE_SKIP:-4}; edge=
    elif [[ $FAKE_MODE == no-element-late && $at == 0 ]]; then notes=$FAKE/later; go 1; notes=$FAKE/notes
    elif [[ $FAKE_MODE == no-element-third && $at == 0 ]]; then go 3; edge=
    elif [[ $FAKE_MODE == no-element-[lt]* && $at == 0 ]]; then go 2; edge=
    elif ((to <= last)); then
      go $to; edge=
      [[ $FAKE_MODE != says-again ]] || { notes=$FAKE/later; go $to; notes=$FAKE/notes; }
    elif [[ -z $edge ]]; then
      edge=1
      [[ $FAKE_MODE != last-words ]] || { note 600 '"type":"speech","text":"No next item"'; echo '{"at":700,"type":"speech","text":"No next item"}' >> "$FAKE/later"; }
      [[ $FAKE_MODE != named-again* ]] || note 600 '"type":"focus","package":"com.example.app","same":true,"frame":{"x":21,"y":500,"width":210,"height":100}'
    else echo true > "$FAKE/round"; go 1; edge=
    fi
  elif [[ :${FAKE_STILL-}: == *:$(grep -c . "$FAKE/swipes"):* ]]; then :
  elif [[ ( $FAKE_MODE == slow-back || $FAKE_MODE == no-element-low ) && $at == 2 && ! -e $FAKE/slow ]]; then touch "$FAKE/slow"
  elif [[ $FAKE_MODE == late-back* && $at == 2 && $(grep -c . "$FAKE/swipes") -le 3 ]]; then notes=$FAKE/later; go 1; notes=$FAKE/notes
  elif [[ $FAKE_MODE == late-round && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then notes=$FAKE/later; go $last; notes=$FAKE/notes
  elif [[ $FAKE_MODE == app-moves* && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then notes=$FAKE/later; go 2; notes=$FAKE/notes
  elif [[ $FAKE_MODE == no-element-none || $FAKE_MODE == no-element-one && $at == 1 ]]; then :
  elif [[ ( $FAKE_MODE == no-element-third || $FAKE_MODE == no-element-late ) && $(grep -c . "$FAKE/swipes") == 4 ]]; then :
  elif [[ $FAKE_MODE == no-element-twice && $at == 2 && $(grep -c . "$FAKE/swipes") =~ ^(3|6)$ ]]; then :
  elif [[ $FAKE_MODE == round-list && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then notes=$FAKE/later; go 4; notes=$FAKE/notes
  elif [[ $FAKE_MODE == drawn-low* && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then
    notes=$FAKE/later; low "Basket. Heading"; notes=$FAKE/notes
  elif [[ $FAKE_MODE == drawn-silent && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then
    notes=$FAKE/later; note 600 '"type":"focus","package":"com.example.app","same":false,"element":true,"frame":{"x":21,"y":120,"width":210,"height":100}'; notes=$FAKE/notes
  elif [[ $FAKE_MODE == drawn-row && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then
    notes=$FAKE/later; note 600 '"type":"focus","package":"com.example.app","same":false,"view":true,"frame":{"x":21,"y":120,"width":210,"height":100}'; notes=$FAKE/notes
  elif [[ $FAKE_MODE == made-anew && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then
    notes=$FAKE/later; note 600 '"type":"focus","package":"com.example.app","same":false,"frame":{"x":21,"y":100,"width":210,"height":100}'; notes=$FAKE/notes
  elif [[ $FAKE_MODE == there-and-back && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then notes=$FAKE/later; go 2; go 1; notes=$FAKE/notes
  elif [[ $FAKE_MODE == round-again && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then
    notes=$FAKE/later; go $last; notes=$FAKE/notes; edge=1
  elif [[ $FAKE_MODE == drawn-again && $at == 1 && $(grep -c . "$FAKE/swipes") == 4 ]]; then
    notes=$FAKE/later; echo 0 > "$FAKE/at"; go 1; notes=$FAKE/notes
  elif ((to >= 1)); then go $to; edge=
  elif [[ -z $edge ]]; then edge=1
  else go $last; edge=
  fi
  note 800 '"type":"up"'
done
touch "$FAKE/uinput-ended"
[[ $FAKE_MODE != uinput-hangs ]] || { trap '' TERM; while :; do /bin/sleep 1; done; }
END

cat > "$work/android-bin/dumpsys" << 'END'
#!/bin/bash
[[ -e $FAKE/no-time ]] || echo $(($(< "$FAKE/clock") + 1)) > "$FAKE/clock" # so that a loop without a pause ends too
now_at() { # where the element of TalkBack is now: the last field of its line, or as its note had it
  IFS='|' read -r top _ _ _ now <<< "$(sed -n "$(< "$FAKE/at")p" "$FAKE/app" 2> /dev/null)"
  [[ $now != none && -n $top ]] || { echo null; return; }
  echo "{\"x\":21,\"y\":${now:-${top/-/0}},\"width\":210,\"height\":$((${now:-1} == 0 ? 0 : 100))}"
}
case $1 in
  package)
    [[ $2 != com.android.chrome ]] || { printf '    versionName=149.0.1\n    versionName=83.0\n'; exit; }
    [[ $FAKE_MODE == no-talkback ]] || echo '    versionName=17.0'
    echo "  android.permission.POST_NOTIFICATIONS: granted=false, flags=[ $(< "$FAKE/flags")]" ;;
  power) [[ $FAKE_MODE == asleep ]] && echo mWakefulness=Asleep || echo mWakefulness=Awake ;;
  activity)
    [[ $FAKE_MODE != late-front || $(< "$FAKE/clock") -lt 160 ]] || echo com.example.app > "$FAKE/top"
    [[ $2 == service ]] || { echo "  topResumedActivity=ActivityRecord{1 u0 $(< "$FAKE/top")/.Main t1}"; exit; }
    [[ $(< "$FAKE/settings/enabled_accessibility_services") == *dev.talkover.helper* ]] || { echo "No services match"; exit; }
    echo "SERVICE dev.talkover.helper/.Reader"
    case $4 in
      about)
        echo asked >> "$FAKE/about"
        [[ $FAKE_MODE != helper-never && ( $FAKE_MODE != helper-late || $(grep -c . "$FAKE/about") -gt 40 ) ]] || exit 0
        [[ -e $FAKE/rtl ]] && rtl=true || rtl=false
        echo "    {\"android\":\"17\",\"talkback\":\"17.0\",\"density\":${FAKE_DENSITY:-2},\"rotation\":$(< "$FAKE/rotation"),\"rtl\":$rtl,\"n\":0}"
        [[ $FAKE_MODE != forgets-on || -e $FAKE/forgot ]] ||
          { touch "$FAKE/forgot"; sed -i '' 's/dev.talkover[^:]*:*//' "$FAKE/settings/enabled_accessibility_services"; } ;;
      on)
        echo asked >> "$FAKE/on"
        [[ $FAKE_MODE != slow-far-late || $(< "$FAKE/clock") -ge 600 ]] || { echo '{"on":false}'; exit; }
        if [[ $FAKE_MODE == on-empty* && $(grep -c . "$FAKE/swipes") -ge 3 && ! -e $FAKE/answered ]]; then
          [[ $FAKE_MODE != on-empty-once ]] || touch "$FAKE/answered"
          exit
        fi
        if [[ $FAKE_MODE == never-on || $FAKE_MODE == goes-off && $(grep -c . "$FAKE/swipes") -ge 3 ||
          $FAKE_MODE == on-late && $(grep -c . "$FAKE/on") -le 3 ]]; then echo '{"on":false}'; else echo '{"on":true}'; fi ;;
      voice) echo "$5" > "$FAKE/voice" ;;
      captions) cat "$FAKE/swipes" 2> /dev/null | grep -c . >> "$FAKE/captions" ;;
      page) # each time the next line of the file, and at the end the last one again
        echo "$5" >> "$FAKE/pages"
        # What came over the page after the first swipe.
        [[ ! -e $FAKE/swipes || ! -e $FAKE/page-later ]] || { mv "$FAKE/page-later" "$FAKE/page"; echo first > "$FAKE/pages"; }
        sed -n "$(grep -c . "$FAKE/pages")p" "$FAKE/page" | grep . || tail -1 "$FAKE/page" ;;
      tree)
        echo "$5 $6" >> "$FAKE/trees"
        if [[ $FAKE_MODE == *one-tree && -e $FAKE/tree-1 ]]; then grep -v Bread "$FAKE/tree"
        elif [[ $FAKE_MODE == *scrolled && ! -e $FAKE/tree-1 ]]; then sed '/Milk/s/"y":330/"y":331/' "$FAKE/tree"
        else cat "$FAKE/tree" 2> /dev/null; fi
        touch "$FAKE/tree-1" ;;
      wait | round)
        if [[ $6 == start && ! -s $FAKE/notes ]]; then
          at=1
          [[ $FAKE_MODE != late-start && $FAKE_MODE != late-back ]] || at=2
          [[ $FAKE_MODE != slow-back ]] || at=3
          [[ $FAKE_MODE != slow-far* ]] || at=$(grep -c . "$FAKE/app")
          [[ $FAKE_MODE != no-element* ]] || at=0
          [[ $FAKE_MODE != in-page* ]] || at=3
          at=${FAKE_START:-$at}
          echo $at > "$FAKE/at"
          [[ $at != 0 ]] || { echo '{"at":1,"type":"speech","text":"TalkBack on"}' | tee "$FAKE/notes"; echo '{"type":"now","at":2000,"n":1}'; exit; }
          IFS='|' read -r top words hint app _ <<< "$(sed -n ${at}p "$FAKE/app")"
          printf '%s\n' '{"at":1,"type":"speech","text":"TalkBack on"}' \
            "{\"at\":1,\"type\":\"focus\",\"package\":\"$([[ $app == *[cp][ha][rg]* ]] && echo com.android.chrome || echo com.example.app)\",\"page\":$([[ $app == page ]] && echo true || echo false),\"same\":false,\"frame\":{\"x\":21,\"y\":$top,\"width\":210,\"height\":100}}" \
            "{\"at\":2,\"type\":\"speech\",\"text\":\"$words\"}" > "$FAKE/notes"
        fi
        while ((SECONDS < 20)); do # until the swipe has arrived
          new=$(tail -n +$(($5 + 1)) "$FAKE/notes")
          [[ $6 == start || $new == *'"up"'* ]] && break
          /bin/sleep 0.05
        done
        if [[ $FAKE_MODE == slow-name && $new == *Remove* && $(grep -c . "$FAKE/swipes") -ge 5 && ! -e $FAKE/slow ]]; then
          touch "$FAKE/slow"
          grep -v speech <<< "$new"
          echo "{\"type\":\"now\",\"at\":2000,\"n\":$(grep -c . "$FAKE/notes"),\"round\":false,\"rotation\":0,\"front\":\"com.example.app\",\"more\":true,\"unsaid\":true}"
          exit
        fi
        if [[ $FAKE_MODE == more-cut && $new == *Remove* && $(grep -c . "$FAKE/swipes") -ge 5 && $(grep -c . "$FAKE/cuts") -lt 5 ]]; then
          echo cut >> "$FAKE/cuts"
          (($(grep -c . "$FAKE/cuts") % 2)) || echo '{"type":"now","at":2000,"n":1,"more":true}'
          exit
        fi
        if [[ $FAKE_MODE == more-stopped && -e $FAKE/swipes ]]; then # a Ctrl-C while the walk waits for a name
          echo asked >> "$FAKE/asked-more"
          kill -TERM "$(ps -o ppid= -p "$(cut -d ' ' -f 1 "$FAKE/adb-pids")")"
          echo '{"type":"now","at":2000,"n":1,"more":true}'
          exit
        fi
        echo "$new"
        [[ $FAKE_MODE != slow && $FAKE_MODE != slow-far* ]] || pass 0.3
        [[ ! -e $FAKE/trees ]] || held # after the line of the first element
        if [[ $FAKE_MODE == cut-off && ! -e $FAKE/slow ]]; then touch "$FAKE/slow"; exit; fi
        if [[ $FAKE_MODE == cut-page && $new == *"Order. Link"* && ! -e $FAKE/slow ]]; then touch "$FAKE/slow"; exit; fi
        round=false
        [[ $4 == wait ]] || round=$(< "$FAKE/round")
        [[ $FAKE_MODE != turns || $(grep -c . "$FAKE/swipes") -lt 5 ]] || echo 1 > "$FAKE/rotation"
        echo "{\"type\":\"now\",\"at\":2000,\"n\":$(grep -c . "$FAKE/notes"),\"round\":$round,\"frame\":$(now_at),\"more\":$([[ $FAKE_MODE == more-always* ]] && echo true || echo false),\"unsaid\":$([[ $FAKE_MODE == *unsaid ]] && echo true || echo false),\"rotation\":$(< "$FAKE/rotation"),\"front\":\"$(< "$FAKE/front")\"}" ;;
    esac ;;
esac
exit 0
END
chmod +x "$work"/bin/* "$work"/android-bin/*
export PATH=$work/bin:$PATH
talkover=$work/repo/bin/talkover

whole() { echo $failed > "$here.whole"; } # the last line of every group: without it the group ended too early

check() { # prints how the command just before it went
  if (($? == 0)); then
    echo "ok    $1"
  else
    echo "FAIL  $1"
    sed 's/^/      stderr: /' "$here/err"
    failed=1
  fi
}

fresh() { # a new device with another service on, and an app of three elements
  FAKE=$(/usr/bin/mktemp -d "$work/device.XXXXXX")
  mkdir "$FAKE/settings" "$FAKE/data"
  echo 0 > "$FAKE/clock"
  echo com.google.android.tts > "$FAKE/settings/tts_default_synth"
  echo com.example/.Other > "$FAKE/settings/enabled_accessibility_services"
  echo 1 > "$FAKE/settings/accessibility_enabled"
  echo USER_SENSITIVE > "$FAKE/flags"
  echo 37 > "$FAKE/sdk"
  echo 17 > "$FAKE/release"
  echo 0 > "$FAKE/rotation"
  echo com.example.app > "$FAKE/front"
  echo com.example.app > "$FAKE/top"
  printf '%s\tdevice\n' $D > "$FAKE/devices"
  printf '%s\n' '100|Basket. Heading' '220|Remove milk. Button|Double-tap to activate' '340|Pay. Button|Double-tap to activate' > "$FAKE/app"
  remember
}
state() { (cd "$FAKE" && ls settings; grep -r . settings; ls data; cat flags); }
remember() { state > "$here/before"; }
as_before() { state | cmp -s - "$here/before"; }
setting() { cat "$FAKE/settings/$1"; }
said() { grep -q -F -- "$1" "$here/err"; }
item() { echo "{\"type\":\"TextView\",\"label\":\"$1\",\"identifier\":\"\",\"frame\":{\"x\":0,\"y\":$2,\"width\":100,\"height\":40}}"; } # of the tree
walk() { "$talkover" walk --udid $D "$@" > "$here/out" 2> "$here/err"; }
lines() { jq -c "$@" "$here/out"; }
wait_for() {
  local end=$((SECONDS + 120)) # for a busy Mac
  until "$@"; do
    ((SECONDS < end)) || return 1
    /bin/sleep 0.05
  done
}
free() { lockf -s -k -n -t 0 "$FAKE/talkover-android-$D.lock" true; }
seconds() { echo $(($(< "$FAKE/clock") / 100)); } # on the clock of run.sh
own_group=(/usr/bin/perl -e 'setpgrp; exec @ARGV') # for a signal to the whole group, like Ctrl-C
hold() { touch "$FAKE/hold"; }
no_time() { touch "$FAKE/no-time"; }
go_on() { rm -f "$FAKE/hold" "$FAKE/no-time"; }
started() { grep -q '"step"' "$here/out"; }
start_walk() { # a walk that stands still after its first element until `go_on`
  : > "$here/out"
  hold
  "${own_group[@]}" "$talkover" walk --udid $D "$@" > "$here/out" 2> "$here/err" &
  pid=$!
  wait_for started
}

break_off() { # the device goes down in the middle of a walk: device.sh is gone, and the old values are still there
  fresh
  start_walk && kill -9 $pid $(cat "$FAKE/adb-pids")
  { go_on; wait $pid; } 2> /dev/null
  wait_for free # a program that the walk had started can live a moment longer, and has the lock
  [[ -e $FAKE/data/talkover-before ]] && ! as_before
}

doctor() { "$talkover" doctor --udid $D > "$here/out" 2> "$here/err" && [[ ! -e $FAKE/data/talkover-before ]]; }

goes_back() {
  fresh
  walk && as_before && [[ ! -e $FAKE/unsafe && -e $FAKE/uinput-ended ]]
  check "after a walk, and the old values were written before anything changed"
  [[ $(tr '\n' ' ' < "$FAKE/pause") == "com.example/.Other 1 com.google.android.tts yes com.google.android.tts USER_SENSITIVE " &&
    $(tr '\n' ' ' < "$FAKE/synced") == "talkover-before . . " ]]
  check "the old values stay until Android had time to write its settings, because the power can go right after a walk"
  fresh
  mv "$FAKE/settings" "$FAKE/not-set" && mkdir "$FAKE/settings" && remember
  walk && as_before
  check "after a walk, on a device where none of it was ever set"
  fresh
  : > "$FAKE/settings/enabled_accessibility_services" && echo 0 > "$FAKE/settings/accessibility_enabled" && remember
  walk && as_before
  check "after a walk, on a device where the last service was turned off"
  fresh
  FAKE_MODE=get-fails walk
  [[ $? == 1 ]] && as_before && [[ ! -e $FAKE/swipes ]]
  check "when an old value cannot be read: nothing is changed, exit 1"
  whole
}

old_values() {
  break_off && : > "$FAKE/data/talkover-before" && doctor &&
    [[ ! -e $FAKE/settings/tts_default_synth && $(setting enabled_accessibility_services) == com.example/.Other:com.google* ]]
  check "from a file that is not whole only the helper goes, and other services stay"
  break_off && FAKE_MODE=uninstalled doctor && [[ $(setting tts_default_synth) == com.google.android.tts ]]
  check "also when a service of the old list is gone from the device"
  break_off && echo com.new.voice > "$FAKE/settings/tts_default_synth" && doctor &&
    [[ $(setting tts_default_synth) == com.new.voice && $(setting enabled_accessibility_services) == com.example/.Other ]] &&
    break_off && echo com.new/.Service > "$FAKE/settings/enabled_accessibility_services" && doctor && [[
      $(setting tts_default_synth) == com.google.android.tts && $(setting enabled_accessibility_services) == com.new/.Service ]]
  check "not what a person has set by hand since"
  whole
}

reader=dev.talkover.helper/.Reader talkback=com.google.android.marvin.talkback/.TalkBackService

by_hand() {
  break_off && echo com.example/.Other:$talkback > "$FAKE/settings/enabled_accessibility_services" && doctor && as_before
  check "TalkBack goes off, also when the helper was taken off the device"
  break_off && echo com.example/.Other:$reader:$talkback:com.new/.Service > "$FAKE/settings/enabled_accessibility_services" &&
    doctor && [[ $(setting enabled_accessibility_services) == com.example/.Other:com.new/.Service ]]
  check "a service that a person has added since stays on"
  break_off && { echo com.example/.Other:$talkback; echo 1; echo com.google.android.tts; echo no; } > "$FAKE/data/talkover-before" &&
    echo com.example/.Other:$reader > "$FAKE/settings/enabled_accessibility_services" && doctor &&
    [[ $(setting enabled_accessibility_services) == com.example/.Other ]]
  check "TalkBack that a person has turned off since stays off"
  break_off && mv "$FAKE/data/talkover-before" "$FAKE/lost" && doctor &&
    grep -q "put back now" "$here/out" && [[ ! -e $FAKE/settings/tts_default_synth && $(setting enabled_accessibility_services) != *helper* ]]
  check "doctor sees a broken run also when the old values are lost"
  break_off && mv "$FAKE/data/talkover-before" "$FAKE/lost" && echo com.new.voice > "$FAKE/settings/tts_default_synth" && doctor &&
    grep -q "put back now" "$here/out" && [[ $(setting tts_default_synth) == com.new.voice && $(setting enabled_accessibility_services) != *helper* ]]
  check "also when a person has chosen another engine since"
  break_off && mv "$FAKE/data/talkover-before" "$FAKE/lost" && echo $reader > "$FAKE/settings/enabled_accessibility_services" && doctor &&
    [[ $(setting accessibility_enabled) == 0 && ! -e $FAKE/settings/enabled_accessibility_services ]]
  check "also when a person has turned TalkBack off since: then no service is on"
  break_off && echo $reader:$talkback > "$FAKE/settings/enabled_accessibility_services" && doctor &&
    [[ $(setting accessibility_enabled) == 0 && ! -e $FAKE/settings/enabled_accessibility_services ]]
  check "the switch goes off when a person has turned the other service off since"
  whole
}

by_hand_again() {
  break_off && echo com.new.voice > "$FAKE/settings/tts_default_synth" &&
    echo com.example/.Other:$talkback > "$FAKE/settings/enabled_accessibility_services" && doctor &&
    [[ $(setting tts_default_synth) == com.new.voice && $(setting enabled_accessibility_services) == com.example/.Other ]]
  check "TalkBack goes off, also when nothing of the helper is left in the settings"
  break_off && ! FAKE_MODE=pm-gone doctor && [[ -e $FAKE/data/talkover-before && $(cat "$FAKE/flags") == USER_FIXED ]] && doctor && as_before
  check "a device that goes down while it puts things back keeps the old values"
  fresh
  start_walk && mv "$FAKE/data/talkover-before" "$FAKE/lost"
  go_on
  wait $pid && as_before
  check "the old values are known until the end of a walk, also when their file is lost"
  break_off && mv "$FAKE/data/talkover-before" "$FAKE/lost" && walk &&
    [[ ! -e $FAKE/settings/tts_default_synth && $(setting enabled_accessibility_services) != *helper* ]]
  check "when the old values are lost, the helper is not taken for one"
  whole
}

other_services() {
  fresh
  echo com.google.android.marvin.talkback/.SelectToSpeakService > "$FAKE/settings/enabled_accessibility_services" && remember
  start_walk && list=$(setting enabled_accessibility_services)
  go_on
  wait $pid && as_before && [[ $list == *:com.google.android.marvin.talkback/com.google.android.marvin.talkback.TalkBackService ]]
  check "Select to Speak is not taken for TalkBack"
  fresh
  /usr/bin/perl -e 'open F, "<", "$ENV{FAKE}/data"; flock F, 2; open G, ">", "$ENV{FAKE}/other-mac"; sleep 600' "$FAKE" &
  other=$!
  wait_for test -e "$FAKE/other-mac"
  walk
  [[ $? == 1 ]] && as_before && said "A run from another Mac or another user is up on this device." && [[ ! -e $FAKE/installed.apk ]]
  check "exit 1: a run from another Mac is up, and its helper is not replaced"
  cp "$TALKOVER_BUILD_DIR/android/helper.apk" "$FAKE/installed.apk"
  walk
  [[ $? == 1 ]] && as_before && said "A run from another Mac or another user is up" && ! said "did not go back"
  check "exit 1: the same, with the right helper on the device"
  kill $other
  whole
}

broken_off() {
  fresh
  start_walk && [[ $(setting tts_default_synth) == dev.talkover.helper ]] && kill -INT -$pid
  go_on
  wait $pid
  [[ $? == 1 ]] && as_before && [[ $(lines -r 'select(.type == "end") | .message') == "The walk was stopped." ]]
  check "after a Ctrl-C, which reaches the whole group: with an end line, exit 1"
  fresh
  start_walk && ! as_before && kill -9 $pid && kill -TERM "$(cut -d ' ' -f 2 "$FAKE/adb-pids")" && killed=yes
  { go_on; wait $pid; } 2> /dev/null
  [[ ${killed-} == yes ]] && wait_for as_before
  check "after kill -9: device.sh does it by itself, also when its shell is told to stop"
  fresh
  start_walk && ! as_before && kill -9 $(cat "$FAKE/adb-pids")
  go_on
  wait $pid && as_before
  check "when device.sh is gone in the middle: run.sh does it"
  break_off && "$talkover" doctor --udid $D > "$here/out" 2> "$here/err"
  as_before && lines -r 'select(.name == "settings") | .detail' | grep -q "put back now"
  check "by doctor, when the device went down in the middle"
  fresh
  FAKE_MODE=pm-gone walk
  [[ $? == 1 ]] && said "The settings of $D did not go back. Run talkover doctor --udid $D when the device answers again."
  check "when they do not go back: exit 1, and the command to run, as a person types it"
  fresh
  /usr/bin/perl -e 'sleep 600' "$here/" $'\xff\xfe' & # bytes that are no text in UTF-8, over which pgrep -f breaks off on a Mac
  local odd=$! result
  LC_ALL=en_US.UTF-8 FAKE_MODE=uinput-hangs walk && as_before
  result=$?
  kill $odd
  wait $odd 2> /dev/null
  ((result == 0))
  check "when uinput does not end by itself, also while another program has odd bytes in its command"
  break_off && rm "$FAKE/installed.apk" && walk && as_before && [[ ! -e $FAKE/unsafe ]]
  check "by the next walk, before it installs its helper, and with the values from before the broken one"
  whole
}

talkback_goes_off() {
  fresh
  FAKE_MODE=goes-off walk
  [[ $? == 1 ]] && as_before && [[ $(grep -c . "$FAKE/swipes") == 3 ]] && said "TalkBack is not on any more, or gave no answer, so no swipe was made."
  check "when TalkBack goes off in the middle: no more swipe, exit 1"
  fresh
  FAKE_MODE=goes-off walk --text
  [[ $? == 1 && $(tail -1 "$here/out") == "The walk broke off, so this list is not whole: TalkBack is not on any more"* ]]
  check "--text: the list says itself that the walk broke off"
  [[ $(grep -c . "$FAKE/on") == 5 ]] # one before the walk, one before each of the four swipes
  check "a clear off is not asked again"
  fresh
  FAKE_MODE=on-empty walk
  [[ $? == 1 ]] && as_before && [[ $(grep -c . "$FAKE/swipes") == 3 && $(grep -c . "$FAKE/on") == 6 ]] && said "TalkBack is not on any more, or gave no answer, so no swipe was made."
  check "when the question whether TalkBack is on gets no answer twice: the same"
  fresh
  cp -Rp "$work/repo" "$here/" && sed -i '' -E 's/^(helper|talkback)_limit=[0-9]+/\1_limit=1/' "$here/repo/android/run.sh"
  FAKE_MODE=never-on "$here/repo/bin/talkover" walk --udid $D > "$here/out" 2> "$here/err"
  [[ $? == 1 && ! -s $here/out && ! -e $FAKE/swipes ]] && as_before && said "TalkBack did not come on within 1 seconds."
  check "when TalkBack never comes on: no swipe, no line, exit 1"
  fresh
  FAKE_MODE=helper-never "$here/repo/bin/talkover" walk --udid $D > "$here/out" 2> "$here/err"
  [[ $? == 1 && ! -s $here/out && ! -e $FAKE/swipes ]] && as_before && said "The helper did not come on within 1 seconds."
  check "when the helper never answers: the same"
  fresh
  no_time
  FAKE_MODE=never-on "${own_group[@]}" "$talkover" walk --udid $D > "$here/out" 2> "$here/err" &
  pid=$!
  wait_for test -s "$FAKE/on" && kill -INT -$pid && wait_for said "The walk was stopped." && as_before
  check "a Ctrl-C while the walk waits for TalkBack ends it at once"
  whole
}

what_was_set() {
  fresh
  FAKE_MODE=writes-late walk && as_before && [[ -e $FAKE/late ]]
  check "when Android writes its list once more"
  fresh
  walk && [[ $(tr '\n' ' ' < "$FAKE/pm") == "set-permission-flags clear-permission-flags " ]]
  check "the flag that keeps TalkBack's question for a permission away"
  fresh
  echo USER_FIXED > "$FAKE/flags" && remember
  walk && as_before && [[ ! -e $FAKE/pm ]]
  check "not that flag, when a person had refused for good"
  fresh
  echo com.google.android.marvin.talkback/.TalkBackService > "$FAKE/settings/enabled_accessibility_services" && remember
  start_walk && list=$(setting enabled_accessibility_services)
  go_on
  wait $pid && as_before && [[ $list == com.google.android.marvin.talkback/.TalkBackService:dev.talkover.helper/dev.talkover.helper.Reader ]]
  check "TalkBack that was on already: once in the list, and still on"
  fresh
  start_walk && list=$(setting enabled_accessibility_services)
  go_on
  wait $pid && [[ $list == com.example/.Other:dev.talkover.helper/* ]]
  check "another service that was on stays on"
  whole
}

the_lines() {
  fresh
  walk && cat > "$here/expected" << 'END' && diff "$here/out" "$here/expected"
{"type":"start","schemaVersion":1,"runner":"9.9.9","platform":"android","android":"17","talkback":"17.0","bundleId":"com.example.app"}
{"type":"step","schemaVersion":1,"index":1,"utterance":"Basket. Heading","possiblyTruncated":false,"moved":false,"ring":{"x":10.5,"y":50,"width":105,"height":50},"seconds":1.5}
{"type":"step","schemaVersion":1,"index":2,"utterance":"Remove milk. Button. Double-tap to activate","possiblyTruncated":false,"texts":["Remove milk. Button","Double-tap to activate"],"moved":true,"ring":{"x":10.5,"y":110,"width":105,"height":50},"seconds":1.5}
{"type":"step","schemaVersion":1,"index":3,"utterance":"Pay. Button. Double-tap to activate","possiblyTruncated":false,"texts":["Pay. Button","Double-tap to activate"],"moved":true,"ring":{"x":10.5,"y":170,"width":105,"height":50},"seconds":1.5}
{"type":"stay","schemaVersion":1,"utterance":null,"error":"noSpeech","moved":false,"ring":{"x":10.5,"y":170,"width":105,"height":50},"seconds":1.5}
{"type":"end","schemaVersion":1,"reason":"stayed","steps":3}
END
  check "a walk from the first element to the last, without the move that goes round"
  fresh
  FAKE_MODE=slow-scroll walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 stay 3 stay end " ]]
  check "a move that comes to nothing in the middle does not end the walk"
  fresh
  FAKE_MODE=late-start walk && [[ $(lines -r 'select(.index == 1) | .utterance') == "Basket. Heading" ]]
  check "words of TalkBack's start that come late are not in step 1"
  fresh
  FAKE_MODE=late-move walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 stay 3 stay end " ]] && ! said "TalkBack also said"
  check "an element that TalkBack comes to late is not left out"
  fresh
  printf '100|A\n200|\n300|C\n400|\n500|E\n' > "$FAKE/app"
  FAKE_MODE=late-move walk --pictures "$here/late" &&
    [[ $(lines -r '"\(.index // .type)\(if .picture then "p" else "" end)"' | tr '\n' ' ') == "start 1p 2p stayp 3 4p 5p stayp end " ]]
  check "such an element has no picture"
  fresh
  FAKE_MODE=late-back walk && [[ $(lines -r '.utterance // .type' | cut -c1-6 | tr '\n' ' ') == "start Basket Remove Pay. B stay end " ]]
  check "also when it is the first one, on the way back"
  fresh
  FAKE_MODE=late-back-again walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " && $(grep -c . "$FAKE/swipes") == 11 ]]
  check "and that costs no lap through the whole screen"
  whole
}

the_same_twice() {
  fresh
  FAKE_MODE="late-move focus-twice" walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 stay 3 stay end " ]]
  check "also when Android names it twice"
  fresh
  printf '100|A\n200|\n300|C\n' > "$FAKE/app"
  FAKE_MODE=focus-twice walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "an element that Android names twice in one move is one step"
  fresh
  FAKE_MODE=says-again walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "an element that TalkBack says once more is one step"
  fresh
  for question in about on; do
    fresh
    FAKE_MODE=forgets-$question walk && as_before && [[ -e $FAKE/forgot && $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
    check "a helper that Android took out of the list goes back in: at $question"
  done
  fresh
  FAKE_MODE=on-late walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "a walk waits until TalkBack is on"
  whole
}

late_names() {
  fresh
  walk && cp "$here/out" "$here/whole" && swipes=$(grep -c . "$FAKE/swipes")
  fresh
  FAKE_MODE=slow-name walk && [[ -e $FAKE/slow && $(grep -c . "$FAKE/swipes") == "$swipes" ]] && diff "$here/out" "$here/whole"
  check "a name that takes longer than one answer is waited for, without another swipe"
  fresh
  sed -i '' 's/|Double-tap to activate$//' "$FAKE/app"
  FAKE_MODE=late-hint walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start Basket. Heading Remove milk. Button Pay. Button stay end " ]]
  check "a hint that comes after the finger is not given to the next element"
  said 'After step 2 TalkBack also said "Double-tap to activate", too late for its line. No line has these words.'
  check "and a message says so"
  for mode in late-hint-drawn hint-before; do
    fresh
    sed -i '' 's/|Double-tap to activate$//' "$FAKE/app"
    FAKE_MODE=$mode walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start Basket. Heading Remove milk. Button Pay. Button stay end " ]] &&
      said 'After step 2 TalkBack also said "Double-tap to activate", too late for its line.' && ! said "After step 0"
    check "also when it comes at another moment: $mode"
  done
  fresh
  FAKE_MODE=more-cut walk && diff "$here/out" "$here/whole"
  check "answers that are cut off in between do not end that wait"
  fresh
  FAKE_MODE=more-stopped walk
  [[ $? == 1 && $(grep -c . "$FAKE/asked-more") == 1 ]] && as_before
  check "a walk that is stopped does not wait for the name"
  fresh
  FAKE_MODE=more-always walk && diff "$here/out" "$here/whole"
  check "and not without an end"
  whole
}

names_not_heard() {
  marks() { lines -r '"\(.index // .type)\(if .nameNotHeard then "!" else "" end)"' | tr '\n' ' '; }
  for mode in unsaid "more-always unsaid" "named-again unsaid"; do
    fresh
    printf '100|\n200|B\n300|\n-|\n500|E\n' > "$FAKE/app"
    FAKE_MODE=$mode walk && [[ $(marks) == "start 1! 2 3! 4 5 stay end " && $(lines 'select(.index == 1)') == *'"utterance":null,"error":"noSpeech","nameNotHeard":true,"moved":false,'* ]]
    check "a name that was not heard is marked, not a stop with words, without a frame, or in the same place: $mode"
  done
  fresh
  printf '100|A\n200|B\n300|\n400|D\n' > "$FAKE/app"
  FAKE_MODE="late-move unsaid" walk && [[ $(marks) == "start 1 2 stay 3 4 stay end " ]]
  check "nor an element that TalkBack comes to late"
  fresh
  printf '100|A\n200|\n300|C\n' > "$FAKE/app"
  walk && [[ $(marks) == "start 1 2 3 stay end " ]]
  check "nor one that has no words in the app"
  fresh
  walk && cp "$here/out" "$here/whole"
  fresh
  FAKE_MODE=late-hint walk && diff "$here/out" "$here/whole" && ! said "TalkBack also said"
  check "not when the line has these words"
  fresh
  FAKE_MODE=last-words walk && ! said "TalkBack also said"
  check "nor when the line of the last element, where TalkBack stays, has them"
  fresh
  FAKE_MODE=early-words walk && [[ $(lines -r 'select(.index == 3) | .utterance') == "To pay. Pay. Button. Double-tap to activate" ]]
  check "words that come before the note of their element, but after it was made, are its own"
  fresh
  FAKE_MODE=on-empty-once walk && [[ -e $FAKE/answered && $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "no answer to whether TalkBack is on, once: the walk goes on"
  fresh
  FAKE_MODE=helper-late walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "and until the helper answers, also after more than 40 questions"
  whole
}

the_first() { # how TalkBack comes to the first element, and what it does right after that
  fresh
  FAKE_MODE=late-round walk
  [[ $? == 1 && $(lines -r '.message // .index // .type' | tr '\n' ' ') == "start 1 TalkBack left the first element by itself"* ]] && as_before
  check "a late move back, round to the last element, is no step: it ends the walk with an error"
  fresh
  printf '100|A\n200|B\n300|Back||com.android.systemui\n' > "$FAKE/app"
  FAKE_MODE=late-round walk
  [[ $? == 1 ]] && said "TalkBack left the first element by itself"
  check "also when it goes to a button of the system"
  fresh
  FAKE_MODE=round-again walk
  [[ $? == 1 ]] && said "TalkBack left the first element by itself"
  check "also when the next move comes back to the first element"
  fresh
  FAKE_MODE=app-moves walk && [[ $(lines -r '.utterance // .type' | cut -c1-6 | tr '\n' ' ') == "start Basket Remove Pay. B stay end " ]]
  check "not when the app put TalkBack on the second element"
  fresh
  printf '100|Add. Button\n200|B\n300|Add. Button\n' > "$FAKE/app"
  FAKE_MODE=late-round walk
  [[ $? == 1 ]] && said "TalkBack left the first element by itself"
  check "also when the last element has the words of the first"
  fresh
  printf '100|Add. Button\n200|Add. Button\n300|B\n' > "$FAKE/app"
  FAKE_MODE=late-round walk
  [[ $? == 1 ]] && said "TalkBack left the first element by itself"
  check "also when the one before the last has them"
  fresh
  printf '100|Offer 1\n100|Offer 2\n300|Pay\n' > "$FAKE/app"
  FAKE_MODE=app-moves walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start Offer 1 Offer 2 Pay stay end " ]]
  check "and a new element in the place of the first is a step"
  whole
}

the_first_again() {
  for mode in drawn-low drawn-silent drawn-row made-anew there-and-back; do
    fresh
    FAKE_MODE=$mode walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
    check "not when the first element is where TalkBack is again: $mode"
  done
  fresh
  FAKE_MODE=drawn-low-still walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 stay 2 3 stay end " ]]
  check "not when the first element was drawn further down, and the next move comes to nothing"
  fresh
  printf '100|A\n200|B\n' > "$FAKE/app"
  FAKE_MODE=app-moves walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start A B stay end " ]]
  check "not on a screen with two elements, when the app put TalkBack on the second"
  fresh
  printf '100|A\n400|B\n' > "$FAKE/app"
  echo '{"type":"TextView","label":"Text","identifier":"","frame":{"x":21,"y":220,"width":100,"height":40}}' > "$FAKE/tree"
  FAKE_MODE=app-moves walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start A B stay end " ]]
  check "also with a text between them that TalkBack does not stop at"
  for second in '100,"x":300' '100,"x":22'; do
    fresh
    printf '100|A\n%s|B\n300|C\n' "$second" > "$FAKE/app"
    [[ $second == *300 ]] && mode=app-moves || mode=app-moves-second-low
    FAKE_MODE=$mode walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start A B C stay end " ]]
    check "and a second element in the row of the first is a step: $second"
  done
  fresh
  printf '100|A\n200|B\n300|C\n400|D\n500|Back||com.android.systemui\n' > "$FAKE/app"
  FAKE_MODE=round-list walk
  [[ $? == 1 ]] && said "TalkBack left the first element by itself"
  check "also when the next move leaves the app"
  fresh
  FAKE_MODE=drawn-again walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "not when the app only drew the first element again"
  whole
}

no_element() {
  fresh
  FAKE_MODE=no-element walk && [[ $(lines -r '.utterance // .type' | cut -c1-6 | tr '\n' ' ') == "start Basket Remove Pay. B stay end " && $(grep -c . "$FAKE/swipes") == 13 ]]
  check "TalkBack that comes on without an element does not go round to the last one"
  fresh
  FAKE_MODE=no-element-low walk && [[ $(lines -r '.utterance // .type' | cut -c1-6 | tr '\n' ' ') == "start Basket Remove Pay. B stay end " ]]
  check "and the element it comes to then is not taken for the first when a move back comes to nothing"
  fresh
  FAKE_MODE=no-element-third walk && [[ $(lines -r '.utterance // .type' | cut -c1-6 | tr '\n' ' ') == "start Basket Remove Pay. B stay end " ]]
  check "also when the move after that one comes to nothing"
  fresh
  FAKE_MODE=no-element-late walk && [[ $(lines -r '.utterance // .type' | cut -c1-6 | tr '\n' ' ') == "start Basket Remove Pay. B stay end " ]]
  check "also when TalkBack comes to that element late"
  fresh
  FAKE_MODE=no-element-none walk
  [[ $? == 1 && $(lines -r '.message // .type' | tr '\n' ' ') == "start TalkBack came to no element. " ]]
  check "a screen where TalkBack finds nothing"
  fresh
  echo '100|Basket. Heading' > "$FAKE/app"
  FAKE_MODE=no-element-one walk && [[ $(lines -r '.index // .reason // .type' | tr '\n' ' ') == "start 1 stay stay stayed " ]]
  check "one element that TalkBack is not on at first, and does not leave"
  fresh
  printf '100|A\n200|Back||com.android.systemui\n' > "$FAKE/app"
  FAKE_MODE=no-element-low-bar walk && [[ $(lines -r '.utterance // .reason // .type' | tr '\n' ' ') == "start A stayed " ]]
  check "also when it comes to a button of the system first"
  fresh
  FAKE_MODE=no-element-twice walk && [[ $(lines -r '.utterance // .type' | cut -c1-6 | tr '\n' ' ') == "start Basket Remove Pay. B stay end " ]]
  check "also when that happens twice"
  fresh
  printf '100|A\n200|B\n300|C\n400|D\n500|E\n600|F\n' > "$FAKE/app"
  { item A 130; item B 230; item C 330; item D 430; } > "$FAKE/tree"
  FAKE_MODE=round-list walk
  [[ $? == 1 ]] && said "TalkBack left the first element by itself"
  check "also when it goes to the last row of a list that shows, and there is more below"
  fresh
  printf '100|A\n200|B\n300|C\n400|A\n500|E\n600|F\n' > "$FAKE/app"
  { item A 130; item B 230; item C 330; item A 430; } > "$FAKE/tree"
  FAKE_MODE=round-list walk
  [[ $? == 1 ]] && said "TalkBack left the first element by itself"
  check "also when that row has the size and the words of the first"
  whole
}

late_ones() {
  fresh
  FAKE_MODE=late-scroll walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 stay 3 stay end " ]]
  check "an element that scrolls while TalkBack comes to it late is one step"
  fresh
  printf '100|A\n200|B\n300|C\n400|D\n500|E\n' > "$FAKE/app"
  for last in '400|D' ''; do
    printf '100|A\n200|B\n300|C\n%s\n' "$last" | grep . > "$FAKE/app"
    FAKE_MODE=late-words walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start A B stay C ${last:+D stay }"* ]] && ! said "also said"
    check "an element that comes late has the words that TalkBack says after the finger: ${last:-the last one}"
    fresh
  done
  printf '100|A\n200|B\n300|C\n400|D\n500|E\n' > "$FAKE/app"
  FAKE_MODE=late-row walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start A B stay C D E stay end " ]]
  check "a row that comes late and is drawn again before its words is one step"
  fresh
  printf '100|A\n200|B\n300|C\n400|D\n500|E\n' > "$FAKE/app"
  FAKE_MODE=two-late walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start A B stay C D E stay end " ]]
  check "two elements that TalkBack came to late are both there"
  fresh
  printf '100|A\n200|B\n300|\n400|D\n500|E\n' > "$FAKE/app"
  FAKE_MODE=two-late walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start A B stay step D E stay end " ]]
  check "also when the first of them has no words"
  fresh
  FAKE_MODE=late-drawn walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 stay 3 stay end " ]]
  check "an element that comes late and is drawn twice is one step, also with words in between"
  fresh
  FAKE_MODE=cut-off walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "an answer that was cut off is asked for again"
  fresh
  FAKE_MODE=slow-back walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "a move back that comes to nothing does not make a later element the first"
  fresh
  echo '100|Basket. Heading' > "$FAKE/app"
  walk && [[ $(lines -r '.index // .reason // .type' | tr '\n' ' ') =~ ^"start 1 "("stay ")?"stayed "$ ]]
  check "a screen with one element"
  whole
}

the_screen() {
  for turned in 1 3; do
    fresh
    echo $turned > "$FAKE/rotation"
    walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
    check "a screen that is turned: $turned"
  done
  fresh
  touch "$FAKE/rtl"
  walk && [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "a screen that reads from right to left"
  fresh
  FAKE_MODE=turns walk
  [[ $? == 1 ]] && as_before && said "The screen was turned during the walk."
  check "a screen that is turned during the walk ends it with an error"
  fresh
  printf '100|Welcome to TalkBack||com.google.android.marvin.talkback\n200|B\n' > "$FAKE/app"
  walk
  [[ $? == 1 ]] && as_before && said "TalkBack is not in com.example.app: something else is over it." && [[ $(grep -c . "$FAKE/ps") == 1 ]]
  check "another app over the screen is not walked as yours"
  fresh
  printf '100|A\n200|B\n300|Allow||com.android.permissioncontroller\n' > "$FAKE/app"
  echo com.android.permissioncontroller > "$FAKE/front"
  walk
  [[ $? == 1 ]] && as_before && said "something else is over it." && ! said "does not run any more"
  check "a dialog of another app in the middle ends the walk with an error"
  whole
}

an_app_that_ended() {
  for first in '100|A' '100|Phone||com.example.launcher'; do
    gone="com.example.app does not run any more: it crashed or was stopped. Open it again on the right screen, and walk again."
    closed() { # the same, and the app has ended
      fresh
      printf '%s\n' "$first" '200|Home||com.example.launcher' > "$FAKE/app"
      echo com.example.launcher > "$FAKE/front"
      touch "$FAKE/gone"
    }
    closed
    walk --text
    [[ $? == 1 ]] && as_before && said "The walk ended with an error: $gone" && ! said "something else" &&
      [[ $(tail -1 "$here/out") == "The walk broke off, so this list is not whole: $gone" ]]
    check "an app that does not run any more: stderr and the list say so: $first"
    closed
    walk
    [[ $? == 1 && $(lines -r 'select(.type == "end") | .message') == "$gone" ]]
    check "and the end line too"
    for mode in no-answer own-only second-process hangs; do
      closed
      FAKE_MODE=$mode walk
      [[ $? == 1 ]] && as_before && [[ ! -e $FAKE/waited ]] && said "something else is over it." && ! said "does not run any more"
      check "not when the device does not say it, does not show all processes, or a part of the app still runs: $mode"
    done
  done
  fresh
  walk && [[ ! -e $FAKE/ps ]]
  check "a walk that goes well does not ask whether the app runs"
  whole
}

more_lines() {
  fresh
  walk --max-steps 1 && [[ $(lines -r 'select(.type == "end") | "\(.reason) \(.steps)"') == "limit 2" ]]
  check "--max-steps"
  fresh
  walk --max-steps 1 --pause 0.25 && [[ $(grep -c . "$FAKE/pauses") == 2 ]]
  check "--pause waits at each element that is printed, also the last, and not on the way to the first"
  fresh
  printf '100|A\n200|\n300|\n400|\n' > "$FAKE/app"
  walk && [[ $(lines -r '.index // .reason // .type' | tr '\n' ' ') == "start 1 2 3 4 stay stayed " ]]
  check "elements without a word do not end the walk"
  fresh
  printf '100|A\n200|B\n300|Back||com.android.systemui\n' > "$FAKE/app"
  walk && [[ $(lines -r '.index // .reason // .type' | tr '\n' ' ') == "start 1 2 stayed " ]]
  check "an element of the system is not the app"
  fresh
  FAKE_MODE=touch walk
  [[ $? == 1 ]] && as_before && [[ $(lines -r 'select(.type == "end") | .message') == "Android took a swipe for a touch, so TalkBack lost its place. The device or the Mac was busy: walk again." ]] &&
    said "so TalkBack lost its place. The device or the Mac was busy: walk again."
  check "a swipe that Android took for a touch ends the walk with an error that says what to do"
  whole
}

between() { # what `between` has to be, then the walk's options; the app has four elements, and the tree what is in it
  walk "${@:2}" && [[ $(lines -r 'select(.type == "end") | .notReached.between // [] | map(.label) | join(",")') == "$1" ]]
}
four() {
  fresh
  printf '100|Basket\n300|Milk\n500|Bread\n700|Pay\n' > "$FAKE/app"
  { item Basket 130; item Milk 330; item Bread 530; item Pay 730; } > "$FAKE/tree"
}

not_reached() {
  fresh
  { item Back 20; item Basket 110; item Button 500; item Help 500; } > "$FAKE/tree"
  walk && [[ $(lines 'select(.type == "end") | .notReached | [.before, .after, .between] | map(map([.label, .frame.y])?)') == '[[["Back",10]],[["Help",250]]]' ]]
  check "notReached: above the first stop and below the last, without what was heard"
  four
  item Left 130 | sed 's/"width":100/"width":21/' >> "$FAKE/tree"
  item Right 130 | sed 's/"x":0/"x":231/' >> "$FAKE/tree"
  item "?!" 430 >> "$FAKE/tree"
  FAKE_MODE=jump between Left,Right,Bread && [[ $(lines -c 'select(.type == "end") | .notReached | [.before, .after]') == "[[],[]]" ]]
  check "notReached.between: an element that TalkBack went past"
  four
  item Bask 430 >> "$FAKE/tree"
  FAKE_MODE=jump between Bask,Bread
  check "also when its label is a part of what another stop said"
  for density in 2.8125 3.25; do
    four
    printf '101|Basket\n201|Milk\n301|Bread\n401|Pay\n' > "$FAKE/app"
    for row in Basket:101 Milk:201 Bread:301 Pay:401; do item ${row/:/ } | sed 's/"height":40/"height":100/'; done > "$FAKE/tree"
    item Left 101 | sed 's/"x":0,\(.*\)"width":100,"height":40/"x":2,\1"width":19,"height":100/' >> "$FAKE/tree"
    item Right 201 | sed 's/"x":0,\(.*\)"height":40/"x":231,\1"height":100/' >> "$FAKE/tree"
    FAKE_DENSITY=$density FAKE_MODE=jump between Left,Right,Bread
    check "also in a list without gaps: $density"
  done
  four
  sed -i '' '/Milk/s/"y":330/"y":930/' "$FAKE/tree" && item Rice 330 >> "$FAKE/tree"
  FAKE_MODE=jump between ""
  check "not when a stop was where another element is in the trees"
  four
  sed -i '' 's/^300.*/300|Remove rice/' "$FAKE/app" && sed -i '' 's/Milk/Bin/' "$FAKE/tree" && item Rice 430 >> "$FAKE/tree"
  FAKE_MODE=jump between Bread
  check "a stop that has the word of another element in it is not that element"
  four
  sed -i '' 's/^500.*/500|Email address. Edit box. Email/' "$FAKE/app"
  { item Basket 130; item Milk 330; item Email 430; item "Email address" 530; item Pay 730; } > "$FAKE/tree"
  between ""
  check "not a label that a stop said after its own"
  whole
}

nothing_missed() {
  four
  between ""
  check "not in a full walk"
  four
  FAKE_MODE=jump between "" --max-steps 2
  check "not with --max-steps, which has no tree of the end"
  for app in '700|Pay. 4 euros' '-|Total'; do
    four
    sed -i '' "s/^700.*/$app/" "$FAKE/app" && item "Euros!" 430 >> "$FAKE/tree"
    [[ $app == 7* ]] || printf '900|Terms\n' >> "$FAKE/app"
    walk && [[ $(lines 'select(.type == "end") | .notReached.between') == null ]]
    check "not what a stop said, and nothing when a stop has no ring: $app"
  done
  four
  sed -i '' '/Milk/s/"y":330/"y":930/' "$FAKE/tree"
  FAKE_MODE=jump between ""
  check "not when a stop was in another place than in the trees"
  four
  item "The whole list" 90 | sed 's/"width":100,"height":40/"width":400,"height":700/' >> "$FAKE/tree"
  item "4.20 euros" 790 >> "$FAKE/tree"
  between ""
  check "not a group around stops, and not a part that hangs over the edge of a stop"
  four
  item bread 1 >> "$FAKE/tree"
  FAKE_MODE=jump between ""
  check "not a label that is there twice"
  four
  item Rice 430 >> "$FAKE/tree"
  FAKE_MODE="jump one-tree" between Rice
  check "not an element that is in one of the two trees only"
  four
  FAKE_MODE="jump scrolled" between ""
  check "not when something moved between the two trees"
  fresh
  { item Basket 110; for ((i = 0; i < 6000; i++)); do echo "{\"type\":\"T\",\"label\":\"Row $i of a long page of the shop, with words\",\"identifier\":\"\",\"frame\":{\"x\":0,\"y\":500,\"width\":9,\"height\":9}}"; done; } > "$FAKE/tree"
  walk && [[ $(lines 'select(.type == "end") | .notReached.after | length') == 6000 ]]
  check "an end line with more elements than a command can have as arguments"
  whole
}

what_is_printed() {
  fresh
  walk --out "$here/lines" --pictures "$here/pictures" && [[ ! -s $here/out &&
    $(jq -r '.picture // empty' "$here/lines" | tr '\n' ' ') == "001.png 002.png 003.png 004.png " &&
    $(cd "$here/pictures" && echo *) == "001.png 002.png 003.png 004.png before.png" ]]
  check "--out and --pictures"
  fresh
  walk && [[ $(cat "$FAKE/voice") == com.google.android.tts ]] && fresh && walk --silent && [[ ! -e $FAKE/voice ]]
  check "TalkBack is heard through the engine that was set, and not with --silent"
  [[ ! -e $FAKE/captions ]] && cp "$here/out" "$here/without" && fresh && walk --captions --silent && [[ $(cat "$FAKE/captions") == 0 ]] && as_before &&
    cmp -s "$here/out" "$here/without"
  check "--captions: the helper is asked for the bar, once and before the first swipe, the lines are the same, and not without it"
  fresh
  echo 34 > "$FAKE/sdk" && echo 14 > "$FAKE/release"
  walk && said "TalkOver was tried on Android 17 only. $D has Android 14."
  check "an Android that was not tried is walked, and that is said"
  "$talkover" walk --udid $D > "$here/out" 2>&- && [[ $(lines -r 'select(.type == "end") | .reason') == stayed ]]
  check "also with a stderr that is closed"
  fresh
  item Help 240 | sed 's/"x":0/"x":300/' > "$FAKE/tree"
  /usr/bin/script -q /dev/null "$talkover" walk --udid $D < /dev/null 2> "$here/err" | tr -d '\r' > "$here/out"
  grep -q '2\. Remove milk\. Button\. Double-tap to activate$' "$here/out" && grep -q "^The walk ended, and TalkBack did not get everywhere (stayed)\.$" "$here/out" &&
    grep -q -x -F 'The app shows elements that TalkBack was not on: 1 between or beside the stops ("Help").' "$here/out" &&
    grep -q "^Walk again, unless your app hides them on purpose\." "$here/out" && ! grep -q '{' "$here/out"
  check "in a terminal: the words"
  whole
}

the_list() {
  icons() { # letters that are no icon, two icons, no words, and a character that ends a line for some readers
    fresh
    printf '%s\n' '100|Café 😀' '220|\uf5f6\udb80\udc01|Button' '340|' '460|Pay\u2028now' > "$FAKE/app"
    item '\uf5f7' 900 > "$FAKE/tree"
  }
  icons
  /usr/bin/script -q /dev/null "$talkover" walk --udid $D < /dev/null 2> "$here/err" | tr -d '\r' > "$here/terminal"
  icons
  walk --text && [[ $(head -4 "$here/out") == $'1. Café 😀\n2. (icon U+F5F6)(icon U+F0001). Button\n3. (no speech)\n4. Pay now' ]] &&
    grep -q -F '("(icon U+F5F7)").' "$here/out" && [[ $(wc -l < "$here/out") -eq 8 ]] && ! grep -vxF -f "$here/terminal" "$here/out"
  check "--text, into a file: the list that a terminal gets, with the characters of an icon font written out"
  mv "$here/out" "$here/list"
  icons
  walk --text --out "$here/lines" && cmp -s "$here/out" "$here/list" && [[ $(jq -r .type "$here/lines" | tr '\n' ' ') == "start step step step step stay end " &&
    $(jq -r 'select(.index == 2) | .utterance | explode[:2] | join(" ")' "$here/lines") == "62966 983041" ]]
  check "--text with --out: the list on stdout, and the lines in the file as they were said"
  icons
  "$talkover" walk --udid $D --text --out "$here/lines" 2> "$here/err" | head -1 > "$here/out"
  [[ ${PIPESTATUS[0]} == 1 && $(< "$here/out") == "1. Café 😀" ]] && as_before &&
    [[ $(jq -r 'select(.type == "end") | .message' "$here/lines") == "The lines could not be written." ]]
  check "--text and --out into head -1: exit 1, everything back, and the file has its end line"
  icons
  /usr/bin/script -q /dev/null "$talkover" walk --udid $D --out "$here/lines" < /dev/null > "$here/out" 2> "$here/err" &&
    ! grep -q '1\. ' "$here/out" && [[ $(jq -r .type "$here/lines" | tail -1) == end ]]
  check "--out without --text, in a terminal: the lines go into the file and no list comes"
  # The function alone: no fake here makes a walk miss a name.
  listed() { zsh -fc "$(sed -n '/^line() {/,/^}/p' run.sh)"$'\ntypeset -A option=(--max-moves 200); for_person=1 text_too=0 page= web='"${2-}"'; line "$1"' - "$1"; }
  [[ $(listed '{"type":"step","index":6,"utterance":null,"error":"noSpeech","nameNotHeard":true}') == "6. (name not heard: walk again)" &&
    $(listed '{"type":"step","index":6,"utterance":null,"error":"noSpeech","nameNotHeard":false}') == "6. (no speech)" ]]
  check "a name that was not heard is told apart from no speech"
  fresh
  walk --text && [[ $(tail -1 "$here/out") == "The walk is done: TalkBack is at the last element (stayed)." ]] &&
    walk --text --max-steps 1 && [[ $(tail -1 "$here/out") == "The walk ended: it made all the moves it was allowed (limit). The screen may go on." ]]
  check "--text: the end of a walk that missed nothing, and of one at its limit"
  some='[{"label":"A"},{"label":"B"}]'
  [[ $(listed "{\"type\":\"end\",\"reason\":\"limit\",\"notReached\":{\"before\":$some,\"after\":$some}}") == *'(limit). The screen may go on.
The app shows elements that TalkBack was not on: 2 above the first stop, 2 below the last stop ("A", "B", "A", and more).' ]]
  check "the list names three of the elements that were missed, and no place without any"
  page=$(< ../docs/src/content/docs/transcripts.md)
  list=$(while IFS= read -r one; do listed "$one"; done < ../examples/react-native-problems-android/lines.jsonl)
  [[ ${#list} -gt 200 && $page == *$'```text\n'"$list"$'\n```'* ]]
  check "the page with transcripts has the list of examples/react-native-problems-android as it is now"
  whole
}

the_way() { # to the first element
  not_yet="The walk is still busy: TalkBack has not come to the first element yet."
  fresh
  FAKE_MODE=slow walk && ! said "$not_yet"
  check "a slow device, but the first element within 20 seconds: no word"
  cp -Rp "$work/repo" "$here/" && sed -i '' -E 's/^way_limit=20/way_limit=0.5/; s/^helper_limit=60/helper_limit=5/; s/^talkback_limit=90/talkback_limit=2/' "$here/repo/android/run.sh"
  walk_of_copy() { "$here/repo/bin/talkover" walk --udid $D "$@" > "$here/out" 2> "$here/err"; }
  fresh
  FAKE_MODE=slow walk_of_copy && [[ $(grep -c "^$not_yet" "$here/err") == 1 ]] &&
    [[ $(lines -r '.index // .type' | tr '\n' ' ') == "start 1 2 3 stay end " ]]
  check "longer than the limit: one message on stderr, and the lines as always"
  fresh
  FAKE_MODE=helper-never walk_of_copy
  [[ $? == 1 && ! -s $here/out && $(grep -c "^$not_yet" "$here/err") == 1 ]] && said "The helper did not come on within 5 seconds."
  check "the same while the helper is slow to come on"
  fresh
  FAKE_MODE=never-on walk_of_copy
  [[ $? == 1 && ! -s $here/out && $(grep -c "^$not_yet" "$here/err") == 1 ]] && said "TalkBack did not come on within 2 seconds."
  check "the same while TalkBack is slow to come on, before the first line"
  far() { fresh; for top in {4..10}; do echo "${top}60|Row $top" >> "$FAKE/app"; done; }
  sed -i '' -E 's/^way_limit=0.5/way_limit=3/; s/^talkback_limit=2/talkback_limit=90/' "$here/repo/android/run.sh"
  far
  for top in {11..16}; do echo "${top}60|Row $top" >> "$FAKE/app"; done
  FAKE_MODE=slow-far "$here/repo/bin/talkover" walk --udid $D --text --max-steps 1 > "$here/out" 2>&1
  [[ $(grep -n "^$not_yet" "$here/out" | cut -d : -f 1) == $(($(grep -n '^1\. Basket' "$here/out" | cut -d : -f 1) - 1)) ]]
  check "a long way back after the start line: one message, and the first stop after it"
  sed -i '' 's/^way_limit=3/way_limit=8/' "$here/repo/android/run.sh"
  far
  FAKE_MODE=slow-far-late walk_of_copy --max-steps 1 && ! said "$not_yet"
  check "a wait for TalkBack and a way back that are each shorter than the limit: no word"
  sed -i '' 's/^way_limit=8/way_limit=5/' "$here/repo/android/run.sh"
  fresh
  walk_of_copy --pause 2 && (($(seconds) > 6)) && ! said "$not_yet"
  check "a first element before the limit, in a walk that goes on long after it: no word"
  whole
}

a_link() {
  link="app://a b?x=1&y='2'\"\$(touch $here/ran)\`touch $here/ran\`;é"
  for mode in "" running brought; do
    fresh
    echo com.example.launcher > "$FAKE/top"
    FAKE_MODE=$mode walk --open "$link" --bundle-id com.example.app && [[ ! -e $here/ran ]] && ! said "stand still" &&
      [[ $(cat "$FAKE/am") == "$(printf '%s\n' start -W -a android.intent.action.VIEW -d "$link" com.example.app)" ]] && lines .type | grep -q step
    check "--open: the link as one argument, never as code, and then a walk${mode:+, also when the app runs and gets it: $mode}"
  done
  fresh
  walk --open app://x && [[ $(tail -1 "$FAKE/am") == app://x ]] && said "using com.example.app, the app in front."
  check "--open without --bundle-id: no empty argument"
  fresh
  walk --open app://x --bundle-id "x;touch $here/ran"
  [[ $? == 2 && ! -e $here/ran && $(tail -1 "$FAKE/am") == "x;touch $here/ran" ]]
  check "nor is --bundle-id code on the device"
  cp -Rp "$work/repo" "$here/" && sed -i '' 's/^link_limit=10/link_limit=2/' "$here/repo/android/run.sh"
  not_opened() { # how the device behaves, then the words to expect
    fresh
    echo com.example.launcher > "$FAKE/top"
    FAKE_MODE=$1 "$here/repo/bin/talkover" walk --udid $D --open app://x > "$here/out" 2> "$here/err"
    [[ $? == 2 && ! -s $here/out && ! -e $FAKE/swipes ]] && said "$2" && as_before
    check "--open, exit 2: $1"
  }
  not_opened no-app "The link was not opened. Android says: Error: Activity not started, unable to resolve Intent"
  not_opened chooser "Several apps can open the link, and Android asks which one"
  not_opened silent-am "Android says: nothing, within 20 seconds."
  not_opened no-activity "Android did not say which app opened the link"
  not_opened new-chooser "Several apps can open the link, and Android asks which one"
  not_opened running-standard "Stop the app and walk again: adb -s $D shell am force-stop com.example.app"
  not_opened brought-standard "Stop the app and walk again: adb -s $D shell am force-stop com.example.app"
  not_opened covered "The link opened com.example.app, but com.android.permissioncontroller is in front on $D now."
  not_opened no-front "The link opened com.example.app, but com.example.launcher is in front on $D."
  for mode in moves no-picture late-front; do
    fresh
    echo com.example.launcher > "$FAKE/top"
    FAKE_MODE=$mode "$here/repo/bin/talkover" walk --udid $D --open app://x > "$here/out" 2> "$here/err" && lines .type | grep -q step &&
      said "The screen did not stand still within 2 seconds after the link."
    check "--open: a screen that nobody saw standing still is said, and walked: $mode"
  done
  whole
}

from_the_environment() { # TALKOVER_UDID
  simulator=AAAAAAAA-0000-0000-0000-00000000000A
  fresh
  printf 'R5CT1234\tdevice\n' >> "$FAKE/devices"
  touch "$FAKE/booted"
  TALKOVER_UDID=$D "$talkover" walk > "$here/out" 2> "$here/err" && lines .type | grep -q step && said "No --udid: using $D, from TALKOVER_UDID."
  check "a serial: that device, also with a simulator booted, and named on stderr"
  TALKOVER_UDID=R5CT1234 "$talkover" doctor --udid $D > "$here/out" 2> "$here/err"; grep -q "$D has" "$here/out" && ! said TALKOVER_UDID
  check "--udid wins"
  [[ $(TALKOVER_UDID=$D "$talkover" walk --udid $simulator) == "ios walk --udid $simulator" && $(TALKOVER_UDID=$simulator "$talkover" walk) == "ios walk" ]]
  check "the UDID of a simulator: iOS"
  [[ $(TALKOVER_UDID="" "$talkover" walk) == "ios walk" && $(TALKOVER_UDID=5999 "$talkover" walk) == "ios walk" ]]
  [[ $(TALKOVER_UDID=$D "$talkover" --version) == "ios --version" && $(TALKOVER_UDID=$D "$talkover" --help) == "ios --help" ]]
  check "and --version and --help stay as they are"
  [[ $(TALKOVER_UDID=$D "$talkover" walk --help) == "ios help" ]]
  check "nor does it change walk --help"
  [[ $(TALKOVER_UDID="" "$talkover" walk) == "ios walk" && $(TALKOVER_UDID=5999 "$talkover" walk) == "ios walk" ]]
  check "empty is not set, and what adb does not know goes to iOS, which refuses it"
  TALKOVER_UDID=emulator-5000 "$talkover" walk > "$here/out" 2> "$here/err"
  [[ $? == 2 ]] && said "adb cannot use the device emulator-5000"
  check "a device that is not there is an error, and no other one is taken"
  fresh
  TALKOVER_UDID=$simulator "$talkover" walk --android > "$here/out" 2> "$here/err" && lines .type | grep -q step && said "TALKOVER_UDID has a simulator, $simulator"
  check "--android wins over a simulator, and that is said"
  fresh
  rm -f "$FAKE/booted" && TALKOVER_UDID=emulator-5000 "$talkover" walk > "$here/out" 2> "$here/err"
  [[ $? == 2 && ! -e $FAKE/swipes ]]
  check "also when no simulator is booted and another emulator runs"
  whole
}

help_after_a_command() {
  fresh # no simulator is booted and an emulator runs, so a walk would ask both
  for me in "$work/repo/android/run.sh" "$talkover"; do
    of_android=() name=$me
    [[ $me != "$talkover" ]] || of_android=(--android) name=talkover
    "$me" help ${of_android[@]+"${of_android[@]}"} > "$here/help" 2> "$here/err" && [[ $(grep -c "^  $name [dw]" "$here/help") == 3 ]] &&
      grep -q "^Usage: $name walk" "$here/help" && [[ $name != talkover || $(grep -c -E 'run\.sh|bin/' "$here/help") == 0 ]]
    check "${me##*/} help: the usage and the examples say $name"
    for asked in "walk --help" "walk --silent -h" "walk --captions --help" "walk --udid $D --text --help" "doctor -h"; do
      "$me" $asked ${of_android[@]+"${of_android[@]}"} > "$here/out" 2> "$here/err" && [[ ! -s $here/err && ! -e $FAKE/asked && ! -e $FAKE/simctl ]] &&
        cmp -s "$here/out" "$here/help"
      check "${me##*/} $asked: the same help, exit 0, and neither adb nor simctl is asked"
    done
  done
  for asked in "walk --help" "walk --udid R5CT1234 -h" "audit -h" "tree --help" "turn --help" "doctor -h"; do
    [[ $("$talkover" $asked 2> "$here/err") == "ios help" && ! -s $here/err && ! -e $FAKE/asked && ! -e $FAKE/simctl ]]
    check "talkover $asked, without --android: the help of iOS, and neither adb nor simctl is asked"
  done
  "$talkover" walk --android --hlep > "$here/out" 2> "$here/err"
  [[ $? == 1 && ! -s $here/out ]] && said "Unknown option on Android: --hlep" && said "Usage: talkover walk" && ! said run.sh
  check "a wrong option through bin/talkover: the usage says talkover"
  (cd "$here" && walk --out -h) && [[ ! -s $here/out && $(jq -r .type "$here/-h" | tail -1) == end ]]
  check "--out -h: a file with that name, and no help"
  whole
}

refusals() {
  refused() { # the exit code and the words to expect, then the arguments
    "$talkover" "${@:3}" > "$here/out" 2> "$here/err"
    [[ $? == "$1" && ! -s $here/out && ! -e $FAKE/swipes ]] && said "$2" && as_before
    check "exit $1: ${FAKE_MODE:+$FAKE_MODE, }${*:3}"
  }
  fresh
  refused 1 "audit works on iOS only." audit --udid $D
  refused 1 "Unknown option on Android: --max-repeats" walk --udid $D --max-repeats 2
  refused 1 "Unknown option on Android: --max-silent" walk --udid $D --max-silent 2
  refused 1 "Unknown option on Android: --text" doctor --udid $D --text
  refused 1 "Unknown option on Android: --captions" doctor --udid $D --captions
  refused 1 "The file for the lines cannot be made: /nonexistent/x" walk --udid $D --text --out /nonexistent/x
  refused 1 "--max-steps has to be a whole number from 1, not 0." walk --udid $D --max-steps 0
  refused 1 "--max-steps has to be a whole number from 1, not example.com." walk --udid $D --max-steps me:secret@example.com
  refused 2 "adb cannot use the device emulator-5000" walk --udid emulator-5000
  refused 2 "com.example.other is not in front on $D. com.example.app is." walk --udid $D --bundle-id com.example.other
  FAKE_MODE=no-talkback refused 2 "Google's TalkBack (com.google.android.marvin.talkback) is not on $D." walk --udid $D
  FAKE_MODE=asleep refused 2 "The screen of $D is off or locked." walk --udid $D
  echo 30 > "$FAKE/sdk"
  refused 2 "TalkOver needs Android 12 or later." walk --udid $D
  echo "x[\$(touch $FAKE/ran)]" > "$FAKE/sdk"
  refused 2 "TalkOver needs Android 12 or later." walk --udid $D
  [[ ! -e $FAKE/ran ]]
  check "a number from a device is not run as code"
  fresh
  echo 30 > "$FAKE/sdk"
  printf '11\033[31m\n' > "$FAKE/release"
  refused 2 "has Android 11[31m." walk --udid $D
  fresh
  printf 'one\tdevice\ntwo\tdevice\n' > "$FAKE/devices"
  refused 2 "Give --udid: adb shows 2 devices: one, two." walk --android
  fresh
  for top in {4..40}; do echo "${top}00|Row $top" >> "$FAKE/app"; done
  start_walk
  second=$("$talkover" walk --udid $D 2>&1)
  [[ $? == 1 && $second == *"A run is already up on this device"* ]]
  check "exit 1: a second walk on the same device"
  kill -INT -$pid
  go_on
  wait $pid
  whole
}

the_build() {
  # shellcheck disable=SC2016
  sdk=$(zsh -c 'source ./adb.zsh; print -r -- $sdk')
  jdk=${JAVA_HOME:-$(/usr/libexec/java_home 2> /dev/null)}
  if [[ ! -d $sdk/build-tools || ! -x $jdk/bin/javac ]]; then
    echo "skip  no Android SDK or no JDK here"
    whole
    return
  fi
  export TALKOVER_BUILD_DIR=$here/build ANDROID_HOME=$sdk
  fresh
  # The real SDK but for d8. Every step after it would work, and make a helper without code.
  tools=("$sdk"/build-tools/*)
  mkdir -p "$here/sdk/build-tools/1" && ln -s "${tools[${#tools[@]} - 1]}"/* "$here/sdk/build-tools/1/" && ln -s "$sdk/platforms" "$here/sdk/"
  ln -sf /usr/bin/false "$here/sdk/build-tools/1/d8"
  ANDROID_HOME=$here/sdk walk
  [[ $? == 1 && ! -e $here/build/android/helper.apk ]] && as_before && said "The build failed."
  check "a build that fails leaves no helper behind"
  walk && /usr/bin/unzip -l "$here/build/android/helper.apk" | grep -q classes.dex
  check "the helper is built from its sources"
  whole
}

the_wait() { # the real Notes.java, in real time, with the little of Android that it needs
  jdk=${JAVA_HOME:-$(/usr/libexec/java_home 2> /dev/null)}
  if [[ ! -x $jdk/bin/javac ]]; then
    echo "skip  no JDK here"
    whole
    return
  fi
  echo 'package android.os; public class SystemClock { public static long uptimeMillis() { return System.nanoTime() / 1000000; } }' > "$here/SystemClock.java"
  echo 'package org.json; public class JSONException extends Exception {}' > "$here/JSONException.java"
  cat > "$here/JSONObject.java" << 'END'
package org.json;
public class JSONObject {
  private final java.util.HashMap<String, Object> map = new java.util.HashMap<>();
  public JSONObject put(String key, Object value) { map.put(key, value); return this; }
  public String getString(String key) { return (String) map.get(key); }
  public long getLong(String key) { return (Long) map.get(key); }
  public String optString(String key) { return map.get(key) == null ? "" : getString(key); }
  public long optLong(String key) { return map.get(key) == null ? 0 : getLong(key); }
  public boolean has(String key) { return map.containsKey(key); }
  public boolean optBoolean(String key) { return map.get(key) == Boolean.TRUE; }
}
END
  # Its arguments: most, least, the name of the element, then the notes, each as type:milliseconds, speech:milliseconds:text or
  # focus:milliseconds:what, with "element" for the one of before, "view" for its view alone, "early" when it was made a second before
  # its note, and "none" for nothing.
  cat > "$here/Wait.java" << 'END'
package dev.talkover.helper;
import org.json.JSONObject;
class Wait {
  public static void main(String[] args) throws Exception {
    long start = System.nanoTime() / 1000000;
    Thread notes = new Thread(() -> {
      try {
        for (int i = 3; i < args.length; i++) {
          String[] note = args[i].split(":", 3);
          Thread.sleep(Math.max(0, start + Long.parseLong(note[1]) - System.nanoTime() / 1000000));
          String what = note.length > 2 ? note[2] : "";
          JSONObject json = new JSONObject().put("text", what).put("made", android.os.SystemClock.uptimeMillis() - (what.equals("early") ? 1000 : 0))
              .put("element", what.equals("element")).put("view", what.equals("element") || what.equals("view"));
          Notes.add(note[0], what.equals("none") ? json : json.put("same", false));
        }
      } catch (Exception e) {
        throw new IllegalStateException(e);
      }
    });
    notes.setDaemon(true);
    notes.start();
    boolean quiet = Notes.settle(0, true, Long.parseLong(args[0]), Long.parseLong(args[1]));
    long took = System.nanoTime() / 1000000 - start;
    Notes.Move move = Notes.move(0, true);
    long patience = Notes.patience(move, () -> args[2]);
    boolean unsaid = move.unsaid;
    // Long after TalkBack came, and long after its last word, it gets no more time.
    move.came = Math.min(move.came, 1);
    long later = Notes.patience(move, () -> args[2]);
    move = Notes.move(0, true);
    move.last = 1;
    later += Notes.patience(move, () -> args[2]);
    System.out.println(quiet + " " + took + " " + patience + " " + later + " " + unsaid + "," + move.unsaid);
  }
}
END
  cat > "$here/Said.java" << 'END'
package dev.talkover.helper;
import org.json.JSONObject;
class Said { // each note as type, speech:text, focus, or focus:what: "element" for the one of before, drawn again, "view" for its
  // view with other words, "gone" for one that cannot be told any more, and "early" for one whose note comes after its first words
  public static void main(String[] args) throws Exception {
    long before = 0; // just before the last note
    for (String arg : args) {
      String[] note = arg.split(":", 2);
      String what = note.length > 1 ? note[1] : "";
      JSONObject json = new JSONObject();
      if (!what.equals("gone")) json.put("same", false);
      long now = android.os.SystemClock.uptimeMillis();
      Notes.add(note[0], json.put("text", what).put("made", what.equals("early") ? before : now)
          .put("view", what.equals("element") || what.equals("view")).put("element", what.equals("element")));
      before = now;
      Thread.sleep(2);
    }
    System.out.println(Notes.said());
  }
}
END
  "$jdk/bin/javac" -d "$here/classes" "$here"/*.java helper/src/dev/talkover/helper/Notes.java 2> "$here/err"
  check "the helper's waiting is built without Android"
  waits() {
    printf '%q ' "$@" > "$here/$1.again"
    "$jdk/bin/java" -cp "$here/classes" dev.talkover.helper.Wait "${@:2}" > "$here/$1" 2>&1 &
  }
  waits word 9000 0 Pay down:0 up:50 focus:100 speech:200:Pay
  waits empty 9000 0 $'\nPay' down:0 up:50 focus:100 speech:200:
  waits none 9000 0 '+' down:0 up:50 focus:100
  waits least 9000 3000 Pay down:0 up:50 focus:100
  waits state 9000 0 'Gift wrap' down:0 up:50 focus:100 'speech:200:off. '
  wait # five at a time: each is a Java of its own
  waits after 9000 3000 'Gift wrap' down:0 up:50 focus:100 'speech:400:Gift-wrap. Switch'
  waits most 1300 0 Pay down:0 up:50 focus:100
  waits hint 9000 0 Pay down:0 speech:50:Pay up:60 focus:400
  waits again 9000 0 Pay down:0 up:50 focus:100 speech:200:Pay focus:300:element
  waits same 9000 0 Pay down:0 up:50 focus:100:element
  wait
  waits other 9000 0 Pay down:0 up:50 focus:100:view
  waits early 9000 0 Pay down:0 up:50 speech:200:Pay focus:300:early
  waits row 9000 0 Pay down:0 up:50 focus:100 speech:200:Pay focus:300:view
  waits live 9000 0 Pay down:0 up:50 focus:100 speech:200:Pay live:1000
  waits lost 9000 0 Pay down:0 up:50 focus:100:none
  waits before 9000 0 Pay focus:0 speech:10:Milk speech:20:Button down:100 up:150
  wait
  shows() { # what the bar of --captions shows, after these notes
    [[ $("$jdk/bin/java" -cp "$here/classes" dev.talkover.helper.Said "${@:3}" 2> "$here/err") == "$2" ]]
    check "the bar: $1"
  }
  shows "all texts of a stop, on one line" "Pay. Button. Double-tap to activate" down focus $'speech:Pay.\n Button' up speech: 'speech:Double-tap to activate'
  shows "empty on the way to the next one, and there as long as nothing is said" "" down focus speech:Pay up down focus up
  shows "not the late hint of the one before" "Milk" down focus speech:Pay up down 'speech:Double-tap to activate' focus speech:Milk up
  shows "nor when the note of the next one comes after its words" "Milk" down focus speech:Pay up down 'speech:Double-tap to activate' speech:Milk focus:early up
  shows "the words of the element that it is on, after swipes that did nothing" "Pay" down focus speech:Milk up down focus speech:Pay up down up down focus:element up
  shows "the same with what the app says by itself after them" "Pay. Your order is here" down focus speech:Pay up down 'speech:Your order is here' up
  shows "once and in its place what is said again after a swipe that did nothing" "Pay. Button. Double-tap" down focus speech:Pay speech:Button speech:Double-tap up down focus:element speech:Pay speech:Button up
  shows "the words of a row that is drawn again with other ones, or is gone at once" "Pay" down focus speech:Pay focus:view focus:gone up
  shows "the words of one that is gone at once, and not of the one before" "Milk" down focus speech:Pay up down focus:gone speech:Milk up
  shows "after such a one the words of the one before it, when TalkBack goes back" "Pay" down focus speech:Pay up down focus:gone speech:Milk up down focus:element speech:Pay up
  shows "the next row, in the same view" "Milk" down focus speech:Pay up down focus:view speech:Milk up
  shows "twice what TalkBack says twice at one stop" "Pay. Pay" down focus speech:Pay speech:Pay up
  shows "nothing before the first word" ""
  printf 'class AtTop {\n%s\npublic static void main(String[] a) { int[] n = java.util.Arrays.stream(a).mapToInt(Integer::parseInt).toArray(); System.out.print(atTop(n[0], n[1], 20, 10, 90)); }\n}\n' \
    "$(sed -n '/static boolean atTop/,/^  }/p' helper/src/dev/talkover/helper/Bar.java)" > "$here/AtTop.java"
  "$jdk/bin/javac" -d "$here/classes" "$here/AtTop.java" 2> "$here/err"
  lies() { [[ $("$jdk/bin/java" -cp "$here/classes" AtTop "$1" "$2" 2> "$here/err") == "$3" ]]; }
  lies 30 50 false && lies 50 70 false && lies 60 71 true && lies 80 99 true && lies 20 95 true && lies 0 99 false
  check "the bar lies at the bottom, and at the top when the element is under it there; an element under both has it where it covers less"
  # On a busy Mac each can take longer. So "less than" is just below what the mistake would take, or 6000 where the
  # mistake shows in another way, and one that went wrong gets two more tries.
  right() { [[ "$quiet $patience $later" == "$right" ]] && ((took >= least && took < most)); }
  waited() { # which one, what it says, the milliseconds it takes at least and less than, and those TalkBack still gets
    local quiet took patience later try right="$2 $5 0" least=$3 most=$4
    for try in 1 2 3; do
      read -r quiet took patience later _ < "$here/$1"
      right || ((try == 3)) && break
      eval "waits $(< "$here/$1.again")"
      wait
    done
    right
    check "$6: $quiet after $took ms, then $patience"
  }
  waited word true 1200 2600 0 "a word ends the wait a second later"
  waited empty true 2700 6000 15000 "the empty text of a finger that stops TalkBack is no word"
  waited none true 2600 6000 0 "an element without a name gets no more time"
  waited least true 3100 6000 15000 "a move without a word waits as long as it is told"
  waited state true 1200 2600 2500 "a state is not the name"
  waited after true 1400 3300 0 "the name ends the longer wait"
  waited most false 1300 2500 15000 "an end before TalkBack was quiet is told"
  waited hint true 2900 6000 15000 "nor is a hint that comes before the next element a word of it"
  waited again true 1300 2700 0 "an element that is named again after its words has them"
  waited same true 2600 6000 0 "the element of before gets no more time"
  waited other true 2600 6000 15000 "a view that a list uses again for another row does"
  waited early true 1300 2700 0 "words that come before the note of their element, but after it was made, are its own"
  waited row true 1300 2700 0 "also when only its view is known to be the same"
  waited live true 1200 1950 0 "a page that changes does not make the wait longer"
  waited lost true 2600 6000 0 "an element that cannot be told gets no more time"
  waited before true 2650 6000 0 "words from before the finger do not count"
  [[ $(for one in least empty word state none same; do cut -d ' ' -f 5 "$here/$one"; done | tr '\n' ' ') == "true,true true,true false,false false,false false,false false,false " ]]
  check "a name was not heard without a word, also when time is up; not after a state, without a name, or on the element of before"
  whole
}

which_run() {
  goes() { # ios or android, then the arguments
    local said
    said=$("$talkover" "${@:2}" 2>&1)
    if [[ $1 == ios ]]; then [[ $said == "ios ${*:2}" ]]; else [[ $said != ios* ]]; fi
    check "$1: talkover ${*:2}"
  }
  fresh
  printf 'R5CT1234\tdevice\n' >> "$FAKE/devices"
  touch "$FAKE/booted"
  goes ios walk
  goes ios walk --udid AAAAAAAA-0000-0000-0000-00000000000A
  goes ios walk --udid booted
  goes ios doctor
  [[ ! -e $FAKE/asked ]]
  check "a call for iOS does not wait for adb"
  mv "$FAKE/booted" "$FAKE/booting"
  goes ios walk
  [[ ! -e $FAKE/asked ]]
  check "also when only pgrep sees the simulator"
  goes ios walk --udid 5999
  goes android doctor --udid R5CT1234
  goes android doctor --udid emulator-5000
  goes android doctor --android
  goes android doctor --udid booted --android

  finds() { # what a call without --udid says and prints, with the devices of adb
    printf "$1" > "$FAKE/devices"
    "$talkover" "${@:2}" > "$here/out" 2> "$here/err"
  }
  using="No simulator is booted: using the Android emulator $D."
  fresh
  finds "$D\tdevice\nR5CT1234\tdevice\nemulator-5000\toffline\n" walk && said "$using" && lines .type | grep -q step
  check "no simulator, one emulator and a phone: the emulator is walked, and named on stderr"
  fresh
  finds "$D\tdevice\n" doctor
  said "$using"
  check "doctor chooses the same way"
  fresh
  touch "$FAKE/no-xcode"
  finds "$D\tdevice\n" walk && said "$using" && [[ ! -e $FAKE/window ]]
  check "without Xcode too, and Apple's install window stays away"
  fresh
  finds "$D\tdevice\nemulator-5000\tdevice\n" walk
  [[ $? == 2 && ! -e $FAKE/swipes ]] && said "Give --udid: adb shows 2 devices: $D, emulator-5000."
  check "no simulator, two emulators: both are named"
  finds "R5CT1234\tdevice\n" walk && [[ $(< "$here/out") == "ios walk" ]] && said "add --android to use it."
  check "no simulator, only a phone: iOS, and how to walk the phone"
  [[ $("$talkover" walk 2>&-) == "ios walk" ]]
  check "also with a stderr that is closed"
  finds "R5CT1234\tunauthorized\n" walk && [[ $(< "$here/out") == "ios walk" && ! -s $here/err ]]
  check "no simulator, no device: iOS, without a word more"
  finds "$D\tdevice\n" walk --udid "" && [[ $(< "$here/out") == "ios walk --udid " ]]
  check "an empty --udid: iOS, which refuses it"
  finds "$D\tdevice\n" audit && [[ $(< "$here/out") == "ios audit" ]]
  check "audit stays on iOS"
  whole
}

paged() { # a page of four elements in Chrome, after two controls of Chrome and before one more
  fresh
  printf '%s\n' '20|Home. Button||com.android.chrome' '40|Menu. Button||com.android.chrome' '100|Shop. Web view||page' '200|Opening hours. Heading 1||page' \
    '300|Order. Link|Double-tap to activate|page' '400|Call us||page' '30|Review your tabs||com.android.chrome' > "$FAKE/app"
  echo com.android.chrome > "$FAKE/front" && echo com.android.chrome > "$FAKE/top"
  echo '{"page":true,"elements":9}' > "$FAKE/page"
}
order() { lines -r '.index // .reason // .type' | tr '\n' ' '; }

a_page() {
  paged
  walk https://example.com && as_before && cat > "$here/expected" << 'END' && diff "$here/out" "$here/expected"
{"type":"start","schemaVersion":1,"runner":"9.9.9","platform":"android","android":"17","talkback":"17.0","bundleId":"com.android.chrome","browser":"Chrome","browserVersion":"149.0.1"}
{"type":"step","schemaVersion":1,"index":1,"utterance":"Shop. Web view","possiblyTruncated":false,"moved":false,"ring":{"x":10.5,"y":50,"width":105,"height":50},"seconds":1.5}
{"type":"step","schemaVersion":1,"index":2,"utterance":"Opening hours. Heading 1","possiblyTruncated":false,"moved":true,"ring":{"x":10.5,"y":100,"width":105,"height":50},"seconds":1.5}
{"type":"step","schemaVersion":1,"index":3,"utterance":"Order. Link. Double-tap to activate","possiblyTruncated":false,"texts":["Order. Link","Double-tap to activate"],"moved":true,"ring":{"x":10.5,"y":150,"width":105,"height":50},"seconds":1.5}
{"type":"step","schemaVersion":1,"index":4,"utterance":"Call us","possiblyTruncated":false,"moved":true,"ring":{"x":10.5,"y":200,"width":105,"height":50},"seconds":1.5}
{"type":"end","schemaVersion":1,"reason":"page-end","steps":4}
END
  check "an address: the page from its first to its last element, and nothing of Chrome"
  [[ $(tail -5 "$FAKE/am") == "$(printf '%s\n' https://example.com --es com.android.browser.application_id dev.talkover com.android.chrome)" ]] && ! said "No --bundle-id"
  check "it goes to Chrome, in one tab of TalkOver's own"
  [[ $(cat "$FAKE/trees") == $'com.android.chrome page\ncom.android.chrome page' ]]
  check "what was missed is looked up in the page only"
  paged
  walk && [[ $(order) == "start 1 2 3 4 page-end " ]] && ! [[ -e $FAKE/am ]] && [[ $(lines -r 'select(.type == "start") | .browser') == Chrome ]]
  check "a plain walk with Chrome in front: the same"
  paged
  FAKE_MODE=chrome walk --open https://example.com && [[ $(order) == "start 1 2 3 4 page-end " ]]
  check "--open with an address that Chrome opens: the same"
  paged
  sed -i '' '7d' "$FAKE/app" # the page is the last thing on the screen
  walk && [[ $(order) == "start 1 2 3 4 stay page-end " ]]
  check "a page with nothing of Chrome after it ends when TalkBack goes round to Chrome's first control"
  paged
  sed -i '' '/chrome/d' "$FAKE/app"
  walk && [[ $(order) == "start 1 2 3 4 stay page-end " ]]
  check "a page with nothing of Chrome around it, as in a dialog, ends where it goes round"
  paged
  printf '500|Back||com.android.systemui\n' > "$FAKE/bar" && sed -i '' "7r $FAKE/bar" "$FAKE/app" && sed -i '' 7d "$FAKE/app"
  walk && [[ $(order) == "start 1 2 3 4 page-end " ]]
  check "a button of the system after the page ends it too"
  paged
  sed -i '' '3,6d' "$FAKE/app"
  walk
  [[ $? == 1 ]] && said "TalkBack came to no element of the page." && as_before
  check "a page that TalkBack finds nothing in: an error"
  paged
  FAKE_MODE=late-move walk && [[ $(lines -r '.utterance // .type' | tr '\n' ' ') == "start Shop. Web view Opening hours. Heading 1 Order. Link. Double-tap to activate Call us end " ]]
  check "the first element of a page is not left out when TalkBack comes to it late"
  whole
}

past_the_first() {
  for gone in 3 4 1; do # the first element of the page, the second, and the one TalkBack starts at
    paged
    sed -i '' "${gone}s/page\$/lost/; ${gone}s/com.android.chrome\$/lost/" "$FAKE/app"
    FAKE_START=$((gone == 1 ? 1 : 4)) walk && [[ $(order) == "start 1 2 3 4 page-end " ]]
    check "nor when an element was gone before the helper could look: $gone"
  done
  paged
  FAKE_GONE=5 walk && [[ $(order) == "start 1 2 3 4 page-end " && $(lines -r 'select(.index == 1) | .utterance') == "Shop. Web view" ]]
  check "nor is a control of Chrome the first one, when it was gone before the helper could look"
  for mode in in-page in-page-skips-first skips-first; do
    paged
    FAKE_MODE=$mode walk && [[ $(order) == "start 1 2 3 4 page-end " ]]
    check "nor when TalkBack goes past it on its way into the page: $mode"
  done
  whole
}

the_end_of_a_page() {
  paged
  FAKE_MODE=stuck walk --text
  [[ $? == 1 ]] && as_before && said "The page was not walked to its end: TalkBack did not go on. Walk again." && [[ $(tail -3 "$here/out") == "The walk ended, and TalkBack did not get to the end of the page (stayed).
Walk again. What can be the cause:
https"* ]]
  check "a page that was not walked to its end: exit 1, and the list and stderr say so"
  walk && walk --max-steps 1 && ! said "not walked to its end" && fresh && FAKE_MODE=stuck-app walk && [[ $(order) == "start 1 2 stay stay stayed " ]]
  check "not at the end of a page or at its limit, and not in an app"
  paged
  walk --max-steps 1 --text && [[ $(tail -1 "$here/out") == "The walk ended: it made all the moves it was allowed (limit). The page may go on: --max-steps 2 goes further." ]]
  check "the list at the limit names the option that goes further"
  walk --text && [[ $(tail -1 "$here/out") == "The walk is done: TalkBack is at the last element of the page (page-end)." ]]
  check "and says that the page was walked to its end"
  whole
}

first_of() { # what the check says; after `paged` and its change, and with the walk's words in the output
  [[ $? == 0 && $(order | sed 's/stay //g') == "start 1 2 3 4 page-end " && $(lines -r 'select(.index == 1) | .utterance') == "Shop. Web view" ]]
  check "the first element, when $1"
}

its_first() { # the first element of a page
  paged && FAKE_SKIP=5 FAKE_MODE=in-page-skips-always walk
  first_of "TalkBack goes past two each time"
  paged && FAKE_START=3 FAKE_LATE=2 FAKE_MODE=late-move FAKE_STILL=4 walk
  first_of "it comes late, and the move back to it does nothing"
  paged && sed -i '' '/chrome$/d' "$FAKE/app" && FAKE_START=2 FAKE_STILL=1:3 walk
  first_of "nothing of Chrome is before it, and two moves come to nothing"
  paged && FAKE_SKIP=5 FAKE_MODE=in-page-skips-first walk
  first_of "TalkBack goes past two"
  whole
}

its_first_when_passed() {
  paged && sed -i '' 's/^100.*/100|Shop. Web view||page|none/; s/^200.*/200|Opening hours. Heading 1||page|none/' "$FAKE/app" && FAKE_MODE=in-page-skips-first walk
  first_of "it is passed, and has no place"
  paged && FAKE_MODE=in-page-skips-always walk
  first_of "TalkBack goes past it each time"
  for gone in 1 2 3 4 5; do
    paged && FAKE_START=4 FAKE_GONE=$gone FAKE_MODE=in-page-skips-first walk
    first_of "it is passed, and what move $gone comes to is gone"
  done
  paged && sed -i '' '/chrome$/d; s/^100.*/100|Shop. Web view||lost/' "$FAKE/app" && walk
  first_of "nothing of Chrome is before it, and the helper never knows where it is"
  paged && sed -i '' 's/^100.*/100|Shop. Web view||page|260/' "$FAKE/app" && FAKE_MODE=late-move walk
  first_of "it comes late, and the page moves it"
  paged && { sed -n 3,6p "$FAKE/app"; sed -n 1,2p "$FAKE/app"; } > "$FAKE/below" && mv "$FAKE/below" "$FAKE/app" && FAKE_START=6 walk
  first_of "the controls of Chrome come after the page"
  whole
}

its_first_alone() { # the real functions, with a model of TalkBack in place of the swipes: two moves that go wrong in one walk
  sed -n '/^first_of_page() {/,/^}/p; /^turn() {/,/^}/p; /^same_place() {/,/^}/p' run.sh > "$here/model"
  cat >> "$here/model" << 'END'
# The controls of Chrome before the page, its elements, the controls after it, where TalkBack is, what goes wrong.
before=$1 page=$2 after=$3 at=$4 wrong=" $5 " moves=0 edge= pending= late=()
element() { # its fields; `moving`: another place after each move, `bare`: none
  local place="{\"y\":$(($1 * 50 + (${#${(M)wrong:#* moving *}} ? moves : 0)))}"
  [[ $wrong != *' bare '* ]] || place=null
  print -r -- "{\"utterance\":\"Element $(($1 - before))\",\"ring\":$place,\"page\":$((($1 > before && $1 <= before + page)))}" | sed 's/:1}$/:true}/; s/:0}$/:false}/'
}
swipe() {
  local to
  ((++moves)) && moved=false late=()
  [[ -z $pending ]] || { at=$pending pending= edge=; late=("$(element $at)"); }
  [[ $1 == forward ]] && to=$((at + 1)) || to=$((at - 1))
  [[ $wrong != *" lost$moves "* ]] || return 0
  if ((to < 1 || to > before + page + after)); then # once nothing, then round to the other end
    [[ $edge == $1 ]] || { edge=$1; return 0; }
    ((to < 1)) && to=$((before + page + after)) || to=1
  elif [[ $wrong == *' skips '* && $1 == forward ]] && ((at == before)); then
    ((++to))
  fi
  [[ $wrong != *" late$moves "* ]] || { pending=$to; return 0; }
  at=$to edge= moved=true fields=$(element $at)
}
first_of_page "$(element $at)" && print -r -- "$(jq -r .utterance <<< "$first"), TalkBack at $((at - before)), $((moves < 40)) $broken"
END
  for case in "2 3 1 3" "2 3 1 1" "2 3 1 6" "0 3 2 5" "0 2 0 1|lost3 lost5" "0 3 0 3|lost1 lost4 lost7" "2 2 1 4|late1 lost3" "2 3 1 4|skips bare" "2 3 1 1|late2 lost4"; do
    [[ $case == *\|* ]] && wrong=${case#*|} || wrong=
    [[ $(zsh -f "$here/model" ${case%%|*} "$wrong" 2> "$here/err") == "Element 1, TalkBack at 1, 1 " ]]
    check "the first element in a model: controls before, elements, controls after, where TalkBack is: $case"
  done
  [[ $(zsh -f "$here/model" 2 3 1 1 "skips moving" 2> "$here/err") == "Element "*", 1 " ]]
  check "one that is nowhere the same does not keep it going back for ever"
  whole
}

its_first_still() {
  for still in 1 2 3 4 5 6; do
    paged && FAKE_STILL=$still FAKE_MODE=in-page-skips-first walk
    first_of "it is passed, and move $still comes to nothing"
    paged && { sed -n 3,6p "$FAKE/app"; sed -n 1,2p "$FAKE/app"; } > "$FAKE/below" && mv "$FAKE/below" "$FAKE/app" && FAKE_START=6 FAKE_STILL=$still walk
    first_of "the controls of Chrome come after the page, and move $still comes to nothing"
  done
  whole
}

how_far() {
  cp -Rp "$work/repo" "$here/" && sed -i '' 's/--max-moves 200/--max-moves 2/; s/--max-moves\]=500/--max-moves]=6/' "$here/repo/android/run.sh"
  limited() { "$here/repo/bin/talkover" walk --udid $D "$@" > "$here/out" 2> "$here/err"; lines -r 'select(.type == "end") | .reason'; }
  paged
  [[ $(limited) == page-end && $(limited --max-steps 2) == limit && $(limited --max-moves 2) == limit ]]
  check "a page has a limit of its own, unless one is given"
  fresh
  [[ $(limited) == limit ]]
  check "and an app keeps its own"
  sed -i '' 's/back < 200/back < 2/' "$here/repo/android/run.sh" && grep -q 'back < 2)' "$here/repo/android/run.sh"
  found=$?
  paged
  sed -i '' 7d "$FAKE/app"
  [[ $found == 0 && $(FAKE_MODE=slow-far limited) == page-end ]]
  check "also on the way back to the first element"
  whole
}

places() {
  paged
  sed -i '' 's/^300.*/300|Order. Link||page|260/; s/^400.*/400|Call us||page|0/; s/^200.*/200|Opening hours||page|none/' "$FAKE/app"
  walk && [[ $(lines 'select(.index) | .ring.y') == $'50\nnull\n130\nnull' ]]
  check "ring is where the element is after the page scrolled, and null when it is gone or has no height"
  fresh
  sed -i '' 's/^340.*/340|Pay. Button|||200/' "$FAKE/app"
  walk && [[ $(lines 'select(.index) | .ring.y') == $'50\n110\n170' ]]
  check "an app keeps the place of the note"
  paged
  FAKE_LATE=4 FAKE_MODE=late-move walk && [[ $(lines 'select(.index) | .ring.y') == $'50\n100\nnull\n200' ]]
  check "nor is there a ring at an element that TalkBack came to late"
  paged
  sed -i '' 's/^300.*/-|Order. Link||page|200/' "$FAKE/app"
  walk && [[ $(lines 'select(.index) | .ring.y') == $'50\n100\nnull\n200' ]]
  check "nor at one that was gone at once: the helper still has the place of the one before"
  paged
  sed -i '' 's/^300.*/300|Order. Link||lost/' "$FAKE/app"
  walk && [[ $(order) == "start 1 2 3 4 page-end " ]]
  check "an element that is gone before Chrome could say whether it is in the page does not end the walk"
  whole
}

its_words() {
  live() { echo "{\"at\":${at-700},\"type\":\"live\",\"words\":\"$1\",\"here\":${2:-false}}"; }
  speech() { echo "{\"at\":${at-700},\"type\":\"speech\",\"text\":\"$1\"}"; }
  spoken() { lines -r 'if .type == "heard" then "(\(.utterance))" else .utterance // .type end' | tr '\n' '|'; }
  hours="Opening hours. Heading 1" order="Order. Link. Double-tap to activate"
}

by_itself() {
  its_words
  paged
  { live "In 26 minutes"; speech "In 26 minutes"; } > "$FAKE/says-4"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|(In 26 minutes)|$order|Call us|end|" ]] &&
    [[ $(lines 'select(.type == "heard")') == '{"type":"heard","schemaVersion":1,"utterance":"In 26 minutes"}' && $(lines 'select(.index == 2) | has("texts")') == false ]]
  check "what the page says by itself is a line of its own, after the stop"
  walk --text && [[ $(sed -n 3p "$here/out") == "   Said by itself: In 26 minutes" ]]
  check "and one in the list"
  paged
  at=590
  { live "In 26 minutes"; speech "In 26 minutes"; } > "$FAKE/says-first-4"
  unset at
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|(In 26 minutes)|$order|Call us|end|" ]]
  check "also when it comes before the words of the element"
  paged
  { live "In 26 minutes"; speech "In 26 minutes"; } > "$FAKE/says-later-4"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|(In 26 minutes)|$order|Call us|end|" ]] && ! said "TalkBack also said"
  check "also when it comes after the line of the stop"
  paged
  { at=510 live "In 26 minutes"; at=511 speech "In 26 minutes"; } > "$FAKE/says-early-5"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|(In 26 minutes)|$order|Call us|end|" ]]
  check "also when it comes after the finger, before TalkBack goes on"
  paged
  live "In 26 minutes" > "$FAKE/says-4" && speech "In 26 minutes" > "$FAKE/says-later-4"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|(In 26 minutes)|$order|Call us|end|" ]]
  check "also when the page changed just before the answer, and TalkBack said it after"
  paged
  live "In 26 minutes" > "$FAKE/says-4" && speech "In 26 minutes" > "$FAKE/says-later-4"
  FAKE_MODE=cut-page walk && [[ -e $FAKE/slow && $(spoken) == "start|Shop. Web view|$hours|(In 26 minutes)|$order|Call us|end|" ]] && ! said "TalkBack also said"
  check "also when that answer was cut off, and asked for again"
  paged
  { live "In 26 minutes"; speech "In 26 minutes"; } > "$FAKE/says-5"
  FAKE_LATE=4 FAKE_MODE=late-move walk && [[ $(spoken) == "start|Shop. Web view|$hours|stay|$order|(In 26 minutes)|Call us|end|" ]]
  check "after the line of its stop, also when TalkBack came to that one late"
  paged
  { at=590 live "In 26 minutes"; at=591 speech "In 26 minutes"; } > "$FAKE/says-before-5"
  FAKE_LATE=4 FAKE_MODE=late-move walk && [[ $(spoken) == "start|Shop. Web view|$hours|stay|(In 26 minutes)|Double-tap to activate|Call us|end|" ]]
  check "and before it when it came during the stop before"
  paged
  { live "Done"; speech "Done"; } > "$FAKE/says-7"
  FAKE_LATE=6 FAKE_MODE=late-move walk && [[ $(spoken) == "start|Shop. Web view|$hours|$order|Call us|stay|(Done)|end|" ]]
  check "also when TalkBack left the page late"
  whole
}

by_the_element() {
  its_words
  paged
  speech "In 26 minutes" > "$FAKE/says-4"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours. In 26 minutes|$order|Call us|end|" ]]
  check "not words that no live region has"
  paged
  live "Order received" > "$FAKE/says-first-5" && speech "Order received" > "$FAKE/says-5"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|$order|(Order received)|Call us|end|" ]]
  check "an element whose name is the first word of it keeps its own"
  paged
  sed -i '' 's/^300.*/300|Saved||page/' "$FAKE/app" && live Saved > "$FAKE/says-first-5"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|Saved|Call us|end|" ]]
  check "an element with the same words as the live region keeps them"
  paged
  sed -i '' 's/^300.*/300|Saved||page/' "$FAKE/app" && live Saved > "$FAKE/says-4" && at=580 && speech Saved > "$FAKE/says-before-5" && unset at
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|Saved|Call us|end|" ]]
  check "also when they come before the note of the element"
  paged
  sed -i '' 's/^300.*/300|Group||page/' "$FAKE/app" && printf '\\n\\n\\nOrder\\nIn 26 minutes' > "$FAKE/words-5" && { live "In 26 minutes"; speech "In 26 minutes"; } > "$FAKE/says-5"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|Group|(In 26 minutes)|Call us|end|" ]]
  check "a live region inside the element is not the element"
  paged
  sed -i '' 's/^300.*/300|Saved||page/' "$FAKE/app" && live Saved > "$FAKE/says-4"
  { at=620 speech "In list. 3 items"; at=630 speech Saved; } > "$FAKE/says-before-5"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|In list. 3 items. Saved|Call us|end|" ]]
  check "nor does it take the name of an element that TalkBack says after something else"
  paged
  sed -i '' 's/^300.*/300|In 27 minutes. Status||page/' "$FAKE/app" && { live "In 26 minutes" true; speech "In 26 minutes"; } > "$FAKE/says-5"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|In 27 minutes. Status|(In 26 minutes)|Call us|end|" ]]
  check "a live region that changes while TalkBack is on it: its words of then, and a line for the new ones"
  paged
  sed -i '' 7d "$FAKE/app" && { live "Done"; speech "Done"; } > "$FAKE/says-later-6"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|$order|Call us|(Done)|stay|end|" ]]
  check "also at the last element"
  paged
  { live "Hello"; speech "Hello"; } > "$FAKE/says-3"
  walk && [[ $(spoken) == "start|Shop. Web view|(Hello)|$hours|$order|Call us|end|" ]]
  check "and at the first"
  paged
  sed -i '' 's/^300.*/300|In list. Milk||page/' "$FAKE/app" && echo Milk > "$FAKE/words-5" && { live Milk; speech Milk; } > "$FAKE/says-5"
  walk && [[ $(spoken) == "start|Shop. Web view|$hours|In list. Milk|(Milk)|Call us|end|" ]]
  check "also when its words are the name that TalkBack has just said, after other words"
  fresh
  { live "In 26 minutes"; speech "In 26 minutes"; } > "$FAKE/says-2"
  walk && [[ $(lines -r 'select(.index == 2) | .utterance') == *"In 26 minutes" ]] && ! lines .type | grep -q heard
  check "an app keeps them in the line of the stop, as before"
  whole
}

short_waits() {
  quick="$here/repo/bin/talkover"
  cp -Rp "$work/repo" "$here/" && sed -i '' 's/^link_limit=10/link_limit=2/; s/^page_limit=30/page_limit=3/' "$here/repo/android/run.sh"
  not_there() { # the words to expect, then what the walk gets; after `paged` and its change
    "$quick" walk --udid $D "${@:2}" > "$here/out" 2> "$here/err"
    [[ $? == 2 && ! -s $here/out && ! -e $FAKE/swipes ]] && said "$1" && as_before
    check "exit 2, no lines: ${FAKE_MODE:+$FAKE_MODE, }$1"
  }
  page_says() { printf '%s\n' "$@" > "$FAKE/page"; }
}

# run.sh as it is, with real pauses. A slow Mac makes all of it only longer: so these look at how long it takes at least, and
# at limits that are reached, or are far away.
by_the_real_clock() { # the change of a limit in run.sh, the seconds that the walk takes at least, then its arguments
  cp -Rp "$work/as-it-is/" "$here/real" && sed -i '' -E "$1" "$here/real/android/run.sh"
  touch "$FAKE/real-time"
  SECONDS=0
  "$here/real/bin/talkover" walk --udid $D --max-steps 1 "${@:3}" > "$here/out" 2> "$here/err"
  code=$?
  ((SECONDS >= $2))
}
still_busy() { grep -c "^The walk is still busy: TalkBack has not come" "$here/err"; }

the_clock_of_the_mac() {
  copy=$work/repo/android/run.sh
  ! grep -n -E 'SECONDS|EPOCH|epochtime|strftime|%D\{|date[ )]|time\b.*perl|perl.*\btime\b|alarm 5|100\.0\)\) *=' "$copy" && [[ $(grep -c 'alarm 10; exec' "$copy") == 1 &&
    $(grep -c 'FAKE/clock' "$copy") == $(grep -c -E 'SECONDS|EPOCHREALTIME' run.sh) ]]
  check "the other groups have a run.sh that reads no clock but theirs"
  paged
  by_the_real_clock "" 4 --pause 2 && ((code == 0))
  check "two pauses of two seconds"
  fresh
  FAKE_MODE=helper-never by_the_real_clock "s/^helper_limit=.*/helper_limit=2/" 2
  [[ $? == 0 && $code == 1 ]] && said "The helper did not come on within 2 seconds."
  check "the limit for the helper"
  fresh
  FAKE_MODE=never-on by_the_real_clock "s/^talkback_limit=.*/talkback_limit=2/" 2
  [[ $? == 0 && $code == 1 ]] && said "TalkBack did not come on within 2 seconds."
  check "the limit for TalkBack"
  fresh
  FAKE_MODE=never-on by_the_real_clock "s/^talkback_limit=.*/talkback_limit=3/; s/^way_limit=.*/way_limit=1/" 3
  [[ $(still_busy) == 1 ]]
  check "the limit without a first element"
  fresh
  by_the_real_clock "s/^way_limit=.*/way_limit=9999/" 0 && [[ $code == 0 && $(still_busy) == 0 ]]
  check "and no word before that one"
  whole
}

links_by_that_clock() {
  fresh
  by_the_real_clock "s/^link_limit=.*/link_limit=9999/" 1 --open app://x && ((code == 0)) && ! said "stand still"
  check "a link: the screen stands still"
  fresh
  FAKE_MODE=moves by_the_real_clock "s/^link_limit=.*/link_limit=2/" 2 --open app://x && ((code == 0))
  check "its limit, when the screen does not"
  paged && for count in {1..900}; do echo "{\"page\":true,\"elements\":$count}"; done > "$FAKE/page"
  by_the_real_clock "s/^page_limit=.*/page_limit=2/" 2 https://example.com && ((code == 0)) && [[ $(grep -c . "$FAKE/pages") -lt 900 ]]
  check "the limit of a page that never stands still"
  paged && echo '{"page":true,"elements":0}' > "$FAKE/page"
  by_the_real_clock "s/^page_limit=.*/page_limit=2/" 2 https://example.com && ((code == 2)) && said "The page did not load within 2 seconds"
  check "and of one that does not come"
  paged
  by_the_real_clock "s/^page_limit=.*/page_limit=9999/" 1 https://example.com && ((code == 0))
  check "a page that is there"
  whole
}

no_page() {
  short_waits
  paged && page_says '{"page":false,"toolbar":true,"elements":0}'
  not_there "The walk did not start: The page did not load within 3 seconds: https://example.com" https://example.com
  paged && page_says '{"page":false,"toolbar":true,"elements":0}'
  not_there "Chrome shows no web page on $D"
  paged && page_says 'java.io.IOException: Timeout'
  not_there "The walk did not start: The page did not load within 3 seconds: https://example.com" https://example.com
  paged && page_says '{"page":true,"elements":0}'
  not_there "The walk did not start: The page did not load within 3 seconds: https://example.com/a" "https://me:secret@example.com/a?token=secret#x"
  ! said secret
  check "nothing secret of an address is in a message"
  for address in $'https://me:secret@example.com/\xff' "https:///me:secret@example.com/" "https://me:secret?x@example.com/"; do
    name=$(printf %s "$address" | LC_ALL=C tr '\377' '?')
    LC_ALL=en_US.UTF-8 "$quick" walk --udid $D "$address" > "$here/out" 2> "$here/err"
    [[ $? != 0 && ! -s $here/out ]] && ! said secret && ! said "regex"
    check "nor of one that is not written well: $name"
  done
  paged && page_says '{"page":true,"elements":0}' '{"page":true,"elements":7,"error":"\nThis site can’t be reached\nlocalhost refused to connect.\nERR_CONNECTION_REFUSED\nReload"}'
  not_there "Chrome could not get the page, so no walk was made: https://example.com (This site can’t be reached, ERR_CONNECTION_REFUSED)" https://example.com
  paged && page_says '{"page":false,"elements":0}'
  not_there "Chrome shows no web page on $D, so no walk was made. Open a page in Chrome, or give its address." https://example.com
  paged && page_says '{"page":true,"elements":7,"error":"This page isn’t working\nHTTP ERROR 500"}'
  not_there "(This page isn’t working, HTTP ERROR 500)" https://example.com
  paged && page_says '{"page":true,"elements":12,"error":"Your connection is not private\nAttackers might be trying to steal your information\nNET::ERR_CERT_AUTHORITY_INVALID\nAdvanced"}'
  not_there "Chrome could not get the page, so no walk was made: https://example.com (Your connection is not private, NET::ERR_CERT_AUTHORITY_INVALID)" https://example.com
  for plain in "" "--bundle-id com.android.chrome"; do
    paged && page_says '{"page":false,"elements":0}'
    not_there "Chrome shows no web page on $D" $plain
  done
  whole
}

first_screen() {
  short_waits
  first="Chrome shows its first screen on $D, and its buttons accept Chrome's terms"
  paged && FAKE_MODE=chrome-first-run not_there "$first" https://example.com
  [[ ! -e $FAKE/installed.apk ]]
  check "and nothing was installed or turned on for that"
  paged && FAKE_MODE=chrome-first-run not_there "$first" --open https://example.com
  paged && echo com.android.chrome/org.chromium.chrome.browser.firstrun.FirstRunActivity > "$FAKE/top" && not_there "$first"
  for top in com.android.chrome/x.FirstRunActivity com.android.chrome; do
    fresh && echo $top > "$FAKE/top"
    "$quick" walk --udid $D --open app://x > "$here/out" 2> "$here/err" && lines .type | grep -q step
    check "a link of an app, with Chrome in front before it: $top"
  done
  whole
}

a_slow_page() {
  short_waits
  paged && page_says '{"page":false,"elements":0}' '{"page":true,"elements":0}' '{"page":true,"elements":3}' '{"page":true,"elements":40}'
  walk https://example.com && [[ $(order) == "start 1 2 3 4 page-end " && $(grep -c . "$FAKE/pages") -ge 7 ]]
  check "a page that comes later is waited for, until no more elements come"
  paged && for count in {1..900}; do echo "{\"page\":true,\"elements\":$count}"; done > "$FAKE/page"
  "$quick" walk --udid $D https://example.com > "$here/out" 2> "$here/err" && [[ $(order) == "start 1 2 3 4 page-end " && $(seconds) == 3 ]]
  check "but a page that never stands still is walked, after 3 seconds"
  paged && page_says '{"page":true,"elements":0}'
  no_time
  "${own_group[@]}" "$talkover" walk --udid $D https://example.com > "$here/out" 2> "$here/err" &
  pid=$!
  wait_for test -s "$FAKE/pages" && kill -INT -$pid
  go_on
  wait $pid
  [[ $? == 1 && ! -s $here/out ]] && said "The walk was stopped." && as_before
  check "a Ctrl-C while the page loads ends it at once"
  whole
}

refuse() { # the words, then the arguments
  "$talkover" walk --udid $D "${@:2}" > "$here/out" 2> "$here/err"
  [[ $? == 1 && ! -s $here/out && ! -e $FAKE/am ]] && said "$1"
  check "exit 1: $1"
}

an_address_with_a_password() {
  # The same list as on iOS: made-up names and passwords, also in addresses that are not right.
  nothing_secret() { # of $address, in what the command $1 wrote; not ok when the line before it was not
    local before=$? name
    name=$(printf %s "$address" | LC_ALL=C tr '\377' '?') # not in the words for check: it would see the status of tr
    ((before == 0)) && ! LC_ALL=C grep -q 'myname\|secret\|4711' "$here/out" "$here/err" && ! said "regex"
    check "nothing secret is said, $1: $name"
  }
  local count=0
  while IFS= read -r address; do
    ((count += 1))
    fresh
    if [[ $address != [hH][tT][tT][pP]*://[!/]* ]]; then # these take seconds, and two of them come below
      walk "$address" < /dev/null
      [[ $? == 1 && ! -s $here/out && -s $here/err ]]
      nothing_secret "refused"
    fi
    [[ $address != --* ]] || continue # no option takes it as a value
    FAKE_MODE=no-app walk --open "$address" < /dev/null
    [[ $? == 2 ]] && said "The link was not opened."
    nothing_secret --open
  done < <(cat ../tests/addresses.txt; printf 'https://myname:secret/secret@example.com/\377\n')
  ((count == $(wc -l < ../tests/addresses.txt) + 1 && count > 20))
  check "every address of the list"
  for address in "https://myname:secret@example.com/a?token=secret" "https://myname:secret/secret@example.com/a" "https://secret==@example.com"; do
    paged && echo '{"page":true,"elements":7,"error":"This site can’t be reached\nERR_CONNECTION_REFUSED"}' > "$FAKE/page"
    walk "$address"
    [[ $? == 2 && ! -s $here/out ]] && said "Chrome could not get the page, so no walk was made: "
    nothing_secret "no page"
    for option in --bundle-id --max-steps --pause; do
      fresh
      walk $option "$address"
      [[ $? != 0 && -s $here/err ]]
      nothing_secret $option
    done
    FAKE_MODE=no-activity walk --open "$address"
    [[ $? == 2 ]] && said "Android did not say which app opened the link"
    nothing_secret "--open, and Android does not say which app"
    "$talkover" doctor --udid $D "$address" > "$here/out" 2> "$here/err"
    [[ $? == 1 && -s $here/err ]]
    nothing_secret doctor
  done
  for address in https://myname:secret@example.com https://myname:secret; do
    "$talkover" walk --android --udid $address > "$here/out" 2> "$here/err"
    [[ $? == 1 ]] && said "take a serial"
    nothing_secret --udid
    TALKOVER_UDID=$address "$talkover" doctor --android > "$here/out" 2> "$here/err"
    [[ $? == 1 ]] && said "take a serial"
    nothing_secret TALKOVER_UDID
  done
  paged
  refuse "A link has no line breaks." --open $'shop://myname:secret#\nsecret@orders'
  for address in "myname:secret#x@example.com" "myname:4711/4711@example.com"; do
    refuse "Write the whole address, such as https://example.com. In a name and a password, write / as %2F, ? as %3F and # as %23." "$address"
  done
  for address in "https://mastodon.social/@name https://mastodon.social/@name" "https://example.com/?mail=me@example.com https://example.com/" "https://example.com:8080/a https://example.com:8080/a"; do
    paged && echo '{"page":true,"elements":7,"error":"This site can’t be reached"}' > "$FAKE/page"
    walk "${address% *}"
    [[ $? == 2 ]] && said "Chrome could not get the page, so no walk was made: ${address#* } (This site"
    check "an address of every day is shown: ${address% *}"
  done
  whole
}

an_address() {
  reached() { [[ $(sed -n 6p "$FAKE/am") == "$1" ]]; }
  for address in https://example.com "https://example.com/?q='\"\$(touch $here/ran)\`touch $here/ran\`;touch $here/ran&b=1 2"; do
    paged
    walk "$address" && [[ ! -e $here/ran ]] && reached "$address"
    check "an address goes to Chrome as it is, never as code: $address"
  done
  paged
  walk HTTPS://Example.com/A && reached https://Example.com/A
  check "only the scheme in small letters: Android knows no other"
  paged
  "$talkover" walk https://example.com --silent --udid $D > "$here/out" 2> "$here/err" && reached https://example.com && [[ ! -e $FAKE/voice ]]
  check "it can stand before the options"
  paged
  refuse "Write https://example.com for a web page." example.com
  refuse "Write https://com.example.basket for a web page." com.example.basket
  refuse "Write https://localhost.example for a web page." localhost.example
  for nearby in 192.168.1.4 192.168.1.4:3000 0.0.0.0:3000/a my-mac.local:3000 my-mac:3000; do
    refuse "Write http://$nearby for a web page." $nearby
  done
  refuse "Write https://1.example.com/a:3000 for a web page." 1.example.com/a:3000
  refuse "Give a link of an app to --open: --open basket://orders" basket://orders
  refuse "Give a link of an app to --open: --open basket://orders" localhost:abc
  refuse "Write the whole address, such as https://example.com." "https://?a=1"
  for address in "mymac:3000/?token=secret" "mymac/?token=secret" "me:secret@example.com" "example.com/?token=secret" "shop://me:secret@x?token=secret" \
    $'me:secret\xff@example.com' "me:secret#x@example.com" "me:secret/x@example.com" "shop:/me:secret@x" "/me:secret@example.com" "--url=https://me:secret@example.com"; do
    name=$(printf %s "$address" | LC_ALL=C tr '\377' '?')
    LC_ALL=en_US.UTF-8 "$talkover" walk --udid $D "$address" > "$here/out" 2> "$here/err"
    [[ $? == 1 ]] && ! said secret
    check "nothing secret is in a refusal: $name"
  done
  paged
  refuse "Unknown option on Android: shop" shop
  refuse "Write the whole address, such as https://example.com." https://
  refuse "Give one address, not two." https://example.com localhost
  refuse "Give an address or --open, not both." https://example.com --open app://x
  refuse "Give an address or --open, not both." --open app://x https://example.com
  "$talkover" doctor --udid $D https://example.com > "$here/out" 2> "$here/err"
  [[ $? == 1 ]] && said "Unknown option on Android: https://example.com"
  check "doctor takes no address"
  whole
}

listen() {
  # A server that only takes connections; its port is free, so no other check has it.
  /usr/bin/perl -MIO::Socket::INET -e '$| = 1; $s = IO::Socket::INET->new(Listen => 9, LocalAddr => "127.0.0.1") or die; print $s->sockport, "\n"; while ($c = $s->accept) { close $c }' "$here/" > "$here/port" &
  server=$!
  wait_for test -s "$here/port" && port=$(< "$here/port")
}

on_this_mac() {
  listen
  paged
  walk $'localhost:'$port$'/\xff' && grep -q "no-rebind tcp:$port" "$FAKE/reverses" && ! said regex
  check "also with a byte in it that is no UTF-8"
  for address in localhost:$port "127.0.0.1:$port/a?b=1" "http://localhost:$port/#x" "http://me@LOCALHOST:$port"; do
    paged
    walk "$address" && [[ $(order) == "start 1 2 3 4 page-end " && $(cat "$FAKE/reverses") == "$(printf '%s\n' --list "--no-rebind tcp:$port tcp:$port" "--remove tcp:$port")" ]] &&
      [[ $(sed -n 6p "$FAKE/am") == "http://${address#http://}" ]]
    check "$address, as it was typed: the port comes through adb, and goes away at the end"
  done
  paged
  echo "host-7 tcp:$port tcp:$port" > "$FAKE/reverse"
  walk localhost:$port && [[ $(cat "$FAKE/reverses") == --list ]]
  check "a port that somebody else has brought there is used, and stays"
  paged
  echo "host-7 tcp:$port tcp:9" > "$FAKE/reverse"
  walk localhost:$port
  [[ $? == 2 && $(cat "$FAKE/reverses") == --list && ! -e $FAKE/am ]] && said "port $port goes to tcp:9 on this Mac"
  check "exit 2: it goes to another port, and that is left as it is"
  paged
  echo "host-7 tcp:1$port tcp:9" > "$FAKE/reverse"
  walk localhost:$port && [[ $(cat "$FAKE/reverse") == "host-7 tcp:1$port tcp:9" ]]
  check "one of another port does not matter"
  paged
  FAKE_MODE=no-reverse walk localhost:$port
  [[ $? == 2 && ! -e $FAKE/am ]] && said "adb cannot bring $D to http://localhost:$port on this Mac: adb: error: cannot bind listener: Permission denied" && ! grep -q remove "$FAKE/reverses"
  check "exit 2: adb cannot do it, in its own words"
  kill $server && wait $server 2> /dev/null
  whole
}

a_port_goes_away() {
  listen
  paged
  FAKE_MODE=chrome-first-run walk localhost:$port
  [[ $? == 2 && $(tail -1 "$FAKE/reverses") == "--remove tcp:$port" ]]
  check "it goes away too when no walk was made"
  paged
  start_walk localhost:$port && kill -INT -$pid
  go_on
  wait $pid
  [[ $? == 1 && $(tail -1 "$FAKE/reverses") == "--remove tcp:$port" ]] && as_before
  check "and after a Ctrl-C in the middle"
  for signal in INT:130 TERM:143 HUP:129; do
    paged
    hold
    FAKE_MODE=chrome-slow-am "${own_group[@]}" "$talkover" walk --udid $D localhost:$port > "$here/out" 2> "$here/err" &
    pid=$!
    wait_for test -e "$FAKE/am" && kill -${signal%:*} -$pid
    go_on
    wait $pid
    [[ $? == "${signal#*:}" && $(tail -1 "$FAKE/reverses") == "--remove tcp:$port" ]]
    check "and before the walk has started: exit ${signal#*:}"
  done
  paged
  FAKE_MODE=taken-between walk localhost:$port
  [[ $? == 2 ]] && ! grep -q remove "$FAKE/reverses"
  check "a port that somebody made just before us is not taken away"
  for signal in INT TERM HUP; do
    paged
    hold
    FAKE_MODE="chrome-first-run slow-remove" "${own_group[@]}" "$talkover" walk --udid $D localhost:$port > "$here/out" 2> "$here/err" &
    pid=$!
    wait_for test -e "$FAKE/removing" && kill -$signal -$pid
    go_on
    wait $pid
    [[ ! -s $FAKE/reverse ]]
    check "a $signal while it is taken away does not keep it there"
  done
  for signal in INT TERM HUP; do
    paged
    hold
    FAKE_MODE=slow-reverse "${own_group[@]}" "$talkover" walk --udid $D localhost:$port > "$here/out" 2> "$here/err" &
    pid=$!
    wait_for test -s "$FAKE/reverse" && kill -$signal -$pid
    go_on
    wait $pid
    [[ -e $FAKE/reverses && ! -s $FAKE/reverse ]]
    check "nor does a $signal before adb has answered"
  done
  paged
  walk "https://example.com/localhost:$port" && walk "https://localhost.example.com" && walk "https://example.com?@localhost:$port" && [[ ! -e $FAKE/reverses ]]
  check "no other address needs it"
  kill $server && wait $server 2> /dev/null
  paged
  walk localhost:$port
  [[ $? == 2 && ! -s $here/out && ! -e $FAKE/am && ! -e $FAKE/reverses ]] && said "Nothing answers at http://localhost:$port on this Mac."
  check "exit 2: nobody listens there"
  whole
}

over_the_page() {
  asks='{"page":true,"toolbar":true,"elements":9,"over":"localhost:3000 says\n\n\u001b]0;Are you still there?"}'
  asked='"localhost:3000 says,  ]0;Are you still there?"' # no character that a terminal obeys
  covered() { # a page with a dialog of Chrome after its second element; $1: what the helper says of the page from then on
    paged
    sed -i '' '4a\
600|Are you still there?||com.android.chrome\
700|OK. Button||com.android.chrome
' "$FAKE/app"
    printf '%s\n' "$@" > "$FAKE/page-later"
  }
  breaks_off() { # the lines and the words to expect
    [[ $? == 1 && $(order) == "start $1error " && $(tail -1 "$here/out" | jq -r .message) == "$2" ]] && said "$2" && as_before
  }
  message="Something of Chrome is over the page: $asked. Answer it on $D, and walk again."
  covered "$asks"; walk https://example.com
  breaks_off "1 2 " "$message"
  check "a dialog of Chrome in the middle of a page: an error with its words, and not the end of the page"
  covered "$asks"; FAKE_LATE=4 FAKE_MODE=late-move walk https://example.com
  breaks_off "1 2 stay " "$message"
  check "the same when TalkBack came to it late"
  paged && echo "$asks" > "$FAKE/page-later"; FAKE_MODE=stuck walk https://example.com
  breaks_off "1 2 3 stay stay " "$message"
  check "the same when TalkBack stays where it was"
  covered "$asks"; walk https://example.com --text
  grep -q "^The walk broke off, so this list is not whole: Something of Chrome" "$here/out" && ! grep -q "is done" "$here/out"
  check "and the list says that it is not whole"
  for gone in '{"page":false,"toolbar":false,"elements":0}' '{"page":true,"toolbar":true,"elements":0}' '{"page":true,"elements":7,"error":"No internet"}'; do
    covered "$gone"; walk https://example.com
    breaks_off "1 2 " "The page is not in front any more: something is over it, or Chrome left it. Look at $D, and walk again."
    check "a page that is not there any more at the end: $gone"
  done
  covered 'java.io.IOException: Timeout'; walk https://example.com
  breaks_off "1 2 " "The helper on the device gave no answer in time."
  check "no answer about the page at its end: an error that says so"
  paged && echo "$asks" > "$FAKE/page-later"; walk https://example.com --max-steps 1
  breaks_off "1 2 " "$message"
  check "a dialog that comes at the last move of --max-steps: an error, and not the limit"
  paged && walk https://example.com --max-steps 1 && [[ $(order) == "start 1 2 limit " ]]
  check "without one it is the limit"
  paged && printf '%s\n' '{"page":true,"elements":9}' '{"page":true,"elements":0}' '{"page":true,"elements":9}' > "$FAKE/page-later"
  walk https://example.com && [[ $(order) == "start 1 2 3 4 page-end " ]]
  check "a page without elements for a moment is still there"
  paged && printf '%s\n' "$asks" '{"page":true,"elements":9}' > "$FAKE/page-later"
  walk https://example.com && [[ $(order) == "start 1 2 3 4 page-end " ]]
  check "a dialog that somebody answered before the first element is over"
  paged && sed -i '' '/page$/d' "$FAKE/app" && for row in {1..40}; do echo "20|OK $row||com.android.chrome"; done >> "$FAKE/app" && echo "$asks" > "$FAKE/page-later"
  walk https://example.com
  breaks_off "" "$message"
  check "a dialog before TalkBack came to the page"
  short_waits
  paged && page_says "$asks"
  not_there "Chrome asks something over the page, so no walk was made: $asked. Answer it on $D, and walk again." https://example.com
  whole
}

alone() { # a group, with a folder of its own
  trap - EXIT INT TERM HUP
  set +m
  here=$work/$1
  mkdir "$here" && : > "$here/err"
  "$1"
}

# The groups side by side, each in a process group of its own, and what they print one after the other.
most=12 # at a time
groups=(goes_back broken_off talkback_goes_off what_was_set old_values by_hand by_hand_again other_services the_lines
  the_same_twice late_names names_not_heard the_first the_first_again no_element late_ones the_way the_screen
  an_app_that_ended more_lines not_reached nothing_missed what_is_printed the_list a_link from_the_environment
  help_after_a_command refusals the_build the_wait which_run a_page past_the_first the_end_of_a_page its_first
  its_first_when_passed its_first_still its_first_alone how_far places by_itself by_the_element the_clock_of_the_mac
  links_by_that_clock no_page first_screen a_slow_page over_the_page an_address an_address_with_a_password on_this_mac
  a_port_goes_away)
for group in "$@"; do
  [[ " ${groups[*]} " == *" $group "* ]] || { echo "There is no group $group. The groups: ${groups[*]}" >&2; exit 1; }
done
(($# == 0)) || groups=("$@")
too_long() { # no group has come to its end in 15 minutes
  local before= now=0
  until [[ $now == "$before" ]]; do
    before=$now
    /bin/sleep 900
    now=$(ls "$work" | grep -c '\.whole$')
  done
  for group in "${groups[@]}"; do [[ -e $work/$group.whole ]] || echo "FAIL  the group does not end: $group"; done
  kill -TERM $$
}
set -m
{ (trap - EXIT INT TERM HUP; too_long) < /dev/null & } 2> /dev/null
set +m
for group in "${groups[@]}"; do
  until running=($(jobs -rp)); ((${#running[@]} <= most)); do /bin/sleep 0.1; done # one more, for too_long
  set -m # only here; bash and the group both make the process group, and the later one can complain
  { (alone "$group") < /dev/null > "$work/$group.log" 2>&1 & } 2> /dev/null
  set +m
  jobs_of+=($!)
done
for i in "${!groups[@]}"; do
  wait "${jobs_of[i]}" 2> /dev/null || true # its exit code can be lost: macOS gives the numbers of processes out again
  echo "# ${groups[i]//_/ }"
  cat "$work/${groups[i]}.log"
  [[ -e $work/${groups[i]}.whole ]] || { echo "FAIL  the group ended before its last check"; failed=1; }
  [[ $(cat "$work/${groups[i]}.whole" 2> /dev/null) == 0 ]] && ! grep -q '^FAIL' "$work/${groups[i]}.log" || failed=1
  ! grep -q ': command not found$' "$work/${groups[i]}.log" || { echo "FAIL  a command does not exist"; failed=1; }
done
exit $failed
