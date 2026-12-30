#!/bin/zsh -f
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Walks the screen that is showing in a booted iOS Simulator with VoiceOver, runs Apple's accessibility
# audit on it, or dumps its accessibility tree, and prints JSON lines; everything from xcodebuild goes to a
# log file. `doctor` checks whether this Mac can do that. The site describes the lines (docs/src/content/docs/
# json-output.md), and how this script and the runner talk (how-it-works.mdx). The runner is built first when
# its source has changed.
#
# zsh, not bash: a command that a script starts with & ignores SIGINT from its first moment. bash cannot
# trap a signal that was ignored at the start, zsh can.
zmodload zsh/system zsh/datetime zsh/zselect
trap - INT TERM HUP # during the checks and the build a signal simply ends this script
trap '' PIPE        # a reader of stdout that went away is handled in copy
setopt no_bg_nice   # zsh gives commands started with & a lower priority

here=${0:A:h} # the folder of this script; inside a function $0 is the function's name
oldest=27.2 # of Xcode and iOS that run.sh accepts; later ones too, also a later major version
why="On 27.0 VoiceOver breaks after it was turned off and on, which every walk does; 27.1 was never tried."
link_limit=10 # seconds for a link to open and for the screen to stand still
limits=https://jeltehomminga.github.io/talkover/limits/#what-voiceover-can-get-wrong
kinds=(contrast elementDetection hitRegion sufficientElementDescription dynamicType textClipped trait)
me=${TALKOVER_COMMAND:-$0} # what the usage and the help call this command: bin/talkover hands over its own name
usage="Usage: $me walk [--udid <udid>] [--bundle-id <id>] [--open <link>] [--max-repeats n] [--max-silent n] [--max-steps n] [--pause seconds] [--pictures folder] [--text] [--out file]
       $me audit [--udid <udid>] [--bundle-id <id>] [--kinds contrast,hitRegion] [--out file]
       $me tree [--udid <udid>] [--bundle-id <id>] [--out file]
       $me turn [--udid <udid>] --orientation portrait|landscape
       $me doctor [--udid <udid>]
       $me --version
Without --udid, a command uses the simulator in TALKOVER_UDID, or else the one booted simulator with iOS $oldest or later;
without --bundle-id, the app in front.
--open opens a link first, such as basket://orders, and walks when its app is in front and the screen stands still,
or after about $link_limit seconds all the same.
When no simulator is booted, walk and doctor of ${TALKOVER_COMMAND:-bin/talkover} use the one Android emulator that runs. ${TALKOVER_COMMAND:-bin/talkover} help --android has the rest.
The kinds, all by default: ${(j:, :)kinds}.
--max-moves is another name for --max-steps: the walk stops after that many moves, 200 by default.
--out writes the JSON lines into that file, made or overwritten, instead of stdout.
--text prints the list that a terminal gets, also into a pipe or a file; with --out the JSON lines go into the file and the list to stdout."
help="$usage

Examples, with your app open on a booted simulator:
  $me doctor
  $me walk --max-steps 12 --pictures \"\$TMPDIR/walk\"
  $me audit --kinds contrast,hitRegion

To compare two walks, without a simulator: ${TALKOVER_COMMAND:-${here:h}/bin/talkover} diff --help
In a terminal, walk prints the words of each stop, and doctor a list. Into a file or a pipe they print JSON lines, as the other commands always do. Messages go to stderr: https://jeltehomminga.github.io/talkover/json-output/
Exit codes:
  0      the command ran to its end, also at a limit or with an incomplete audit; doctor: every check passed
  1      it could not run (a wrong option, a held lock, a failed build), ended with an error or was stopped. stderr says why
  2      not ready: Xcode older than $oldest, the simulator not booted, not found or older than iOS $oldest, none or
         several booted without --udid, not one app in front without --bundle-id, a link that did not open or that iOS
         asks about; doctor: a check failed. stderr says why
  128+n  signal n came during the checks or the build, before the runner started; 130 for Ctrl-C"
usage+=$'\n'"$me --help gives examples and the exit codes."

