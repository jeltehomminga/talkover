#!/bin/zsh -f
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Walks the screen that is showing on an Android emulator or phone with TalkBack, and prints the JSON lines of
# ios/run.sh. The site describes them (docs/src/content/docs/json-output.md) and what is different on Android
# (android.md). device.sh is the part that runs on the device, and helper/ the app that takes TalkBack's words and
# places; it is built first when its source has changed. zsh for the reason that ios/run.sh gives.
zmodload zsh/system zsh/datetime
trap - INT TERM HUP # during the checks and the build a signal simply ends this script
trap '' PIPE        # a write to a stdout that is closed fails, and TalkBack still has to go off
setopt no_bg_nice

here=${0:A:h}
source "$here/adb.zsh"
oldest=12 # of Android: the first with the shell tool uinput
tried=17
talkback=com.google.android.marvin.talkback
helper_limit=60   # seconds for the helper to answer after it was turned on: on a new, very busy emulator it took 17
talkback_limit=90 # seconds for TalkBack to come on after that: there it took 48
way_limit=20      # seconds without a stop, after which a walk says that TalkBack has not come to the first one yet
link_limit=10    # seconds for the app of a link to come to the front and for the screen to stand still
page_limit=30     # seconds for a web page to load
chrome=com.android.chrome
page=https://jeltehomminga.github.io/talkover/android/
me=${TALKOVER_COMMAND:-$0} # what the usage and the help call this command: bin/talkover hands over its own name
usage="Usage: $me walk [<address>] [--udid <serial>] [--bundle-id <package>] [--open <link>] [--max-steps n] [--pause seconds] [--pictures folder] [--captions] [--silent] [--text] [--out file]
       $me doctor [--udid <serial>]
Without --udid, a command uses the device in TALKOVER_UDID, or else the one Android device that adb shows; without
--bundle-id, the app in front.
Through ${TALKOVER_COMMAND:-bin/talkover}, without --udid, TALKOVER_UDID or --android: a booted iOS simulator goes first, then the one
emulator that adb shows. A phone is used only with one of the three.
<address> is a web page, such as https://example.com or localhost:3000: it opens in Chrome, and the walk goes from the
first to the last element of the page, at most 500 steps without --max-steps. Put quotes around an address with ? or &.
--open opens a link first, such as basket://orders, and walks when its app is in front and the screen stands still,
or after about $link_limit seconds all the same; for a web page, it waits at most $page_limit seconds for the page.
--max-moves is another name for --max-steps: the walk stops after that many moves, 200 by default, and 500 on a
web page.
TalkBack is heard; --silent leaves the voice out. The walk does not wait for the voice: --pause gives it time.
--captions shows in a bar on the screen what TalkBack says, also in the pictures.
--out writes the JSON lines into that file, made or overwritten, instead of stdout.
--text prints the list that a terminal gets, also into a pipe or a file; with --out the JSON lines go into the file and the list to stdout."
help="$usage

Examples, with your app open on a device that adb devices shows:
  $me doctor
  $me walk https://example.com
  $me walk --max-steps 12 --pictures \"\$TMPDIR/walk\"

During a walk TalkBack is on and the TalkOver helper is the device's speech engine. Both go back as they were at the end.
Exit codes, as on iOS: 0 the command ran to its end, 1 it could not run, ended with an error or was stopped, or a
web page was not walked to its end (stayed), 2 this
Mac or the device is not ready, a link did not open, a web page did not load or Chrome shows none, or a check of doctor failed, 128+n signal n came before the walk started. $page"

# Without control characters: a part of the text can come from a device.
clean() { print -rl -- "${(@)${(@f)1}//[[:cntrl:]]/}"; }
say() (clean "$1" >&2) # a subshell: zsh ends a script when a write to a closed stderr fails
fail() {
  say "$1"
  exit 1
}
not_ready() {
  say "$1"
  exit 2
}

# adb without our descriptors: 7 is the input of device.sh, which has to end with this script, and 9 the lock.
on_device() { "$adb" -s "$udid" "$@" < /dev/null 7>&- 9>&-; }
of_device() { on_device shell "$@" 2> /dev/null; }

find_devices() { devices=(${(f)"$("$adb" devices 2> /dev/null | sed -n $'s/\tdevice$//p')"}); }

# The checks that a walk and doctor share. Each one leaves what it found in $found and what is wrong in $problem.
check_device() {
  found=$("$adb" -s "$udid" get-state 2>&1)
  problem="adb cannot use the device $udid: $found"
  [[ $found == device ]] || return 1
  found="Android $(of_device getprop ro.build.version.release)"
  problem="TalkOver needs Android $oldest or later. $udid has $found."
  # zsh runs code that is hidden in a number, so what a device sends has to be one before any arithmetic.
  local api=$(of_device getprop ro.build.version.sdk)
  [[ $api == <31-> ]] || return 1
  [[ $api == <37-> ]] || say "TalkOver was tried on Android $tried only. $udid has $found."
  return 0
}

check_talkback() {
  found=$(of_device dumpsys package $talkback | sed -n 's/^ *versionName=//p' | head -n 1)
  problem="Google's TalkBack ($talkback) is not on $udid."
  [[ -n $found ]]
}

check_screen() {
  found="On and unlocked."
  problem="The screen of $udid is off or locked."
  [[ $(of_device dumpsys power) == *mWakefulness=Awake* && $(of_device dumpsys window) != *(isKeyguardShowing=true|mShowingLockscreen=true|KeyguardShowing=true)* ]]
}