# In a subshell: zsh ends a script when a write to a closed stderr fails, and we still have to turn VoiceOver off.
say() (print -r -- "$1" >&2)

fail() {
  say "$1"
  exit 1
}

not_ready() { # this Mac or the simulator is not ready for a run
  say "$1"
  exit 2
}

# The checks that a run and doctor share. Each one leaves what is wrong in $problem.
check_udid() {
  problem="$option[--udid]${from:+, $from,} is not the UDID of a simulator. xcrun simctl list devices shows them."
  [[ $udid =~ '^[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}$' ]]
}

# Whether $1 is a version (27.2, 27.10, 28.0) of $oldest or later, compared part by part as numbers.
recent() {
  local -a match mbegin mend have=(${(s:.:)1}) need=(${(s:.:)oldest})
  local i
  [[ $1 =~ '^[0-9]+(\.[0-9]+)*$' ]] || return 1
  for i in {1..$#need}; do
    ((${have[i]:-0} == need[i])) || return $((${have[i]:-0} < need[i]))
  done
}

check_xcode() {
  local -a lines
  found=$(xcodebuild -version 2>&1)
  lines=(${(M)${(f)found}:#Xcode *}) # a warning can come first
  xcode=${lines[1]#Xcode }
  problem="The runner needs Xcode $oldest or later. xcodebuild -version says: $found"
  recent $xcode
}

check_simulator() {
  found=$(xcrun simctl getenv "$udid" SIMULATOR_RUNTIME_VERSION 2>&1) || {
    problem="Simulator $udid is not booted or does not exist. simctl says: $found"
    return 1
  }
  found=${found##*$'\n'}
  problem="The runner needs a simulator with iOS $oldest or later. $udid has iOS $found."
  recent $found
}

# The booted simulators with iOS $oldest or later: their UDIDs in $booted, the same with their iOS in $named.
find_booted() {
  local line header
  booted=() named=()
  for line in "${(@f)$(xcrun simctl list devices booted 2> /dev/null)}"; do
    [[ $line == '-- '* ]] && header=${${line#-- iOS }% --}
    recent $header && [[ $line =~ '\(([0-9A-F-]{36})\) \(Booted\)' ]] && booted+=($match[1]) named+=("$match[1] (iOS $header)")
  done
}

# The apps in front, in $front. iOS gives them a priority of 47, and the apps behind 4 or 31. Services such as
# WidgetRenderer can have 47 too, but simctl does not list those as apps.
find_front() {
  local pid state label id
  local -a apps=(${(f)"$(xcrun simctl listapps "$udid" 2> /dev/null | plutil -convert json -o - - 2> /dev/null | jq -r 'keys[]' 2> /dev/null)"})
  front=()
  xcrun simctl spawn "$udid" launchctl list 2> /dev/null | while read -r pid state label; do
    [[ $pid == <-> && $label == UIKitApplication:* ]] || continue
    id=${${label#UIKitApplication:}%%\[*}
    (($apps[(Ie)$id] && ${$(ps -o pri= -p $pid):-0} > 31)) && front+=($id)
  done
}

# What SpringBoard, which draws the home screen and its questions, has logged about links: the last one that was opened
# in $opened and its app in $opener, and $asks when a question "Open in …?" is up. The log is the same in every language.
# Apple does not document these messages, and they were seen on iOS 27.2 only: without one that the link was opened, no walk.
find_links() { # from when: --last boot, or --start and a time
  local line pid
  local -A up
  pid=$(xcrun simctl spawn "$udid" launchctl list 2> /dev/null | sed -n $'s/\t.*\tcom\\.apple\\.SpringBoard$//p')
  opened= opener= asks=
  for line in "${(@f)$(xcrun simctl spawn "$udid" log show "$@" --style compact --predicate 'process == "SpringBoard" AND
    (eventMessage CONTAINS "Received request to open" AND eventMessage CONTAINS "on behalf of CoreSimulatorB" OR
    eventMessage CONTAINS "alertItem: <SBUserNotificationAlert" AND eventMessage CONTAINS "source: lsd")' 2> /dev/null)}"; do
    [[ $line == *" SpringBoard[$pid:"* ]] || continue # from before the simulator was started again
    if [[ $line =~ 'Received request to open "([^"]+)"' ]]; then
      opened=$line opener=$match[1]
    elif [[ $line =~ 'Received request to activate alertItem: <SBUserNotificationAlert: (0x[0-9a-f]+)' ]]; then
      up[$match[1]]=1
    elif [[ $line =~ 'Will deactivate alertItem: <SBUserNotificationAlert: (0x[0-9a-f]+)' ]]; then
      unset "up[$match[1]]"
    fi
  done
  asks=${(k)up}
}

# Opens the link of --open, and waits until its app is in front and the screen stands still, at most $link_limit seconds.
open_link() {
  local before last= now= still shot name began=$EPOCHSECONDS started
  local question="iOS asks \"Open in …?\" on the simulator, so no walk was made. Tap Open there, which is needed once for each app, and walk again."
  # Since the boot, for a question that is up already. After 14 days that took 20 seconds, so later ones begin here.
  (zselect -t 200; kill -0 $$ 2> /dev/null && say "Reading the simulator's log for a question \"Open in …?\" that is up already. When it has not been restarted for days, that can take half a minute.") > /dev/null 9>&- &
  find_links --last boot
  kill $! 2> /dev/null
  [[ -z $asks ]] || not_ready "$question" # another link would only add a question
  before=$opened
  found=$(xcrun simctl openurl "$udid" "$option[--open]" 2>&1) || not_ready "The link was not opened. simctl says: $found"
  SECONDS=0
  while started=$SECONDS; find_links --start @$began; [[ -z $asks && ( -z $opened || $opened == $before ) ]]; do
    ((started < link_limit)) || not_ready "iOS did not open the link within $link_limit seconds, or its log did not say so, as can happen right after a start or on an iOS later than 27.2. Open the screen yourself, and walk without --open."
    sleep 0.2
  done
  [[ -z $asks ]] || not_ready "$question"
  [[ $opener == ${option[--bundle-id]:-$opener} ]] || not_ready "The link opened $opener, and not $option[--bundle-id]."
  SECONDS=0 # the app and the screen get all of their time, however long the log took
  while find_front; [[ $front != $opener ]]; do
    ((SECONDS < link_limit)) || not_ready "The link opened $opener, but that app is not in front${front:+: ${(j:, :)front}}."
    sleep 0.5
  done
  shot=$(mktemp -d) || exit 1
  for name in INT TERM HUP; do trap "rm -rf ${(q)shot}; trap - $name; kill -$name $$" $name; done # it shows the app
  still=$EPOCHREALTIME
  while ((SECONDS < link_limit)); do
    rm -f "$shot/now.png"
    xcrun simctl io "$udid" screenshot "$shot/now.png" &> /dev/null
    now=$(/sbin/md5 -q "$shot/now.png" 2> /dev/null)
    [[ -n $now && $now == $last ]] || still=$EPOCHREALTIME last=$now
    ((EPOCHREALTIME - still < 1.5)) || break
    sleep 0.2
  done
  rm -rf "$shot"
  trap - INT TERM HUP
  ((EPOCHREALTIME - still >= 1.5)) || say "The screen did not stand still within $link_limit seconds after the link. The walk starts all the same."
  find_links --start @$began
  [[ -z $asks ]] || not_ready "A question \"Open in …?\" came up over the app, so no walk was made. Answer it on the simulator, and walk again."
  [[ -n $option[--bundle-id] ]] || say "No --bundle-id: using $opener, the app that the link opened."
  option[--bundle-id]=$opener
}

lock() { print -r -- "$(getconf DARWIN_USER_CACHE_DIR)/talkover-$udid.lock"; }

# Where the runner is built. A clone builds in its own ios/build, next to its sources. An install (no .git:
# Homebrew, install.sh) may not be writable for this user, and an upgrade replaces it: it builds in the user's
# cache, one folder per install, named after the install's path. TALKOVER_BUILD_DIR, as npm's talkover sets
# it, names the folder itself.
build=$here/build
[[ -e ${here:h}/.git ]] || build=${$(getconf DARWIN_USER_CACHE_DIR)%/}/talkover/$(/sbin/md5 -q -s "$here")
[[ -z $TALKOVER_BUILD_DIR ]] || build=${TALKOVER_BUILD_DIR:a} # before the cd: relative to the folder of the caller

# In the folder of this script. Only the sources: the first build of a checkout adds folders to
# TalkOver.xcodeproj, and Xcode keeps user data there.
needs_build() {
  product=("$build"/Build/Products/*.xctestrun(N))
  [[ $#product -ne 1 || ! -e $build/.built ||
    -n $(find TalkOver.xcodeproj/{project.pbxproj,xcshareddata} TalkOverRunner -newer "$build/.built" -print) ]]
}

voiceover_on() {
  [[ $(xcrun simctl spawn "$udid" defaults read com.apple.Accessibility VoiceOverTouchEnabled 2> /dev/null) == 1 ]]
}

# Whether this Mac can run TalkOver: one JSON line per check, then an end line; in a terminal a list, for a person.
# It changes nothing and holds no lock.
doctor() {
  local -a failed booted named
  local -aU runtimes # a Mac can have two runtimes of the same iOS version
  local checks=0 name line verdict
  json() { # a JSON string
    local text=${1//\\/\\\\}
    text=${text//\"/\\\"}
    text=${text//$'\n'/\\n}
    text=${text//$'\t'/\\t}
    print -rn -- "\"${text//[[:cntrl:]]/}\""
  }
  report() { # the name of the check, its exit status, what it found when it passed, when it failed, and the fix
    local ok=true detail=$3 fix=
    ((checks += 1))
    if (($2)); then
      ok=false detail=$4 fix=",\"fix\":$(json "$5")" failed+=($1)
      say "$1: $4"$'\n'"  $5"
    fi
    if [[ -t 1 ]]; then # what failed is on stderr already
      [[ $ok == false ]] || print -r -- "ok  $1: $detail"
      return
    fi
    print -r -- "{\"type\":\"check\",\"schemaVersion\":1,\"name\":\"$1\",\"ok\":$ok,\"detail\":$(json "$detail")$fix}"
  }

  found=$(sw_vers -productVersion 2> /dev/null)
  report macos $? "macOS $found" "This is not macOS." "TalkOver runs only on a Mac: Xcode and the iOS Simulator need macOS."
  for name in /bin/zsh jq lockf /usr/bin/perl; do
    found=$(whence -p $name)
    report ${name:t} $? "$found" "${name:t} is not there." \
      "run.sh needs ${name:t}, which comes with macOS (jq since macOS 15). Put it back, or on PATH."
  done
  check_xcode
  report xcode $? "Xcode $xcode" "$problem" \
    "Install Xcode $oldest or later and select it: sudo xcode-select --switch <your Xcode>.app. $why"
  for line in "${(@f)$(xcrun simctl list runtimes 2>&1)}"; do
    [[ $line =~ '^iOS ([0-9.]+) ' ]] && recent $match[1] && runtimes+=($match[1])
  done
  (($#runtimes))
  report runtime $? "Installed: iOS ${(j:, iOS :)runtimes}." "No simulator runtime with iOS $oldest or later is installed." \
    "Install one in Xcode, under Settings, Components, or with xcodebuild -downloadPlatform iOS. $why"

  if [[ -n $option[--udid] ]]; then
    check_udid && check_simulator
    report simulator $? "$udid is booted, with iOS $found." "$problem" \
      "Boot a simulator with iOS $oldest or later (xcrun simctl boot <udid>) and give its UDID. xcrun simctl list devices shows them. $why"
    (($failed[(Ie)simulator])) && udid=
  else
    find_booted
    udid=${booted[1]}
    (($#booted == 1)) || udid=
    found="Booted with iOS $oldest or later: ${(j:, :)named}."
    (($#booted > 1)) && found+=" Give --udid to check the lock and VoiceOver of one of them."
    (($#booted))
    report simulator $? "$found" "No simulator with iOS $oldest or later is booted." \
      "Boot an iPhone simulator with iOS $oldest or later: xcrun simctl boot <udid>. xcrun simctl list devices shows them. $why"
  fi
  if [[ -n $udid ]]; then
    line=$(lock)
    [[ ! -e $line ]] || lockf -s -k -n -t 0 "$line" true
    report lock $? "Free." "Taken: a run is up on $udid, or is still turning VoiceOver off." \
      "Wait until that run ends. If none is up, lsof $line shows what holds the lock."
    found="Off."
    voiceover_on && found="On: a run is up, or one ended without turning it off. A walk and an audit turn it off first."
    report voiceover 0 "$found"
  fi

  cd "$here" || exit 1
  found="Built in $build, and newer than its sources."
  needs_build && found="Not built for these sources: the next run builds it in $build first, which takes 5 to 10 seconds."
  report runner 0 "$found"
  found=$(osascript -e 'output muted of (get volume settings)' 2> /dev/null)
  case $found in
    true) found="Muted. A walk still gives all of its text; only you do not hear VoiceOver." ;;
    false) found="Not muted: VoiceOver speaks out loud on this Mac during a walk." ;;
    *) found="Unknown: osascript cannot read the volume settings, for instance without a sound output." ;;
  esac
  report sound 0 "$found"

  line= verdict=true
  (($#failed)) && verdict=false
  for name in $failed; do line+="${line:+,}\"$name\""; done
  [[ -t 1 ]] || print -r -- "{\"type\":\"end\",\"schemaVersion\":1,\"ok\":$verdict,\"checks\":$checks,\"failed\":[$line]}"
  (($#failed)) && not_ready "$#failed of $checks checks failed: ${(j:, :)failed}. Each has a fix above."
  say "All $checks checks passed."
  exit 0
}

command=$1
case $command in
  walk)
    method=testWalk
    allowed=(--udid --bundle-id --open --max-repeats --max-silent --max-moves --max-steps --pause --pictures --text --out)
    required=()
    stopping="Turning VoiceOver off can take up to 20 seconds."
    ;;
  audit)
    method=testAudit
    allowed=(--udid --bundle-id --kinds --out)
    required=()
    stopping="The audit ends when the kind that is running is done."
    ;;
  tree)
    method=testTree
    allowed=(--udid --bundle-id --out)
    required=()
    stopping="The tree dump ends when its snapshot is done."
    ;;
  turn)
    method=testTurn
    allowed=(--udid --orientation)
    required=(--orientation)
    stopping="The turn ends in a moment."
    ;;
  doctor)
    allowed=(--udid)
    required=()
    ;;
  help | --help | -h)
    print -r -- "$help"
    exit 0
    ;;
  --version)
    sed -n 's/.*static let version = "\(.*\)"/\1/p' "$here/TalkOverRunner/Run.swift"
    exit 0
    ;;
  *) fail "$usage" ;;
esac
shift
typeset -A option=(--max-repeats 2 --max-silent 3 --max-moves 200 --pause 0 --kinds ${(j:,:)kinds} --pictures '')
given=()
while (($#)); do
  [[ $1 != (--help|-h) ]] || { print -r -- "$help"; exit 0; }
  (($allowed[(Ie)$1])) || fail "Unknown option: $1"$'\n'"$usage"
  [[ $1 != --text ]] || { given+=($1); shift; continue; }
  [[ -n $2 && $2 != --* ]] || fail "$1 needs a value."
  option[$1]=$2 given+=($1)
  shift 2
done
for name in $required; do
  [[ -n $option[$name] ]] || fail "$usage"
done
[[ -z $option[--orientation] || $option[--orientation] == (portrait|landscape) ]] ||
  fail "--orientation has to be portrait or landscape, not $option[--orientation]."
(($given[(Ie)--max-steps] && $given[(Ie)--max-moves])) && fail "Give --max-steps or --max-moves, not both: they are the same."
for name in --max-repeats --max-silent --max-moves ${given[(r)--max-steps]}; do
  [[ $option[$name] =~ '^[1-9][0-9]{0,8}$' ]] || fail "$name has to be a whole number from 1, not $option[$name]."
done
option[--max-moves]=${option[--max-steps]:-$option[--max-moves]}
[[ $option[--pause] =~ '^([0-9](\.[0-9]+)?|10(\.0+)?)$' ]] ||
  fail "--pause has to be a number of seconds from 0 to 10, not $option[--pause]."$'\n'"$usage"
typeset -U asked=("${(@s:,:)option[--kinds]}") # quotes and @ keep an empty name, so that it is refused
for name in "$asked[@]"; do
  (($kinds[(Ie)$name])) || fail "Unknown kind: \"$name\""$'\n'"$usage"
done
from= # where the device came from, when not from --udid
[[ -n $option[--udid] || -z $TALKOVER_UDID ]] || option[--udid]=$TALKOVER_UDID from="from TALKOVER_UDID"
udid=${(U)option[--udid]}
[[ -z $from ]] || say "No --udid: using $option[--udid], $from."
[[ $command == doctor ]] && doctor
if [[ -z $udid ]]; then
  find_booted
  (($#booted)) || not_ready "No simulator with iOS $oldest or later is booted. Boot one (xcrun simctl boot <udid>), or give --udid."
  (($#booted == 1)) || not_ready "Give --udid: $#booted simulators with iOS $oldest or later are booted: ${(j:, :)named}."
  udid=$booted[1]
  say "No --udid: using $named[1], the one booted simulator with iOS $oldest or later."
fi
check_udid || fail "$problem"
pictures=${option[--pictures]:+${option[--pictures]:a}} # before the cd: relative to the folder of the caller
out=${option[--out]:+${option[--out]:a}}

# One run per simulator, also from another checkout. xcodebuild inherits descriptor 9, so the lock holds
# until this script and xcodebuild are both gone, also after a kill -9 of this script. Before the checks,
# which take a second: a caller that turns the simulator back waits for this lock, so it must come first.
exec 9> "$(lock)" || exit 1
# Up to 5 seconds: another tool may hold the lock for a moment.
lockf -s -t 5 9 || fail "A run is already up on this simulator, or is still turning VoiceOver off."

cd "$here" || exit 1

check_xcode || not_ready "$problem"$'\n'"$why"
check_simulator || not_ready "$problem"$'\n'"$why"
[[ -z $option[--open] ]] || open_link
if (($allowed[(Ie)--bundle-id])) && [[ -z $option[--bundle-id] ]]; then
  for try in {1..10}; do # after a switch, the app behind keeps its priority for up to 3 seconds
    find_front
    (($#front > 1)) || break
    sleep 0.5
  done
  (($#front)) || not_ready "No app is in front on the simulator. Open your app on the right screen, or give --bundle-id."
  (($#front == 1)) || not_ready "Give --bundle-id: $#front apps are in front: ${(j:, :)front}."
  option[--bundle-id]=$front[1]
  say "No --bundle-id: using $front[1], the app in front."
fi

[[ -z $pictures ]] || mkdir -p -- "$pictures" || fail "The folder for the pictures cannot be made: $pictures"
text_too=$given[(Ie)--text]
[[ -z $out ]] || if ((text_too)); then sysopen -w -o creat,trunc,cloexec -u 4 "$out"; else exec 1> "$out"; fi || fail "The file for the lines cannot be made: $out"

run=$(mktemp -d) || exit 1
log=$run/xcodebuild.log
[[ -t 2 ]] || say "Output of xcodebuild: $log" # programs read this line at every run

mkdir -p "$build" || fail "The folder for the build cannot be made: $build"
exec 8> "$build/.lock" || exit 1
lockf -s 8
if needs_build; then
  [[ ! -t 2 ]] || say "Output of xcodebuild: $log"
  say "Building the runner first, in $build."
  rm -f "$build/.built" $product
  : > "$build/.started" # becomes the stamp: an edit during the build has to count as newer
  # xcodebuild gets no locks: a build can leave services behind that would hold them. The subshell keeps
  # the lock for the build until xcodebuild is done, also when this script is killed.
  if ! (
    xcodebuild build-for-testing -project TalkOver.xcodeproj -scheme TalkOverRunner \
      -destination 'generic/platform=iOS Simulator' -derivedDataPath "$build" < /dev/null >> "$log" 2>&1 8>&-
    exit $?
  ) 9>&-; then
    fail "The build failed. The whole output is in $log"$'\n'"$(grep 'error:' "$log")"
  fi
  mv "$build/.started" "$build/.built"
fi
cp -cR "$build/Build/Products" "$run/" # a copy, because another run may build again during this run
exec 8>&-
product=("$run"/Products/*.xctestrun(N))

# Starts one test method. xcodebuild gets a session of its own and is not our child: a caller may kill
# our process group or all our descendants, and killing xcodebuild leaves VoiceOver on.
start() {
  pid=$(
    TEST_RUNNER_TALKOVER_OUTPUT=$run/out.jsonl \
    TEST_RUNNER_TALKOVER_STOP=$run/stop \
    TEST_RUNNER_TALKOVER_PID=$$ \
    TEST_RUNNER_TALKOVER_XCODE=$xcode \
    TEST_RUNNER_TALKOVER_BUNDLE_ID=$option[--bundle-id] \
    TEST_RUNNER_TALKOVER_MAX_REPEATS=$option[--max-repeats] \
    TEST_RUNNER_TALKOVER_MAX_SILENT=$option[--max-silent] \
    TEST_RUNNER_TALKOVER_MAX_MOVES=$option[--max-moves] \
    TEST_RUNNER_TALKOVER_PAUSE=$option[--pause] \
    TEST_RUNNER_TALKOVER_PICTURES=$pictures \
    TEST_RUNNER_TALKOVER_ORIENTATION=$option[--orientation] \
    TEST_RUNNER_TALKOVER_KINDS=${(j:,:)asked} \
      /usr/bin/perl -MPOSIX=setsid -e 'setsid; exec @ARGV or die' \
      xcodebuild test-without-building -xctestrun "$product" -destination "platform=iOS Simulator,id=$udid" \
      "-only-testing:TalkOverRunner/VoiceOverTests/$1" -parallel-testing-enabled NO \
      -collect-test-diagnostics never -resultBundlePath "$run/$1.xcresult" \
      < /dev/null >> "$log" 2>&1 &
    print $!
  )
}

stop() {
  [[ -e $run/stop ]] && return
  : > "$run/stop"
  SECONDS=0
  say "Stopping. $stopping"
}

# Prints what the runner wrote since the last time: to a terminal, and with --text, only the words of a walk, for a person.
[[ $command == walk && -t 1 ]]
for_person=$((! $? || text_too))
copy() {
  local result=0 chunk words
  while ((result == 0)); do
    if ((for_person)); then
      sysread -i 3 chunk
      result=$? text+=$chunk
      ((! text_too)) || [[ -z $out || -z $chunk ]] || syswrite -o 4 -- "$chunk" || result=3
    else
      sysread -i 3 -o 1
      result=$?
    fi
  done
  if [[ $text == *$'\n'* ]]; then
    # A stay line counts when its words are new, so the line before comes along. The words come from the app: no
    # control character of them may reach the terminal.
    words=$(print -r -- "$last${text%$'\n'*}" | jq -rs --argjson from $(($#last > 0)) --arg limits "$limits" '
      def hex: [recurse(if . > 15 then . / 16 | floor else empty end) % 16 | "0123456789ABCDEF"[.:. + 1]] | reverse | add;
      # A character of an icon font shows as nothing or as an empty box.
      def clean: gsub("(?<icon>\\p{Co})"; "(icon U+\(.icon | explode[0] | hex))") | gsub("[[:cntrl:]\u2028\u2029]"; " ");
      . as $all | range($from; length) as $i | $all[$i]
      | ((.utterance // "(no speech)" | clean) + if .possiblyTruncated then " (may be cut off)" else "" end
        + if .repeat then " (the same again: maybe the same element)" else "" end) as $said
      | if .type == "step" then "\(.index). \($said)"
        elif .type == "stay" and .utterance != null and .utterance != $all[$i - 1].utterance then "   In the same place: \($said)"
        elif .type == "end" and .reason != "error" then
          "The walk ended: " + {
            stayed: "VoiceOver did not move on, so it is at the last element or got stuck before it",
            repeat: "the same words came again and again, and the screen did not show whether VoiceOver moved",
            silent: "VoiceOver said nothing, several times in a row",
            limit: "it made all the moves it was allowed"
          }[.reason] + " (\(.reason))." + if .reason == "limit" then " The screen may go on."
          else "\nOn a screen that scrolls, a walk can end before the last element. That is a known limit: \($limits)" end
          + if .notReached then .notReached as {$before, $after} | ($before + $after) as $missed
              | "\nThe tree of the app has elements that VoiceOver was not on: " + ([
                  if $before != [] then "\($before | length) above the first stop" else empty end,
                  if $after != [] then "\($after | length) below the last stop" else empty end
                ] | join(" and "))
                + " (" + ($missed[:3] | map("\"\(.label | clean)\"") | join(", "))
                + if ($missed | length) > 3 then ", and more" else "" end + ")."
            else "" end
        else empty end') || stop
    [[ -z $words ]] || print -r -- "$words" 2> /dev/null || stop
    last=${${text%$'\n'*}##*$'\n'}$'\n'
    text=${text##*$'\n'}
  fi
  ((result == 3)) && stop # nobody reads our stdout any more
}

: > "$run/out.jsonl"
exec 3< "$run/out.jsonl"
trap stop INT TERM HUP
start $method
while kill -0 $pid 2> /dev/null; do
  copy
  [[ $sysparams[ppid] == $PPID ]] || stop # our caller is gone; PPID keeps its first value
  [[ -e $run/stop ]] && ((SECONDS > 60)) && kill -9 $pid # it hangs; testTurnOff has to do it
  sleep 0.1
done
copy
trap '' INT TERM HUP # a signal would break off the commands that check that VoiceOver is off

code=0
if voiceover_on; then
  say "The runner left VoiceOver on. Turning it off."
  start testTurnOff
  SECONDS=0
  while kill -0 $pid 2> /dev/null; do
    ((SECONDS > 60)) && kill -9 $pid
    sleep 0.1
  done
  if voiceover_on; then
    say "VoiceOver is still on in simulator $udid. The log may say why: $log"
    code=1
  fi
fi

end=$(tail -n 1 "$run/out.jsonl" | jq -c 'select(.type == "end")' 2> /dev/null)
if [[ -z $end ]]; then
  say "The runner ended early, without an end line. The log may say why: $log"
  code=1
elif [[ $(jq -r .reason <<< "$end") == error ]]; then
  say "The $command ended with an error: $(jq -r .message <<< "$end")"
  [[ ! -t 2 ]] || say "Output of xcodebuild: $log"
  code=1
elif [[ $(jq -r .reason <<< "$end") == incomplete ]]; then
  say "The $command is incomplete. Each error line names a kind that failed and says why."
fi
# Who reads only the list has no other sign of it. In a subshell, as in say.
if ((text_too)) && [[ $(jq -r .reason <<< "${end:-null}") == (null|error) ]]; then
  (print -r -- "The walk broke off, so this list is not whole: $(jq -r '.message // "the runner ended early" | gsub("[[:cntrl:]]"; " ")' <<< "${end:-null}")") 2> /dev/null
fi
[[ -e $run/stop ]] && code=1 # also when the runner was done before it saw the stop, or a line was not written
rm -rf "$run/out.jsonl" "$run/stop" "$run/Products" "$run/$method.xcresult" "$run/testTurnOff.xcresult"
exit $code