find_front() {
  screen=${$(of_device dumpsys activity activities | grep -m 1 topResumedActivity=)[(r)*/*]}
  front=${screen%%/*}
}

not_first_screen() { # the activity that is in front
  [[ $1 != $chrome/*FirstRunActivity* ]] || not_ready "Chrome shows its first screen on $udid, and its buttons accept Chrome's terms, so TalkOver does not press them. Tap \"Stay signed out\" there, once, and walk again."
}

# An address on this Mac: the device gets there through adb, by the same port, for as long as the walk runs.
reach_mac() {
  local port there LC_ALL=C # so that bytes that are no UTF-8 do not stop the match
  local -a listed
  [[ ${(L)option[--open]} =~ '^(https?)://([^/?#]*@)?(localhost|127\.0\.0\.1)(:([0-9]*))?([/?#\]|$)' ]] || return 0
  port=${match[5]:-${${match[1]/#%https/443}/#%http/80}}
  there="$match[1]://$match[3]${match[5]:+:$port}"
  # Only the connection: to ask for the page could use up an address that works once.
  /usr/bin/nc -z -G 5 "$match[3]" "$port" > /dev/null 2>&1 < /dev/null || not_ready "Nothing answers at $there on this Mac."
  listed=$(on_device reverse --list 2>&1) || not_ready "adb cannot bring $udid to $there on this Mac: $listed"
  listed=(${(M)${(f)listed}:#* tcp:$port *})
  listed=${listed[1]##* }
  [[ $listed != tcp:$port ]] || return 0 # somebody else's, so it stays
  [[ -z $listed ]] || not_ready "On $udid port $port goes to $listed on this Mac, by an adb reverse of somebody else, and not to $there. Take it away and walk again: adb -s $udid reverse --remove tcp:$port"
  # No signal in between: whether this port is ours is known only when adb has answered. zsh forgets it in a subshell.
  trap '' INT TERM HUP
  found=$(trap '' INT TERM HUP; on_device reverse --no-rebind tcp:$port tcp:$port 2>&1) || not_ready "adb cannot bring $udid to $there on this Mac: $found"
  reversed=$port
  trap 'exit 129' HUP # a signal alone would end this script without what stands at EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
}
reversed=
# A second Ctrl-C would end the adb that takes it away.
trap 'trap "" INT TERM HUP; [[ -z $reversed ]] || on_device reverse --remove tcp:$reversed > /dev/null 2>&1' EXIT

# Takes what is not shown of the link out of the words of Android, which can have a spelling of its own for it.
no_secrets() {
  setopt local_options extended_glob
  [[ $shown == $option[--open] ]] || found=${${found//"$option[--open]"/$shown}//dat=[^$'\n']#/dat=$shown}
}

# Opens the link of --open, and waits until its app is in front and the screen stands still, at most $link_limit seconds.
open_link() {
  local last= now= still opener code tab=
  # Browser.EXTRA_APPLICATION_ID of Android: Chrome opens all pages with the same one in one tab, and not each in a new one.
  [[ ${(L)option[--open]} != http(s|)://* ]] || tab="--es com.android.browser.application_id dev.talkover "
  # The device's shell reads the words too, so each one gets quotes of its own.
  found=$(on_device shell "timeout 20 am start -W -a android.intent.action.VIEW -d ${(qq)option[--open]} $tab${option[--bundle-id]:+${(qq)option[--bundle-id]}}" 2>&1)
  code=$?
  if [[ $found != *'Status: ok'* ]]; then
    ((code != 124)) || found="nothing, within 20 seconds. $found"
    no_secrets
    not_ready "The link was not opened. Android says: $found"
  fi
  not_first_screen "${found##*Activity: }"
  [[ $found =~ $'(^|\n)Activity: ([A-Za-z0-9_.]+)/' ]] && opener=$match[2]
  [[ -n $opener ]] || no_secrets
  [[ -n $opener ]] || not_ready "Android did not say which app opened the link, so no walk was made. It says: $found"
  [[ $opener != (android|*intentresolver) ]] || not_ready "Several apps can open the link, and Android asks which one, so no walk was made. Give --bundle-id with the package of yours."
  # Such an app gets no link that has opened it before, whatever Android says here. One with singleTask, as React
  # Native's, does get it, with the same warning.
  [[ $found != *'Activity not started'* || $(of_device "cmd package resolve-activity -a android.intent.action.VIEW -d ${(qq)option[--open]} $opener") == *launchMode=(LAUNCH_SINGLE|[1-4])* ]] || not_ready "Android brought $opener back as it was, and did not give it the link, because this link opened it before. Stop the app and walk again: adb -s $udid shell am force-stop $opener"
  SECONDS=0
  while find_front; [[ $front != $opener ]]; do
    ((SECONDS < link_limit)) || not_ready "The link opened $opener, but ${front:-no app} is in front on $udid."
    sleep 0.5
  done
  [[ $front != $chrome ]] || return 0 # the helper sees when a page is there, and better than a picture can
  still=$EPOCHREALTIME
  while ((SECONDS < link_limit)); do
    now=$(of_device 'screencap | md5sum')
    [[ -n $now && $now != d41d8cd98f* && $now == $last ]] || # that one is the sum of nothing
      still=$EPOCHREALTIME last=$now
    ((EPOCHREALTIME - still < 1.5)) || break
    sleep 0.2
  done
  ((EPOCHREALTIME - still >= 1.5)) || say "The screen did not stand still within $link_limit seconds after the link. The walk starts all the same."
  find_front
  [[ $front == $opener ]] || not_ready "The link opened $opener, but ${front:-no app} is in front on $udid now."
}

check_sdk() {
  tools=("$sdk"/build-tools/*(N/nOn)) platforms=("$sdk"/platforms/android-*/android.jar(Nn[-1]))
  java_home=${JAVA_HOME:-$(/usr/libexec/java_home 2> /dev/null)}
  found="$tools[1], $platforms[1], $java_home"
  problem="The build tools or a platform of the Android SDK are not in $sdk, or there is no JDK 17 or later."
  [[ -n $tools && -n $platforms && $("$java_home/bin/javac" -version 2> /dev/null) == javac\ <17->* ]]
}

# As in ios/run.sh: a clone builds next to its sources, an install in the user's cache.
build=$here/build
[[ -e ${here:h}/.git ]] || build=${$(getconf DARWIN_USER_CACHE_DIR)%/}/talkover/$(/sbin/md5 -q -s "$here")
[[ -z $TALKOVER_BUILD_DIR ]] || build=${TALKOVER_BUILD_DIR:a}/android

needs_build() { [[ ! -e $build/helper.apk || -n $(find "$here/helper" -newer "$build/helper.apk" -print) ]]; }

build_helper() {
  local work=$run/helper keys=$build/keys
  mkdir -p "$work/classes" || return 1
  { # joined with &&, because zsh leaves out `set -e` in a function that is called before ||
    local -x JAVA_HOME=$java_home
    "$tools[1]/aapt2" compile --dir "$here/helper/res" -o "$work/res.zip" &&
      "$tools[1]/aapt2" link -I "$platforms[1]" --manifest "$here/helper/AndroidManifest.xml" -o "$work/helper.apk" \
        "$work/res.zip" &&
      "$java_home/bin/javac" --release 17 -classpath "$platforms[1]" -d "$work/classes" \
        "$here"/helper/src/dev/talkover/helper/*.java &&
      "$tools[1]/d8" --lib "$platforms[1]" --min-api 31 --output "$work" "$work"/classes/dev/talkover/helper/*.class &&
      /usr/bin/zip -q -j "$work/helper.apk" "$work/classes.dex" &&
      "$tools[1]/zipalign" -f 4 "$work/helper.apk" "$work/aligned.apk" &&
      # A key of this Mac's own: it only has to be the same at the next build.
      { [[ -e $keys ]] || "$java_home/bin/keytool" -genkeypair -keystore "$keys" -storepass talkover -alias talkover \
        -keyalg EC -validity 10000 -dname CN=TalkOver; } &&
      "$tools[1]/apksigner" sign --ks "$keys" --ks-pass pass:talkover --out "$work/signed.apk" "$work/aligned.apk" &&
      mv "$work/signed.apk" "$build/helper.apk"
  } >> "$log" 2>&1
}

lock() { print -r -- "$(getconf DARWIN_USER_CACHE_DIR)/talkover-android-${udid//[^A-Za-z0-9.-]/_}.lock"; }

# Whether an earlier run was killed, and the device went down before device.sh could put everything back.
left_behind() {
  [[ $(of_device "ls /data/local/tmp/talkover-before; settings get secure tts_default_synth
    settings get secure enabled_accessibility_services") == *talkover* ]]
}
put_back() {
  went=$(on_device shell "command=back"$'\n'"$(< "$here/device.sh")" 2>> "${log:-/dev/null}")
  [[ $went == back ]]
}
elsewhere="A run from another Mac or another user is up on this device."
automation="A program that reads the screen through UiAutomation can be the cause, such as uiautomator, Appium or Maestro."

doctor() {
  local -a failed devices
  local checks=0 name line verdict went=
  json() {
    local text=${${1//\\/\\\\}//\"/\\\"}
    text=${${text//$'\n'/\\n}//$'\t'/\\t}
    print -rn -- "\"${text//[[:cntrl:]]/}\""
  }
  report() { # the name of the check, its exit status, what it found when it passed, when it failed, and the fix
    local ok=true detail=$3 fix=
    ((checks += 1))
    if (($2)); then
      ok=false detail=$4 fix=",\"fix\":$(json "$5")" failed+=($1)
      say "$1: $4"$'\n'"  $5"
    fi
    if [[ -t 1 ]]; then
      [[ $ok == false ]] || clean "ok  $1: $detail"
      return
    fi
    print -r -- "{\"type\":\"check\",\"schemaVersion\":1,\"name\":\"$1\",\"ok\":$ok,\"detail\":$(json "$detail")$fix}"
  }

  for name in jq lockf perl; do
    found=$(whence -p $name)
    report $name $? "$found" "$name is not there." "run.sh needs $name, which comes with macOS (jq since macOS 15). Put it back, or on PATH."
  done
  check_sdk
  report sdk $? "$found" "$problem" "Install the build tools and a platform with the SDK Manager of Android, and a JDK 17 or later. Set ANDROID_HOME or JAVA_HOME when they are somewhere else."
  if [[ -z $udid ]]; then
    find_devices
    (($#devices == 1)) && udid=$devices[1]
    [[ -n $udid ]]
    report device $? "$udid is the one device that adb shows." "adb shows $#devices devices${devices:+: ${(j:, :)devices}}." \
      "Start one emulator or connect one phone, or give --udid. adb devices shows the serials."
  fi
  if [[ -n $udid ]]; then
    check_device
    report android $? "$udid has $found." "$problem" "Start an emulator, or connect a phone with USB debugging, with Android $oldest or later."
  fi
  if [[ -n $udid ]] && ((! $failed[(Ie)android])); then
    check_talkback
    report talkback $? "TalkBack $found." "$problem" "Use an emulator image with Google Play, or install Android Accessibility Suite from the Play Store."
    check_screen
    report screen $? "$found" "$problem" "Turn the screen on and unlock it."
    line=$(lock)
    if [[ ! -e $line ]] || lockf -s -k -n -t 0 "$line" true; then
      report lock 0 "Free."
      found="Nothing of an earlier run is left on the device."
      if left_behind; then
        found="An earlier run was broken off. Its settings are put back now. If TalkBack is still on and you do not want that, turn it off on the device."
        put_back
      fi
      line=$?
      if [[ $went == busy ]]; then
        report settings 1 "" "$elsewhere" "Wait until that run ends. It puts everything back."
      else
        report settings $line "$found" "An earlier run was broken off, and its settings do not go back." \
          "Run doctor again. Or set the speech engine and TalkBack by hand in the settings of the device, and then forget the old ones: adb -s $udid shell rm /data/local/tmp/talkover-before"
      fi
    else
      report lock 1 "" "Taken: a run is up on $udid, or is still putting its settings back." "Wait until that run ends. If none is up, lsof $line shows what holds the lock."
    fi
  fi
  found="Built in $build, and newer than its sources."
  needs_build && found="Not built for these sources: the next walk builds it in $build first, which takes a few seconds."
  report helper 0 "$found"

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
  walk) allowed=(--udid --bundle-id --open --max-moves --max-steps --pause --pictures --out) ;;
  doctor) allowed=(--udid) ;;
  help | --help | -h)
    print -r -- "$help"
    exit 0
    ;;
  audit | tree | turn) fail "$command works on iOS only."$'\n'"$usage" ;;
  *) fail "$usage" ;;
esac
shift
typeset -A option=(--max-moves 200 --pause 0)
given=() address=

# An address for a message, as stderr is kept in CI: without a name and a password, and without what comes after ? or #.
# $2 in its place when it can have one of them anywhere else, as in https://me:pass/word@example.com. ios/run.sh and
# android/run.sh have the same lines.
public() {
  setopt local_options extended_glob
  local LC_ALL=C # so that bytes that are no UTF-8 do not stop the match
  local scheme=${(M)1#[A-Za-z][A-Za-z0-9+.-]#://}
  local rest=${1#"$scheme"}
  local host=${rest%%[/?\#]*}
  local after=${${rest#"$host"}%%[?\#]*}
  host=${host##*@}
  local shown=$scheme$host$after
  # A late @ is fine in https://example.com/@name and https://example.com/?mail=me@example.com.
  if [[ -z $shown || $host == *:*[^0-9]* || $host == (|*:) && $after == *:* || $shown == *%3[Aa]*%40* ||
    $rest == *[/?\#]*@* && ( $rest == *:*@* || $after == *[^/]@* || $host != (*.*|localhost) ) ]]; then
    shown=$2
  fi
  print -r -- "$shown"
}
whole="Write the whole address, such as https://example.com. In a name and a password, write / as %2F, ? as %3F and # as %23."
hidden="an address that is not shown, because it can hold a password (write / in one as %2F, ? as %3F and # as %23)"

read_address() {
  setopt local_options extended_glob
  case ${(L)1} in
    http(|s)://[^/?\#[:space:]]*) address=${(L)1%%:*}:${1#*:} ;; # Android knows the scheme in small letters only
    (localhost|127.0.0.1)(|:[0-9]#)(|[/?\#]*)) address=http://$1 ;;
    *@*) [[ -n $(public "$1") ]] || fail "$whole" ;| # and on with the next ones
    http(|s):*) fail "Write the whole address, such as https://example.com." ;;
    [a-z][a-z0-9+.-]#:[^0-9]*) fail "Give a link of an app to --open: --open $(public "$1" basket://orders)" ;;
    # A number, or a port: a server nearby, which mostly has no https.
    <->.<->.<->.<->(|[:/?\#]*) | [^/?\#:]##:<->(|[/?\#]*)) fail "Write http://$(public "$1" localhost) for a web page." ;;
    ?*.?*) fail "Write https://$(public "$1" example.com) for a web page." ;; # com.example.basket looks like one too
    *) fail "Unknown option on Android: $(public "$1" "a word that is not shown here")"$'\n'"$usage" ;;
  esac
}

while (($#)); do
  [[ $1 != (--help|-h) ]] || { print -r -- "$help"; exit 0; }
  if [[ $1 == --android || $1 == --(silent|text|captions) && $command == walk ]]; then
    given+=($1)
    shift
    continue
  fi
  if [[ $command == walk && $1 != -* ]]; then
    [[ -z $address ]] || fail "Give one address, not two."
    read_address "$1"
    shift
    continue
  fi
  (($allowed[(Ie)$1])) || { [[ $1 != --* ]] || set -- "${1%%=*}"; fail "Unknown option on Android: $(public "$1" "a word that is not shown here")"$'\n'"$usage"; }
  [[ -n $2 && $2 != --* ]] || fail "$1 needs a value."
  option[$1]=$2 given+=($1)
  shift 2
done
if [[ -n $address ]]; then
  ((! $given[(Ie)--open])) || fail "Give an address or --open, not both."
  option[--open]=$address option[--bundle-id]=${option[--bundle-id]:-$chrome}
fi
[[ $option[--open] != *$'\n'* ]] || fail "A link has no line breaks."
shown=$(public "$option[--open]" "${option[--open]:+$hidden}")
(($given[(Ie)--max-steps] && $given[(Ie)--max-moves])) && fail "Give --max-steps or --max-moves, not both: they are the same."
for name in --max-moves ${given[(r)--max-steps]}; do
  [[ $option[$name] =~ '^[1-9][0-9]{0,8}$' ]] || fail "$name has to be a whole number from 1, not $(public "$option[$name]" this)."
done
option[--max-moves]=${option[--max-steps]:-$option[--max-moves]}
[[ $option[--pause] =~ '^([0-9](\.[0-9]+)?|10(\.0+)?)$' ]] || fail "--pause has to be a number of seconds from 0 to 10, not $(public "$option[--pause]" this)."
[[ -n $adb ]] || not_ready "adb is not on PATH and not in $sdk/platform-tools. Install the Android SDK Platform-Tools."
"$adb" start-server 2> /dev/null # before the lock: the server lives on, and would hold it
[[ ${option[--udid]:-$TALKOVER_UDID} != *[@/]* ]] || fail "--udid and TALKOVER_UDID take a serial, as adb devices shows them, and no address."
udid=$option[--udid]
if [[ -z $udid && $TALKOVER_UDID =~ '^(booted|[0-9A-Fa-f-]{36})$' ]]; then
  say "TALKOVER_UDID has a simulator, $TALKOVER_UDID, which --android leaves out."
elif [[ -z $udid && -n $TALKOVER_UDID ]]; then
  udid=$TALKOVER_UDID
  say "No --udid: using $udid, from TALKOVER_UDID."
fi
[[ $command == doctor ]] && doctor
if [[ -z $udid ]]; then
  find_devices
  (($#devices == 1)) || not_ready "Give --udid: adb shows $#devices devices${devices:+: ${(j:, :)devices}}."
  udid=$devices[1]
  say "No --udid: using $udid, the one device that adb shows."
fi
pictures=${option[--pictures]:+${option[--pictures]:a}}

# One run per device. device.sh's adb inherits the lock, so it is free only when everything is put back.
exec 9> "$(lock)" || exit 1
lockf -s -t 5 9 || fail "A run is already up on this device, or is still putting its settings back."

check_device || not_ready "$problem"
check_talkback || not_ready "$problem"
check_screen || not_ready "$problem"
find_front
[[ -z $option[--open] ]] || { reach_mac; open_link; }
[[ $front =~ '^[A-Za-z0-9_.]+$' ]] || not_ready "No app is in front on $udid. Open your app on the right screen."
[[ -z $option[--bundle-id] || $option[--bundle-id] == $front ]] || not_ready "$(public "$option[--bundle-id]" "That app") is not in front on $udid. $front is."
[[ -n $option[--bundle-id] ]] || say "No --bundle-id: using $front, the app in front."
web=
if [[ $front == $chrome ]]; then
  not_first_screen "$screen"
  web=yes
  (($given[(I)--max-(steps|moves)])) || option[--max-moves]=500
  browser_version=$(of_device dumpsys package $chrome | sed -n 's/^ *versionName=//p' | head -n 1)
fi

[[ -z $pictures ]] || mkdir -p -- "$pictures" || fail "The folder for the pictures cannot be made: $pictures"
text_too=$given[(Ie)--text]
[[ -z $option[--out] ]] || if ((text_too)); then sysopen -w -o creat,trunc,cloexec -u 4 "$option[--out]"; else exec 1> "$option[--out]"; fi ||
  fail "The file for the lines cannot be made: $option[--out]"
run=$(mktemp -d) || exit 1
log=$run/log
mkdir -p "$build" || fail "The folder for the build cannot be made: $build"
exec 8> "$build/.lock" || exit 1
lockf -s 8
if needs_build; then
  check_sdk || not_ready "$problem"
  say "Building the helper first, in $build."
  build_helper || fail "The build failed. The whole output is in $log"$'\n'"$(grep -i error "$log")"
fi
helper=$run/installed.apk
cp "$build/helper.apk" "$helper" || exit 1
exec 8>&-
if [[ $(of_device 'md5sum $(pm path dev.talkover.helper | cut -d: -f2)') != $(/sbin/md5 -q "$helper")* ]]; then
  # Android turns a service off when its app is replaced: not under a run from another Mac, or while one is left behind.
  put_back
  [[ $went != busy ]] || fail "$elsewhere"
  say "Installing the TalkOver helper on $udid."
  # A helper that another folder of TalkOver built has another key, and Android refuses to go over it.
  on_device install -r "$helper" >> "$log" 2>&1 ||
    { on_device uninstall dev.talkover.helper && on_device install "$helper"; } >> "$log" 2>&1 ||
    fail "The helper could not be installed. The whole output is in $log"$'\n'"$(tail -n 3 "$log")"
fi

# Prints a line: to a terminal, and with --text, only the words of a walk, for a person.
for_person=$((text_too != 0))
[[ -t 1 ]] && for_person=1
line() {
  # Node's readline ends a line at these two characters, which jq writes as they are.
  local text=${${1//$'\xe2\x80\xa8'/\\u2028}//$'\xe2\x80\xa9'/\\u2029}
  ((! text_too)) || [[ -z $option[--out] ]] || print -r -u 4 -- "$text" 2> /dev/null || stopped="The lines could not be written."
  ((for_person)) && text=$(jq -r --arg page "$page" --argjson text_too $text_too --arg web "$web" --argjson most $option[--max-moves] '
    def hex: [recurse(if . > 15 then . / 16 | floor else empty end) % 16 | "0123456789ABCDEF"[.:. + 1]] | reverse | add;
    # A character of an icon font shows as nothing or as an empty box.
    def clean: gsub("(?<icon>\\p{Co})"; "(icon U+\(.icon | explode[0] | hex))") | gsub("[[:cntrl:]\u2028\u2029]"; " ");
    if .type == "step" then "\(.index). \(.utterance // if .nameNotHeard then "(name not heard: walk again)" else "(no speech)" end | clean)"
    elif .type == "stay" and .utterance != null then "   In the same place: \(.utterance | clean)"
    elif .type == "heard" then "   Said by itself: \(.utterance | clean)"
    elif .type == "end" and .reason != "error" then
      (if .notReached then .notReached as {$before, $after, $between} | ($before + $between + $after) as $missed
        | "\nThe app shows elements that TalkBack was not on: " + ([
            if $before != [] then "\($before | length) above the first stop" else empty end,
            if $between then "\($between | length) between or beside the stops" else empty end,
            if $after != [] then "\($after | length) below the last stop" else empty end
          ] | join(", "))
          + " (" + ($missed[:3] | map("\"\(.label | clean)\"") | join(", "))
          + if ($missed | length) > 3 then ", and more" else "" end + ")."
        else "" end) as $missed
      | if .reason == "limit" then "The walk ended: it made all the moves it was allowed (limit). "
          + if $web != "" then "The page may go on: --max-steps \($most * 2) goes further." else "The screen may go on." end + $missed
        elif .reason == "page-end" then "The walk is done: TalkBack is at the last element of the page (page-end)." + $missed
        # After the last element of a page TalkBack always goes on, to the controls of Chrome or back to the first one.
        elif $web != "" then "The walk ended, and TalkBack did not get to the end of the page (stayed)." + $missed
          + "\nWalk again. What can be the cause:\n\($page)"
        elif $missed != "" then "The walk ended, and TalkBack did not get everywhere (stayed)." + $missed
          + "\nWalk again, unless your app hides them on purpose. What can be the cause:\n\($page)"
        else "The walk is done: TalkBack is at the last element (stayed)." end
    elif .type == "end" and $text_too > 0 then "The walk broke off, so this list is not whole: \(.message | clean)"
    else empty end' <<< "$text")
  [[ -z $text ]] || print -r -- "$text" 2> /dev/null || stopped="The lines could not be written."
}

# From here on a signal lets the walk end by itself, so that the settings go back.
stopped=
trap 'stopped="The walk was stopped."' INT TERM HUP
[[ -z $pictures ]] || on_device exec-out screencap -p > "$pictures/before.png"
mkfifo "$run/to" "$run/from" || exit 1
# In a session of its own: a Ctrl-C reaches our whole process group, and device.sh still has to put everything back.
/usr/bin/perl -MPOSIX=setsid -e 'setsid; exec @ARGV or die' \
  "$adb" -s "$udid" shell "command=walk"$'\n'"$(< "$here/device.sh")" < "$run/to" > "$run/from" 2>> "$log" &
session=$!
exec 7> "$run/to" 6< "$run/from"

# One question to device.sh, with a swipe before it or not; the lines of the answer in $answer.
ask() {
  local text
  answer=()
  print -r -u 7 -- "$1" 2> /dev/null || return 1
  while IFS= read -r -t 30 -u 6 text; do
    [[ $text == . ]] && return
    answer+=("$text")
  done
  return 1
}

# Asks, and reads the answer: $n the number of notes so far, $moved, $out when TalkBack left the app, $away when the
# app is not in front any more, $round when TalkBack went round to where it started, and the $fields of a line. $late
# has the fields of each element that TalkBack came to after the last answer. An error goes to $broken. In a page: $in_page
# whether TalkBack is on it, and what the page said by itself: $heard after the swipe, and $heard_before it, a list for
# before the elements in $late and one for after each of them.
listen() { # the question, whether a swipe goes first, the swipe
  local up explored off away turned try text lost longer=0 changes before now_heard
  local -a all=()
  for ((try = 0; try < 3; try++)); do
    not_there_yet
    ask "$1 $n $2 4000 $3" || {
      broken="The connection with the device broke off."
      return 1
    }
    all+=($answer)
    # Android breaks off an answer after 5 seconds, and a slow TalkBack can need longer for the name of an element. Not
    # without an end: an app can make its element anew again and again.
    if [[ $answer == *'"more":true'* && longer -lt 4 ]] && may_go_on; then
      ((longer += 1, try = -1))
      all=()
      set -- "$1" "$2" ""
      continue
    fi
    {
      read -r off now up explored moved out round away turned in_page
      IFS= read -r fields
      IFS= read -r lost
      IFS= read -r changes
      IFS= read -r now_heard
      IFS= read -r before
      late=()
      while IFS= read -r text; do late+=("$text"); done
    } <<< "$(print -rl -- $all | jq -Rnr --arg app "$front" --arg touch $2 --argjson index $index --argjson rotation $rotation \
      --argjson density $density --argjson moves $moves \
      --argjson lines "[${last:-${first:-null}},${stayed:-null}]" --argjson web ${${web:+true}:-false} --slurpfile changed "$run/changed" '
      def dp: . / $density * 100 | round / 100;
      def last_of($type): map(select(.type == $type)) | last;
      # Of the notes about one element. $unsaid: the helper says that it has words, and that TalkBack said none.
      def fields($seconds; $unsaid): last_of("focus") as $focus
        | [.[] | select(.type == "speech") | .text | select(test("\\S"))] as $texts
        | {utterance: (if $texts == [] then null else $texts | join(". ") end)}
          + if $texts == [] then {error: "noSpeech"} else {possiblyTruncated: false} end
          # Another note can come between the helper looking and its answer.
          + if $unsaid and $texts == [] and $focus.frame and any(.[]; .type == "focus" and .same != true)
            then {nameNotHeard: true} else {} end
          + if ($texts | length) > 1 then {texts: $texts} else {} end
          + {moved: ($focus != null and ($texts != [] or any(.[]; .type == "focus" and .same != true))),
            ring: (if $focus.frame then $focus.frame | map_values(dp) else null end), seconds: $seconds}
          # In a page: `step` takes it out of the line again.
          + if $web then {page: (if ($focus.package // $app) == $app then $focus.page else false end)} else {} end;
      def letters: ascii_downcase | [scan("[\\p{L}\\p{N}]+")] | add // "";
      [inputs | fromjson?] as $all
      # What a page says by itself: words that it put in a live region, also just before the last answer. The first words
      # after TalkBack came to an element are about that one, when they begin with its name (its first three
      # lines) or with the words of its parts.
      | ([$all[] | select($web and .type == "live") | .words | {all: letters, lines: [split("\n")[] | letters]} | select(.all != "")]) as $changes
      # The note of an element can come after its first words: so by the time when the event was made.
      | ([range($all | length)] | sort_by($all[.].made // $all[.].at // 0, .)) as $order
      | (reduce $order[] as $i ({name: [], parts: [], heard: []}; $all[$i] as $note
          | if $note.type == "focus" and $note.same != true then ($note.words // "" | split("\n") | map(letters)) as $words
              | .name = ($words[:3] - [""]) | .parts = ($words[3:] - [""])
            elif $note.type == "live" and $note.here and .name + .parts != [] then .name += [$note.words | letters]
            elif $note.type == "speech" then ($note.text | letters) as $said
              | any($changes[], $changed[0][]?; .all == $said or (.lines | index($said))) as $change
              | any($changes[], $changed[0][]?; .all as $one | $said | startswith($one)) as $begins
              | if $said == "" then .
                elif $change and (.name + .parts | index($said) | not) then .heard += [$i]
                elif any((.name + .parts)[]; . as $own | $said | startswith($own)) or any(.name[]; . as $own | $said | contains($own))
                then .name = [] | .parts = []
                elif $begins then .heard += [$i]
                else .parts = [] end # such as "In list": the name can still come
            else . end) | .heard) as $heard
      | ($all | map(.type) | if $touch == "touch" then rindex("down") // 0 else 0 end) as $finger
      | (first(range($finger; $all | length) | select($all[.].type == "focus" and $all[.].same != true)) // $finger) as $went
      | [range($all | length) as $i | $all[$i] + {i: $i} | select(.type != "live" and ($heard | index($i) | not))] as $notes
      | ($notes | last_of("now")) as $now | ($notes | last_of("down")) as $down
      # What came before the swipe belongs to the element before; at the start only the words of the element count.
      | ($notes | map(.type) | rindex(if $touch == "touch" then "down" else "focus" end) // 0) as $from
      | (if $touch == "touch" then $notes[:$from] else [] end) as $earlier
      # The element of before that was drawn again, at another place too, is not one more. On the way to the first
      # element its new place counts.
      | ($earlier | map(.type == "focus" and .same != true and (.element != true or $moves == 0)) | indices(true)) as $moved_late
      | $notes[$from:] as $since | ($since | map(.type == "focus" and .element != true) | index(true)) as $new
      # So do words that come after the finger, but before TalkBack went on. When the line of that element is out, they
      # are in no line; an element that came late still gets them.
      | ($since[:$new // if $moved_late == [] then 0 else null end]
          | map(select(.type == "speech" and ($new == null or .at < ($since[$new].made // 0))))) as $behind
      | ($since - $behind) as $own
      | ($own | last_of("focus")) as $focus
      | ($own | fields(((($now.at // 0) - ($down.at // $now.at // 0)) / 10 | round) / 100; $now.unsaid == true)
          # The note of an element comes before the page has scrolled. Without a height it is not on the screen.
          # An element that was gone at once has no place in its note, and then the helper still has the one before.
          | if $web then .ring = (if $focus and $focus.frame == null then null else $now.frame end
              | if .height? > 0 then map_values(dp) else null end) else . end) as $fields
      | ([($notes | last_of("off") != null), ($now.n // -1), ($notes | last_of("up") != null),
          ($notes | last_of("explore") != null), $fields.moved, ($fields.moved and $focus.package != $app),
          # From the first element to itself: there is no other one.
          ($now.round == true
            or $index <= 1 and $focus != null and all($own[]; .type != "focus" or .same == true)), ($now.front != null and $now.front != $app),
          ($now.rotation != null and $now.rotation != $rotation), $fields.page] | map(tostring | gsub("\\s"; "")) | join(" ")),
      ($fields | tojson),
      ($earlier[:$moved_late[0]] + if $moved_late == [] then $behind else [] end | map(select(.type == "speech") | .text
          | select(test("\\S") and (. as $text | any($lines[].utterance // ""; contains($text)) | not)) | tojson) | join(", ")),
      ([range($moved_late | length) as $i | $earlier[$moved_late[$i]:$moved_late[$i + 1]]
            + if $i + 1 == ($moved_late | length) then $behind else [] end
          # After the first element another app counts too: a move back can go to a button of the system.
          | select(.[0].package == $app or $moves == 1)] as $late
        | [range($late | length) as $i | $late[$i][0].i as $from | ($late[$i] | fields(0; false))
        # A row with its words in its children, that was drawn again before or after TalkBack said them.
        | select(.utterance or ($late[$i][0].view != true or $moves == 0) and $late[$i + 1][0].view != true) | [$from, .]] as $late
        | ($changes[-50:] | tojson), ([$all[$heard[] | select(. >= $went)].text] | tojson),
          # What came before the swipe: a list for before the late elements, and one for after each of them.
          ([-1, $late[][0], $went] as $ends | [range($late | length + 1) as $i
              | [$all[$heard[] | select(. >= $ends[$i] and . < $ends[$i + 1])].text] | tojson] | join("\t")),
          ($late[][1] | tojson))')"
    [[ $now == (-1|<->) ]] || now=-1
    [[ $off == true || $explored == true ]] && break
    # Without the last line it took too long. The same notes come again with the next answer.
    [[ $now -ge 0 && ($now -lt $n || $2 == touch && $up == true || $2 == start && $moved == true) ]] && break
    all=()
    set -- "$1" "$2" ""
    [[ $2 == touch ]] || sleep 1
  done
  if [[ $off == true ]]; then
    broken="TalkBack is not on any more, or gave no answer, so no swipe was made. $automation"
  elif ((now < 0)); then
    broken="The helper on the device gave no answer in time."
  elif ((now < n)); then
    broken="The helper on the device was started again during the walk."
  elif [[ $turned == true ]]; then
    broken="The screen was turned during the walk."
  elif [[ $explored == true ]]; then
    broken="Android took a swipe for a touch, so TalkBack lost its place. The device or the Mac was busy: walk again."
  elif [[ $2 == touch && $up != true ]]; then
    broken="The device did not take the swipe."
  elif [[ $out == true && $away == true ]]; then
    left_app
  fi
  n=$now
  print -r -- "$changes" > "$run/changed"
  ((index)) || heard=("$now_heard") # of the first stop, when this was the last move to it
  ((! index)) || { heard_before+=("${(@ps:\t:)before}") heard+=("$now_heard") }
  [[ -z $lost ]] || ((! index)) || say "After step $index TalkBack also said $lost, too late for its line. No line has these words."
  [[ -z $broken ]]
}

say_by_itself() { # what the page did, as lists
  local text
  for text in ${(f)"$(print -rl -- "$@" | jq -c '.[]')"}; do
    line "{\"type\":\"heard\",\"schemaVersion\":1,\"utterance\":$text}"
  done
}
said_before() { # the next list, or all that are left
  say_by_itself "${(@)heard_before[1,${1:--1}]}"
  heard_before=("${(@)heard_before[$((${1:-$#heard_before} + 1)),-1]}")
}
said_after() { say_by_itself $heard; heard=(); }

left_app() {
  local list
  broken="TalkBack is not in $front: something else is over it."
  # At most 5 seconds: TalkBack is still on. A list that is not whole does not count.
  list=$(/usr/bin/perl -e 'alarm 5; exec @ARGV' "$adb" -s "$udid" shell ps -A -o NAME < /dev/null 2> /dev/null 7>&- 9>&-) || return 0
  local -a names=(${(f)list})
  # The helper runs during every walk: only a list that has it tells that the app has no process.
  ((! $names[(Ie)dev.talkover.helper])) || [[ -n ${(M)names:#$front(|:*)} ]] ||
    broken="$front does not run any more: it crashed or was stopped. Open it again on the right screen, and walk again."
}

not_there_yet() { # once, when TalkBack is slow to come on, or no step has come for a while after the start line
  [[ -z $waited && -z $stopped ]] && ((! index && EPOCHREALTIME - began >= way_limit)) || return 0
  waited=1
  say "The walk is still busy: TalkBack has not come to the first element yet. It can take minutes to come on, on a new or busy device, or to go back to the top of a long screen."
}

may_go_on() {
  [[ $sysparams[ppid] == $PPID ]] || stopped="The walk was stopped." # our caller is gone
  [[ -z $stopped ]]
}

swipe() { # forward or back, and the question after it
  may_go_on || return 1
  ((index)) && sleep $option[--pause] # not on the way to the first element
  listen ${2:-wait} touch "$swipes[$1]"
}

# Whether the element that TalkBack is on comes right after the first one: it goes back to see that, on again, and
# makes the last move once more.
after_first() {
  local -a kept_late=("${late[@]}")
  swipe back || return 1
  jq -e --argjson now "$fields" '.ring and .ring == $now.ring and .utterance and .utterance == $now.utterance' <<< "$first" > /dev/null || return 1
  swipe forward && [[ $moved == true && $out == false ]] && swipe forward || return 1
  late=("${kept_late[@]}" "${late[@]}")
}

# The events of one swipe over half the screen, in about 50 ms. The touchscreen does not turn with the display.
events() { # from and to, in ten-thousandths of the width as it is now
  local i x y at text='"id":1,"command":"inject","events":'
  local delay='{"id":1,"command":"delay","duration":8}'
  for i in {0..6}; do
    at=$(($1 + ($2 - $1) * i / 6))
    case $rotation in
      0) x=$at y=5500 ;;
      1) x=4500 y=$at ;;
      2) x=$((9999 - at)) y=4500 ;;
      3) x=5500 y=$((9999 - at)) ;;
    esac
    ((i)) && print -rn -- "{${text}"'['"3,53,$x,3,54,$y,0,0,0]} $delay " ||
      print -rn -- "{${text}"'['"3,47,0,3,57,1,3,53,$x,3,54,$y,1,330,1,0,0,0]} $delay "
  done
  print -r -- "{${text}"'['"3,57,-1,1,330,0,0,0,0]}"
}

step() { # the fields of a line
  local picture=
  set -- "$1" "${2/,\"page\":(true|false|null)/}"
  print -r -- "$2" >> "$run/heard"
  if [[ -n $pictures ]]; then
    ((shots += 1))
    picture=${(l:3::0:)shots}.png
    on_device exec-out screencap -p > "$pictures/$picture"
    picture=",\"picture\":\"$picture\""
  fi
  if [[ $1 == stay ]]; then
    line "{\"type\":\"stay\",\"schemaVersion\":1,${${2#\{}%\}}$picture}"
  else
    ((index += 1))
    line "{\"type\":\"step\",\"schemaVersion\":1,\"index\":$index,${${2#\{}%\}}$picture}"
  fi
}

# To the first element of a page, for $first: the one from which a move back leaves the page, or where it comes to nothing
# three times. $on is the element that TalkBack is on. TalkBack can go past the first one on its way in, and any one move can come
# to nothing, or come late: so what a move did counts, and not what it should have done.
first_of_page() { # the element that TalkBack is on, or nothing
  local on=$1 was first_one= top= went
  local -i tries outside=0 left=0 nothing=0
  for ((tries = 0; tries < 600; tries++)); do
    if [[ -z $on || $on == *',"page":false'* ]]; then # Chrome's own controls can come before the page, and after it
      ((++outside < 30)) || { page_in_front && broken="TalkBack came to no element of the page."; return 1; }
      turn forward || return 1
      continue
    fi
    outside=0
    # After four times out and in, one that is nowhere the same has to do.
    if same_place "$on" "$first_one" || ((left == 4)); then
      first=$on
      return 0
    fi
    was=$on
    turn back || return 1
    if [[ -n $went ]]; then
      [[ $on != *',"page":false'* ]] || { first_one=$was; left+=1; }
    else
      same_place "$on" "$top" || nothing=0
      if ((++nothing == 3)); then
        first=$on
        return 0
      fi
      top=$on
      turn forward || return 1
    fi
  done
  broken="TalkBack did not come to a first element in $tries moves."
  return 1
}

turn() { # one move, and what it did to $on
  went=
  swipe $1 || return 1
  # The place of one that came late is from before the page scrolled.
  (($#late)) && went=yes on=$(jq -c '.ring = null' <<< "$late[-1]")
  [[ $moved != true ]] || went=yes on=$fields
}

same_place() { # of two elements; by their words when one has no place
  jq -ne --argjson a "${1:-null}" --argjson b "${2:-null}" '$a and $b and if $a.ring and $b.ring then $a.ring == $b.ring
    else $a.utterance and $a.utterance == $b.utterance end' > /dev/null
}

# Whether Chrome shows a page: after a link it gets time to load, and then until no more elements come.
page_is_there() {
  local seen asked last= still=$EPOCHREALTIME limit=$((${#option[--open]} ? page_limit : link_limit))
  local end=$((SECONDS + limit))
  while may_go_on; do
    ask "page $chrome - -" || { broken="The connection with the device broke off."; return 1; }
    # Words of an error, such as "This site can't be reached" and "ERR_CONNECTION_REFUSED".
    seen=$(print -rl -- $answer | jq -Rr 'fromjson? | select(has("page")) | if .error then "error " + ([.error | split("\n")[] | select(test("\\S"))]
      | [.[0], (.[1:][] | select(test("^((NET::)?[A-Z0-9]+(_[A-Z0-9]+)+|HTTP ERROR [0-9]+)$")))] | join(", ")) elif .page then "\(.elements)" elif .toolbar then "toolbar" else "none" end')
    if [[ $seen == error\ * ]]; then
      no_page=1 broken="Chrome could not get the page, so no walk was made${shown:+: $shown} (${seen#error })"
      return 1
    fi
    asked=$(question)
    if [[ -n $asked ]]; then
      no_page=1 broken="Chrome asks something over the page, so no walk was made: \"$asked\". Answer it on $udid, and walk again."
      return 1
    fi
    [[ $seen == $last ]] || still=$EPOCHREALTIME last=$seen
    [[ $seen == [1-9]* ]] && ((EPOCHREALTIME - still >= 1)) && return
    # Without its toolbar, Chrome shows something else, and no page that still loads.
    if ((SECONDS >= end)) || { [[ $seen == none ]] && ((EPOCHREALTIME - still >= link_limit)) }; then
      [[ $seen != [1-9]* ]] || return 0 # it is there, and changes all the time
      no_page=1 broken="Chrome shows no web page on $udid, so no walk was made. Open a page in Chrome, or give its address. When Chrome asks something over the page, answer that first."
      [[ -n $seen && $seen != 0 && ($seen != toolbar || -z $option[--open]) ]] || broken="The page did not load within $limit seconds${shown:+: $shown}"
      return 1
    fi
    sleep 0.25
  done
  return 1
}

# What Chrome asks over the page, for a message, or nothing. Of the last answer about the page.
question() {
  print -rl -- $answer | jq -Rr 'fromjson? | .over // empty | [split("\n")[] | select(test("\\S"))] | join(", ") | gsub("[[:cntrl:]\u2028\u2029]"; " ")'
}

# Whether the page is still the one in front, with its elements, before the walk says that it is at its end. Without them
# TalkBack left the page because something came over it.
page_in_front() {
  local asked try answered=
  for try in {1..4}; do # a page that changes right now can be without elements for a moment
    ((try == 1)) || sleep 0.25
    ask "page $chrome - -" || { broken="The connection with the device broke off."; return 1; }
    [[ $answer != *'"page":'* ]] || answered=1
    asked=$(question)
    [[ -z $asked ]] || break
    print -rl -- $answer | jq -Re 'fromjson? | select(.page and .elements > 0 and (.error | not))' > /dev/null && return
  done
  broken="The page is not in front any more: something is over it, or Chrome left it. Look at $udid, and walk again."
  [[ -n $answered ]] || broken="The helper on the device gave no answer in time." # Android breaks it off after 5 seconds
  [[ -z $asked ]] || broken="Something of Chrome is over the page: \"$asked\". Answer it on $udid, and walk again."
  return 1
}

# Walks, and leaves the reason of the end in $reason; 1 after an error, with why in $broken or $stopped.
walk() {
  local back still=0 stays=0 ready first_out= none rtl
  read -r -t 60 -u 6 ready
  [[ $ready != busy ]] || { broken="$elsewhere"; return 1; }
  [[ $ready == ready ]] || { broken="TalkBack could not be turned on."; return 1; }
  # The question of `about` has no use for the other words of the line.
  for ((back = SECONDS + helper_limit; 1; )); do
    may_go_on || return 1
    not_there_yet
    ask "about - - -" || { broken="The connection with the device broke off."; return 1; }
    about=$(print -rl -- $answer | jq -Rrc 'fromjson? | select(.android)')
    [[ -n $about ]] && break
    ((SECONDS < back)) || { broken="The helper did not come on within $helper_limit seconds. $automation"; return 1; }
    sleep 0.25
  done
  # The helper can be there long before TalkBack. Only asked, never turned on again: that would hide a TalkBack that ends.
  for ((back = SECONDS + talkback_limit; 1; )); do
    may_go_on || return 1
    not_there_yet
    ask "on - - -" || { broken="The connection with the device broke off."; return 1; }
    [[ $answer == *'"on":true'* ]] && break
    ((SECONDS < back)) || { broken="TalkBack did not come on within $talkback_limit seconds. $automation"; return 1; }
    sleep 0.25
  done
  { read -r density; read -r rotation; read -r rtl; } <<< "$(jq -r '.density, .rotation, .rtl' <<< "$about")"
  [[ $density =~ '^[0-9]+(\.[0-9]+)?$' && $rotation == [0-3] ]] || { broken="The helper gave an answer that cannot be read."; return 1; }
  swipes=(forward "$(events 2500 7500)" back "$(events 7500 2500)")
  # Where the screen reads from right to left, TalkBack goes on with a swipe to the left.
  [[ $rtl != true ]] || swipes=(forward "$swipes[back]" back "$swipes[forward]")
  [[ -z $web ]] || page_is_there || return 1
  started=1 began=$EPOCHREALTIME
  line "$(jq -c --arg runner "$runner" --arg app "$front" --arg web "$web" --arg version "$browser_version" '{type: "start",
    schemaVersion: 1, runner: $runner, platform: "android", android, talkback, bundleId: $app}
    + if $web != "" then {browser: "Chrome", browserVersion: $version} else {} end' <<< "$about")"

  (($given[(Ie)--silent])) || ask "voice - - -"
  ((! $given[(Ie)--captions])) || ask "captions - - -"

  # To the first element: back until TalkBack stays where it is. One move can come to nothing in the middle, when the
  # app has to scroll first: so then on and back again, and only the second one counts. What it said there last is step 1.
  listen wait start || return 1
  [[ $moved == true ]] && first=$fields first_out=$out
  if [[ -n $web ]]; then
    first_of_page "$first" || return 1
    still=2 first_out=false
  fi
  for ((back = 0; still < 2; back++)); do
    ((back < 200)) || { broken="TalkBack did not come to a first element in 200 moves back."; return 1; }
    swipe back || return 1
    (($#late)) && first=$late[-1] first_out=false still=0 # where TalkBack was when this move began
    [[ $moved == true ]] && first=$fields first_out=$out
    if [[ $moved == true && $round == false ]]; then # it is not there yet
      still=0
      continue
    fi
    ((still += 1))
    ((still < 2)) || break
    swipe forward || return 1
    # TalkBack can come on without an element, and then this move brings it to one. It has to go on and back again too:
    # a second move back from the first element would go round to the last.
    none=
    [[ -z $first && $moved == true ]] && none=yes first=$fields first_out=$out
    swipe back || return 1
    [[ -z $first ]] && (($#late)) && none=yes first=$late[-1] first_out=false # that move came in late
    if [[ -n $none ]]; then
      still=0
      [[ $moved == true ]] || { swipe forward && swipe back || return 1; }
    fi
    [[ $moved == true ]] && first=$fields first_out=$out
  done
  [[ -n $first ]] || { broken="TalkBack came to no element."; return 1; }
  [[ $first_out == false ]] || { left_app; return 1; }
  first=${first/,\"moved\":true,/,\"moved\":false,}
  step step "$first"
  said_after
  [[ -z $web ]] || ask "page $chrome - -" # a question that is gone by now does not count at the end
  ask "tree $front ${${web:+page}:--} -" && print -rl -- $answer > "$run/above"

  while ((moves < option[--max-moves])); do
    ((moves += 1))
    if ((stays)); then swipe forward round; else swipe forward; fi || return 1
    # The last swipe of the way to the first element came in after its time, and took TalkBack round to the last one.
    # Not when this move went on to a new element: then the app had put TalkBack further on. From the last element there is
    # nothing to go on to, but the second one can be the last. The first element that was drawn again is not in $late.
    if (($#late && moves == 1)); then
      # Only its place and its words tell it when TalkBack went away and came back, or when the app made it anew.
      if jq -e --argjson late "$late[-1]" --argjson count $#late '.ring and $late.ring and ([.ring, $late.ring | [.width, .height]] | .[0] == .[1]) and
        (if $late.utterance then .utterance == $late.utterance else $count > 1 or .ring == $late.ring end) and
          (.ring.x - $late.ring.x | fabs) < .ring.width / 2 and (.ring.y - $late.ring.y | fabs) < .ring.height / 2' <<< "$first" > /dev/null; then
        late=()
      elif if [[ $moved != true ]]; then ! after_first; else [[ $out == true ]] || jq -e --argjson now "$fields" '.ring and .ring == $now.ring' <<< "$first" > /dev/null ||
        # But below the last row that shows, a list can go on. Then something lies between the first element and that row.
        jq -nRe --argjson late "$late[-1]" --argjson first "$first" --argjson density $density '$first.ring and $late.ring and
          any(inputs | fromjson? | .frame | map_values(. / $density); .y + 0.1 > $first.ring.y + $first.ring.height
            and .y + .height < $late.ring.y + 0.1)' "$run/above" > /dev/null; fi; then
        broken=${broken:-TalkBack left the first element by itself: the device was slow. Walk again.}
        return 1
      fi
    fi
    said_before 1
    for back in $late; do
      if [[ -n $web ]]; then
        [[ $back != *',"page":false'* ]] || { page_in_front && reason=page-end; return; }
        # Its place is from before the page scrolled.
        back=$(jq -c '.ring = null' <<< "$back") || { broken="The line of an element could not be made."; return 1; }
      fi
      stays=0
      pictures= step step "$back" # the screen already shows the next element
      last=$back
      said_before 1
    done
    said_before
    # After the last element TalkBack stands still once, and the next move goes round to the first one.
    # After the last one of a page come Chrome's own, or the first one again when a dialog of the page is open.
    if [[ $moved == true && ($out == true || $round == true || -n $web && $in_page == false) ]]; then
      [[ -z $web ]] || page_in_front || return 1
      reason=${${web:+page-end}:-stayed}
      return
    fi
    if [[ $moved == true ]]; then
      stays=0
      step step "$fields"
      last=$fields stayed=
    else
      ((stays += 1))
      step stay "$(jq -c --argjson at "${last:-$first}" '.ring = $at.ring' <<< "$fields")"
      stayed=$fields
      said_after
      ((stays < 2)) || { [[ -z $web ]] || page_in_front && reason=stayed; return; }
      continue
    fi
    said_after
  done
  sleep $option[--pause]
  [[ -z $web ]] || page_in_front || return 1
  reason=limit
}

runner=$(sed -n 's/.*static let version = "\(.*\)"/\1/p' "${here:h}/ios/TalkOverRunner/Run.swift")
typeset -A swipes
late=()
n=0 index=0 moves=0 shots=0 started=0 began=$EPOCHREALTIME waited= reason= broken= first= last= stayed= heard_before=() heard=() no_page=0 density=1 rotation=0
: > "$run/above" > "$run/below" > "$run/heard" > "$run/changed"
walk
said_before # at the end of a page, or before an error
said_after
[[ $reason == (stayed|page-end) ]] && ask "tree $front ${${web:+page}:--} -" && print -rl -- $answer > "$run/below"
trap '' INT TERM HUP # a signal would break off what puts everything back
exec 7>&-            # the end of its input: device.sh does that now
back=
while IFS= read -r -t 30 -u 6 text; do [[ $text == back ]] && back=yes; done
code=0
[[ -n $back || $broken == $elsewhere ]] || put_back || {
  say "The settings of $udid did not go back. Run $me doctor --udid $udid when the device answers again. The log may say why: $log"
  code=1
}

message=${stopped:-$broken}
if ((started)); then
  # The trees in files: together they can be more than macOS lets a command have as arguments.
  end=$(jq -nc --arg reason "$reason" --arg message "$message" --argjson steps $index --argjson density $density \
    --rawfile above "$run/above" --rawfile below "$run/below" --slurpfile heard "$run/heard" \
    --argjson first "${first:-null}" --argjson last "${last:-${first:-null}}" '
    def elements($tree): [$tree | split("\n")[] | fromjson? | .frame |= map_values(. / $density * 100 | round / 100)];
    def missed($tree; at): [elements($tree)[]
      | .label as $label | select((.frame | at) and all($heard[].utterance // ""; contains($label) | not))];
    # Neither above the first stop nor below the last. A false warning is worse than a miss, so in doubt an element is
    # left out, and all of them when a tree or a stop shows that something moved.
    def letters: ascii_downcase | [scan("[\\p{L}\\p{N}]+")] | add // "";
    def only_ones($tree): elements($tree) | group_by(.label | letters) | map(select(length == 1)[0])
      | INDEX(.label | letters) | del(.[""]);
    # By more than what rounding to dp makes of two rows without a gap.
    def touches($b): .x + 0.1 < $b.x + $b.width and $b.x + 0.1 < .x + .width
      and .y + 0.1 < $b.y + $b.height and $b.y + 0.1 < .y + .height;
    def between: [$heard[] | {ring, said: (.utterance // "" | letters)}] as $stops
      | only_ones($above) as $then | only_ones($below) as $now
      | if any($stops[]; .ring == null) or any($then | to_entries[]; . as {$key, $value}
          | $now[$key] != null and $now[$key].frame != $value.frame) then [] else
        # The labels that a stop said and that are where it is: "milk" in "remove milk" is not the text Milk beside it.
        [$stops[] | . as $stop | .own = [$then | to_entries[] | select((.key as $key | $stop.said | contains($key))
          and (.value.frame | touches($stop.ring))) | .key]] as $stops
      | if any($stops[]; .said as $said | .own == [] and any($then | keys[]; . as $key | $said | startswith($key))) then [] else
        [$then | to_entries[] | . as {$key, $value} | select($now[$key] == $value
          and $value.frame.y + $value.frame.height > $first.ring.y and $value.frame.y < $last.ring.y + $last.ring.height
          and all($stops[]; (.ring | touches($value.frame) | not)
            and (reduce (.own[] | select(contains($key))) as $own (.said; split($own) | join(" ")) | contains($key) | not))) | $value]
        | sort_by(.frame.y, .frame.x) end end;
    {type: "end", schemaVersion: 1}
    + if $message != "" then {reason: "error", message: $message, steps: $steps} else {reason: $reason, steps: $steps}
      + ({before: (if $first.ring then missed($above; .y + .height <= $first.ring.y) else [] end),
          after: (if $last.ring then missed($below; .y >= $last.ring.y + $last.ring.height) else [] end)}
        + (between | if . == [] then {} else {between: .} end)
        | if .before + .after + .between == [] then {} else {notReached: .} end) end' 2>> "$log")
  [[ -n $end ]] || stopped="The last line could not be made."
  line "$end"
  message=${stopped:-$broken}
  [[ -z $message ]] || say "The walk ended with an error: $message"
else
  say "The walk did not start: $message"
fi
[[ -z $message ]] || code=$((code || ! no_page ? 1 : 2))
if ((code == 1)); then
  say "What adb said: $log"
  rm -rf "$run"/{helper,installed.apk,to,from,above,below,heard,changed}
else
  rm -rf "$run"
fi
if [[ -n $web && $reason == stayed && -z $message ]]; then
  say "The page was not walked to its end: TalkBack did not go on. Walk again."
  code=1
fi
exit $code
