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
page_limit=30 # seconds for a web page to load
page_steps=500 # of a walk of a web page, without --max-steps
safari=com.apple.mobilesafari
way_limit=20 # seconds without a stop, after which a walk says that VoiceOver has not come to the first one yet
limits=https://jeltehomminga.github.io/talkover/limits/#what-voiceover-can-get-wrong
kinds=(contrast elementDetection hitRegion sufficientElementDescription dynamicType textClipped trait)
me=${TALKOVER_COMMAND:-$0} # what the usage and the help call this command: bin/talkover hands over its own name
usage="Usage: $me walk [<address>] [--udid <udid>] [--bundle-id <id>] [--open <link>] [--max-repeats n] [--max-silent n] [--max-steps n] [--pause seconds] [--pictures folder] [--captions] [--text] [--out file]
       $me audit [--udid <udid>] [--bundle-id <id>] [--kinds contrast,hitRegion] [--out file]
       $me tree [--udid <udid>] [--bundle-id <id>] [--out file]
       $me turn [--udid <udid>] --orientation portrait|landscape
       $me doctor [--udid <udid>]
       $me --version
Without --udid, a command uses the simulator in TALKOVER_UDID, or else the one booted simulator with iOS $oldest or later;
without --bundle-id, the app in front.
<address> is a web page, such as https://example.com or localhost:3000: it opens in Safari, and the walk goes from the
first to the last element of the page, at most $page_steps steps. Put quotes around an address with ? or &.
--open opens a link first, such as basket://orders, and walks when its app is in front and the screen stands still,
or after about $link_limit seconds all the same.
When no simulator is booted, walk and doctor of ${TALKOVER_COMMAND:-bin/talkover} use the one Android emulator that runs. ${TALKOVER_COMMAND:-bin/talkover} help --android has the rest.
The kinds, all by default: ${(j:, :)kinds}.
--max-moves is another name for --max-steps: the walk stops after that many moves, 200 by default.
--captions shows at the bottom of the screen what VoiceOver says, also in the pictures: it turns iOS's Caption Panel on for the walk.
--out writes the JSON lines into that file, made or overwritten, instead of stdout.
--text prints the list that a terminal gets, also into a pipe or a file; with --out the JSON lines go into the file and the list to stdout."
help="$usage

Examples, with your app open on a booted simulator:
  $me walk https://example.com
  $me doctor
  $me walk --max-steps 12 --pictures \"\$TMPDIR/walk\"
  $me audit --kinds contrast,hitRegion

To compare two walks, without a simulator: ${TALKOVER_COMMAND:-${here:h}/bin/talkover} diff --help
In a terminal, walk prints the words of each stop, and doctor a list. Into a file or a pipe they print JSON lines, as the other commands always do. Messages go to stderr: https://jeltehomminga.github.io/talkover/json-output/
Exit codes:
  0      the command ran to its end, also at a limit or with an incomplete audit; doctor: every check passed
  1      it could not run (a wrong option, a held lock, a failed build), ended with an error or was stopped, or
         VoiceOver got stuck before the end of a web page. stderr says why
  2      not ready: Xcode older than $oldest, the simulator not booted, not found or older than iOS $oldest, none or
         several booted without --udid, not one app in front without --bundle-id, a link that did not open or that iOS
         asks about, a web page that did not load; doctor: a check failed. stderr says why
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
  local LC_ALL=C # so that bytes that are no UTF-8 do not stop the match
  problem="$(public "$option[--udid]" "What you gave")${from:+, $from,} is not the UDID of a simulator. xcrun simctl list devices shows them."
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
# Apple does not document these messages, and they were seen on iOS 27.2 and 27.3 only: without one that the link was opened,
# no walk, except of a web address that Safari takes, see open_link.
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

# What WebKit has logged since $1 about the page that the link loads in Safari. $page is asked (and no more is known),
# coming, shown (all of its HTML is in, and more is to come), there, failed, or nothing when the log does not say;
# $page_error is the reason, and $page_status what the server answered. Not by the tree of Safari: see Walk.swift. Apple
# does not document these messages either; seen on iOS 27.2 and 27.3. $old_safari is the process of the Safari that was
# stopped.
find_page() {
  local line process= tab= linked= alternate= committed= ended= id next=0 # pages that were asked for and have not taken the place of this one
  local -A answered # by the number of the page in its process
  local -a match mbegin mend
  page= page_error= page_status=
  for line in "${(@f)$(xcrun simctl spawn "$udid" log show --start @$1 --style compact --predicate 'process == "MobileSafari" AND
    subsystem == "com.apple.WebKit" AND (eventMessage CONTAINS "WebPageProxy::did" AND eventMessage CONTAINS "isMainFrame=1" OR
    eventMessage CONTAINS "WebPageProxy::loadRequest:" OR eventMessage CONTAINS "WebPageProxy::loadAlternateHTML" OR
    eventMessage CONTAINS "WebResourceLoader::didReceiveResponse")' 2> /dev/null)}"; do
    [[ $line =~ 'MobileSafari\[([0-9]+):' && $match[1] != $old_safari ]] || continue
    if [[ $match[1] != $process ]]; then
      process=$match[1] tab= linked= alternate= ended= next=0 page= page_error= page_status= answered=()
    fi
    [[ $line =~ 'webPageID=([0-9]+)' ]] && id=$match[1]
    [[ $line != *::didCommitLoadForFrame:* ]] || committed=1 # of any tab: this iOS has that line
    if [[ $line =~ 'pageProxyID=([0-9]+)' ]]; then
      # Safari can load an old tab again at the same time. It asks only for the page of the link with loadRequest.
      if [[ -z $linked && $line == *::loadRequest:* ]]; then
        linked=1 tab=$match[1] alternate= next=0 page=asked
      elif [[ -z $tab && $line == *::didStartProvisionalLoadForFrame:* ]]; then
        tab=$match[1] page=coming
      fi
      [[ $match[1] == $tab ]] || continue
    fi
    case $line in
      *::didStartProvisionalLoadForFrame:*) # Safari's own error page comes right after loadAlternateHTML, and is no next one
        [[ -n $alternate ]] || { ((next += 1)); ended=; [[ $page != asked ]] || page=coming; }
        alternate=
        ;;
      *::loadAlternateHTML*) alternate=1 page=failed ;;
      *::didReceiveResponse:*) # the last one before the page is shown is its own, after every redirect
        [[ $line =~ 'httpStatusCode=([0-9]+)' ]] && answered[$id]=$match[1]
        ;;
      *::didCommitLoadForFrame:*)
        [[ $next == 0 && $page == failed ]] || page=begun page_status=$answered[$id]
        next=0
        ;;
      *::didFinishDocumentLoadForFrame:*) ended=1; [[ $page != begun ]] || page=shown ;;
      *::didFinishLoadForFrame:*) ended=1; [[ $page != (begun|shown) ]] || page=there ;;
      *::didFail*willInternallyHandleFailure=1*) ;; # Safari tries again
      *::didFailProvisional*) # the next page does not come, such as a download, or another one comes in its place (-999)
        ((next == 0)) || ((next -= 1))
        [[ $line =~ 'domain=([A-Za-z]+), code=(-?[0-9]+)' ]] && page_error="$match[1] $match[2]"
        [[ $page != coming || $page_error == *" -999" ]] || page=failed
        ;;
      *::didFail*) # the page broke off: what is there of it stays, unless its HTML was not in. -999: a script stopped it
        [[ $line =~ 'domain=([A-Za-z]+), code=(-?[0-9]+)' ]] && page_error="$match[1] $match[2]"
        [[ $page != begun || $page_error == *" -999" ]] || page=failed
        [[ $page != (begun|shown) ]] || page=there
        ;;
    esac
  done
  [[ $next == 0 && $page != begun ]] || page=coming
  [[ $page != coming || -z $ended || -n $committed ]] || page= # it came in and never began: this iOS has other words for that
}

# Waits until Safari has the page, at most $page_limit seconds since $2. Each look at the log is a command of its own, so
# the time counts from its start. A page whose HTML is in and that goes on loading something is no reason to refuse.
wait_for_page() { # since when to read the log, and the second in which the link opened
  local now shown=
  while now=$EPOCHREALTIME; find_page $1; [[ $page != (there|failed) ]]; do
    [[ $page != (asked|coming) ]] || shown=
    [[ $page != shown ]] || : ${shown:=$now}
    # A page that Safari asked for starts within seconds, also when its server is slow.
    if { [[ -z $page ]] && ((now - $2 >= link_limit)) } || { [[ $page == asked ]] && ((now - $2 >= page_limit)) }; then
      [[ -n $told ]] || say "Safari's log did not say whether the page is there, as can happen on an iOS later than 27.3. The walk starts all the same."
      told=1
      return
    fi
    if [[ -n $shown ]] && ((now - shown >= link_limit || now - $2 >= page_limit)); then
      [[ -n $told ]] || say "The page is there, and still loads something. The walk starts all the same."
      told=1
      return
    fi
    ((now - $2 < page_limit)) || not_ready "The page did not load within $page_limit seconds: $shown_link"
    sleep 0.3
  done
  [[ $page != failed ]] || not_ready "Safari could not get the page, so no walk was made: $shown_link ($page_error)"
}

# Reads since the boot, for a question that is up already. After 14 days that took 20 seconds, so it is done once.
look_back() {
  (zselect -t 200; kill -0 $$ 2> /dev/null && say "Reading the simulator's log for a question \"Open in …?\" that is up already. When it has not been restarted for days, that can take half a minute.") > /dev/null 9>&- &
  find_links --last boot
  kill $! 2> /dev/null
}

# Opens the link of --open or the address, and waits until its app is in front and the screen stands still, at most
# $link_limit seconds. In Safari it waits for the page first.
open_link() {
  local before last= now= still shot name began=$EPOCHSECONDS started opened_at= old_safari= first_page= told= on_web= app
  local question="iOS asks \"Open in …?\" on the simulator, so no walk was made. Tap Open there, which is needed once for each app, and walk again."
  check_server
  if [[ ${(L)option[--open]} == (http|https)://* && ${option[--bundle-id]:-$safari} == $safari ]]; then # not when an app has to take it
    on_web=1
    # The same address goes back to the tab that has it, where the words can be spoiled, see Walk.swift; and every open
    # tab can talk along. After a stop the tabs are still there, and quiet.
    old_safari=$(xcrun simctl spawn "$udid" launchctl list 2> /dev/null | sed -n "s/^\([0-9]*\)	.*UIKitApplication:$safari\[.*/\1/p")
    xcrun simctl terminate "$udid" $safari &> /dev/null
  else
    look_back
    [[ -z $asks ]] || not_ready "$question" # another link would only add a question
    before=$opened
  fi
  found=$(xcrun simctl openurl "$udid" "$option[--open]" 2>&1) || {
    # simctl names the link, in a spelling of its own.
    [[ $shown_link == $option[--open] ]] || found=${(F)${(f)${found//"$option[--open]"/$shown_link}}:#*[/@]*}
    not_ready "The link was not opened. simctl says: ${found:-nothing that can be shown here}"
  }
  SECONDS=0
  while started=$SECONDS; find_links --start @$began; [[ -z $asks && ( -z $opened || $opened == $before ) ]]; do
    if ((started >= link_limit)); then
      [[ -n $on_web ]] || not_ready "iOS did not open the link within $link_limit seconds, or its log did not say so, as can happen right after a start or on an iOS later than 27.3. Open the screen yourself, and walk without --open."
      find_front # Safari was stopped, so when it is in front, the address opened it
      (($front[(Ie)$safari])) || not_ready "iOS did not open the page in Safari within $link_limit seconds${front:+: in front is ${(j:, :)front}}. Open the page in Safari yourself, and walk without an address."
      say "iOS's log did not say that the page was opened, as can happen right after a start or on an iOS later than 27.3. The walk starts all the same."
      opener=$safari
      break
    fi
    sleep 0.2
  done
  [[ -z $asks ]] || not_ready "$question"
  [[ $opener == ${option[--bundle-id]:-$opener} ]] || not_ready "The link opened $opener, and not $option[--bundle-id].${address:+ To walk the app, use --open.}"
  if [[ -n $on_web && $opener != $safari ]]; then # an app took it, so a question can have been over that app all along
    app=$opener
    look_back
    opener=$app
    [[ -z $asks ]] || not_ready "$question"
  fi
  opened_at=$EPOCHREALTIME
  SECONDS=0 # the app and the screen get all of their time, however long the log took
  while find_front; [[ $front != $opener ]]; do
    ((SECONDS < link_limit)) || not_ready "The link opened $opener, but that app is not in front${front:+: ${(j:, :)front}}."
    sleep 0.5
  done
  [[ $opener != $safari ]] || { wait_for_page $began $opened_at; first_page=$page; }
  SECONDS=0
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
  if [[ $opener == $safari ]]; then
    find_page $began # once more: a page can send on to another one
    [[ $page == (there|$first_page) ]] || wait_for_page $began $opened_at
    ((${page_status:-200} < 400)) || say "The server answered $page_status. The walk is of the page that it sent with it."
  fi
  ((EPOCHREALTIME - still >= 1.5)) || say "The screen did not stand still within $link_limit seconds after the link. The walk starts all the same."
  app=$opener
  find_links --start @$began
  : ${opener:=$app} # when the log does not say it
  [[ -z $asks ]] || not_ready "A question \"Open in …?\" came up over the app, so no walk was made. Answer it on the simulator, and walk again."
  [[ -n $option[--bundle-id] ]] || say "No --bundle-id: using $opener, the app that the link opened."
  option[--bundle-id]=$opener
}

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

# Takes an address as the link to open, in Safari. Fails when $1 is none.
take_address() {
  [[ -z $address ]] || fail "Give one address, not two." # first: the second can be the rest of a password with a space
  local LC_ALL=C word=$1 small=${(L)1} shown=$(public "$1") scheme=https # LC_ALL as in public
  if [[ $small =~ '^(localhost|127\.0\.0\.1)(:[0-9]+)?([/?#].*)?$' ]]; then
    word=http://$1
  elif [[ $small != (http|https)://?* ]]; then
    [[ $small != [a-z]*://?* ]] || fail "Give a link of an app to --open: --open ${shown:-basket://orders}"
    [[ $1 != *@* || -n $shown ]] || fail "$whole"
    # A server at home mostly has a port or a number, and no certificate.
    [[ ! ${(L)shown} =~ '^([a-z0-9.-]+:[0-9]+|([0-9]+\.){3}[0-9]+)([/?#].*)?$' ]] || scheme=http
    [[ $scheme == https && $small != [^-/.]*.[a-z0-9]* ]] || fail "Write $scheme://${shown:-example.com} for a web page."
    return 1
  fi
  address=$word
}

# Nobody listens at an address of this Mac: say so, in place of Safari's error page. nc only connects, and asks for nothing.
check_server() {
  local LC_ALL=C # as in public
  local -a match mbegin mend
  [[ ${(L)option[--open]} =~ '^(http(s?)://(localhost|127\.0\.0\.1)(:([0-9]+))?)([/?#].*)?$' ]] || return 0
  /usr/bin/nc -z -G 5 $match[3] ${match[5]:-${${match[2]:+443}:-80}} &> /dev/null || not_ready "Nothing answers at $match[1] on this Mac."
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
    allowed=(--udid --bundle-id --open --max-repeats --max-silent --max-moves --max-steps --pause --pictures --captions --text --out)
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
address=
typeset -A option=(--max-repeats 2 --max-silent 3 --max-moves 200 --pause 0 --kinds ${(j:,:)kinds} --pictures '')
given=()
while (($#)); do
  [[ $1 != (--help|-h) ]] || { print -r -- "$help"; exit 0; }
  [[ $command != walk || $1 == -* ]] || ! take_address "$1" || { shift; continue; }
  (($allowed[(Ie)$1])) || { [[ $1 != --* ]] || set -- "${1%%=*}"; fail "Unknown option: $(public "$1" "a word that is not shown here")"$'\n'"$usage"; }
  [[ $1 != --(text|captions) ]] || { given+=($1); shift; continue; }
  [[ -n $2 && $2 != --* ]] || fail "$1 needs a value."
  option[$1]=$2 given+=($1)
  shift 2
done
if [[ -n $address ]]; then
  [[ -z $option[--open] ]] || fail "Give an address or --open, not both."
  option[--open]=$address
  : ${option[--bundle-id]:=$safari}
fi
[[ $option[--open] != *$'\n'* ]] || fail "A link has no line breaks."
# The runner and its log would have it as it is.
[[ $option[--bundle-id] != *[^A-Za-z0-9._-]* ]] || fail "--bundle-id has to be the ID of an app, such as com.example.app."
shown_link=$(public "$option[--open]" "$hidden")
for name in $required; do
  [[ -n $option[$name] ]] || fail "$usage"
done
[[ -z $option[--orientation] || $option[--orientation] == (portrait|landscape) ]] ||
  fail "--orientation has to be portrait or landscape, not $(public "$option[--orientation]" this)."
(($given[(Ie)--max-steps] && $given[(Ie)--max-moves])) && fail "Give --max-steps or --max-moves, not both: they are the same."
for name in --max-repeats --max-silent --max-moves ${given[(r)--max-steps]}; do
  [[ $option[$name] =~ '^[1-9][0-9]{0,8}$' ]] || fail "$name has to be a whole number from 1, not $(public "$option[$name]" this)."
done
option[--max-moves]=${option[--max-steps]:-$option[--max-moves]}
[[ $option[--pause] =~ '^([0-9](\.[0-9]+)?|10(\.0+)?)$' ]] ||
  fail "--pause has to be a number of seconds from 0 to 10, not $(public "$option[--pause]" this)."$'\n'"$usage"
typeset -U asked=("${(@s:,:)option[--kinds]}") # quotes and @ keep an empty name, so that it is refused
for name in "$asked[@]"; do
  (($kinds[(Ie)$name])) || { [[ $option[--kinds] != *@* ]] || name=; fail "Unknown kind: \"$(public "$name")\""$'\n'"$usage"; }
done
from= # where the device came from, when not from --udid
[[ -n $option[--udid] || -z $TALKOVER_UDID ]] || option[--udid]=$TALKOVER_UDID from="from TALKOVER_UDID"
udid=${(U)option[--udid]}
[[ -z $from ]] || say "No --udid: using $(public "$option[--udid]" "what it has"), $from."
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
on_page= browser_version=
if [[ $command == walk && $option[--bundle-id] == $safari ]]; then
  on_page=1
  (($given[(Ie)--max-steps] || $given[(Ie)--max-moves])) || option[--max-moves]=$page_steps
  browser_version=$(plutil -extract CFBundleShortVersionString raw "$(xcrun simctl get_app_container "$udid" $safari 2> /dev/null)/Info.plist" 2> /dev/null) || browser_version=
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
    TEST_RUNNER_TALKOVER_BROWSER_VERSION=$browser_version \
    TEST_RUNNER_TALKOVER_VOICE_LOG=$run/voice.ndjson \
      /usr/bin/perl -MPOSIX=setsid -e 'setsid; exec @ARGV or die' \
      xcodebuild test-without-building -xctestrun "$product" -destination "platform=iOS Simulator,id=$udid" \
      "-only-testing:TalkOverRunner/VoiceOverTests/$1" -parallel-testing-enabled NO \
      -collect-test-diagnostics never -resultBundlePath "$run/$1.xcresult" \
      < /dev/null >> "$log" 2>&1 &
    print $!
  )
}

# VoiceOver's own log, which has its words whole, and the element: VoiceLog.swift reads it. The `log` in the simulator
# lives on when simctl goes, so its predicate holds a name of this run, by which it is ended. In a session of its own, as
# in start, so that it ends also after a kill -9 of this script or of its group. LC_ALL=C: otherwise pkill -f breaks off
# over another program with bytes in its command that are no text.
listen() {
  : > "$run/voice.ndjson"
  /usr/bin/perl -MPOSIX=setsid -e 'setsid; exec @ARGV or die' /bin/zsh -f -c '
    xcrun simctl spawn $1 log stream --level debug --style ndjson --predicate "process == \"vot\" AND (
      eventMessage BEGINSWITH \"SEND req\" OR eventMessage BEGINSWITH \"Will set element\" OR
      eventMessage BEGINSWITH \"ElementMovement decision\") AND eventMessage != \"talkover-log-$2\"" >> $3 &
    while kill -0 $2 && [[ -e $3 ]]; do sleep 0.2; done
    for try in 1 2 3; do LC_ALL=C pkill -f "talkover-log-$2\""; sleep 0.5; done' zsh "$udid" $$ "$run/voice.ndjson" < /dev/null &> /dev/null 3<&- 4>&- 9>&- &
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
text= last= # not from the environment of the caller
copy() {
  local result=0 chunk words
  local -a stops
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
    words=$(print -r -- "$last${text%$'\n'*}" | jq -rs --argjson from $(($#last > 0)) --arg limits "$limits" --arg page "$on_page" \
      --argjson steps $option[--max-moves] --argjson repeats $option[--max-repeats] --argjson silent $option[--max-silent] --rawfile lines "$run/out.jsonl" '
      def hex: [recurse(if . > 15 then . / 16 | floor else empty end) % 16 | "0123456789ABCDEF"[.:. + 1]] | reverse | add;
      # A character of an icon font shows as nothing or as an empty box.
      def clean: gsub("(?<icon>\\p{Co})"; "(icon U+\(.icon | explode[0] | hex))") | gsub("[[:cntrl:]\u2028\u2029]"; " ");
      # Whether an element is higher up than the one before, or in its place: then the screen scrolled, whatever "moved" says.
      # Not when it is beside it: a tall button at the right of a row is read before the words at the left.
      def scrolled: [.[] | select(.type == "step") | .ring // empty] as $rings | any(range(1; $rings | length); $rings[. - 1] as $a | $rings[.] as $b
        | $b.y + $b.height <= $a.y + $a.height + 1 and ($b.y <= $a.y and $b.x <= $a.x or $b.y + $b.height <= $a.y
          or $b.x < $a.x + $a.width - 1 and $a.x < $b.x + $b.width - 1)); # 1: rings are rounded
      . as $all | range($from; length) as $i | $all[$i]
      | ((.utterance // "(no speech)" | clean) + if .possiblyTruncated then " (may be cut off)" else "" end
        + if .repeat then " (the same again: maybe the same element)" else "" end) as $said
      | if .type == "step" then "\(.index). \($said)"
        elif .type == "stay" and .utterance != null and .utterance != ([$all[:$i][] | select(.type != "heard")][-1].utterance) then "   In the same place: \($said)"
        elif .type == "heard" then "   Said by itself: \($said)"
        elif .type == "end" and .reason != "error" then
          (if .notReached then .notReached as {$before, $after} | ($before + $after) as $missed
            | "\nThe tree of the app has elements that VoiceOver was not on: " + ([
                if $before != [] then "\($before | length) above the first stop" else empty end,
                if $after != [] then "\($after | length) below the last stop" else empty end
              ] | join(" and "))
              + " (" + ($missed[:3] | map("\"\(.label | clean)\"") | join(", "))
              + if ($missed | length) > 3 then ", and more" else "" end + ")."
            else "" end) as $missed
          | [$lines | split("\n")[] | fromjson? | select(.type == "step" or .type == "stay")] as $stops
          | if .reason == "limit" then "The walk ended: it made all the moves it was allowed (limit). "
              + (if $page != "" then "The page may go on: --max-steps \($steps * 2) goes further." else "The screen may go on." end) + $missed
            elif .reason == "page-end" then "The walk is done: VoiceOver is at the last element of the page (page-end)." + $missed
            elif .reason != "stayed" then "The walk ended: " + {
                repeat: "the same words came again and again, and the screen did not show whether VoiceOver moved",
                silent: "VoiceOver said nothing, several times in a row"
              }[.reason] + " (\(.reason)).\nWhen your screen goes on, walk again with " + {
                repeat: "--max-repeats \([10, $repeats * 2] | max)", silent: "--max-silent \([10, $silent * 2] | max)"
              }[.reason] + ".\nOn a screen that scrolls, a walk can end before the last element. That is a known limit: \($limits)" + $missed
            elif $page != "" then "The walk ended, and VoiceOver did not get to the end of the page (stayed)." + $missed
              + "\nWalk again. What can be the cause:\n\($limits)"
            elif $missed != "" then "The walk ended, and VoiceOver did not get everywhere (stayed)." + $missed
              + "\nWalk again, unless your app hides them on purpose. What can be the cause:\n\($limits)"
            # After a scroll, or without a ring at either end, the runner cannot see everything that was missed.
            elif any($stops[]; .moved == null) or ($stops | scrolled) or $stops[0].ring == null or $stops[-1].ring == null then
              "The walk is done: VoiceOver went no further (stayed).\nCompare your screen with the list. After a scroll, a walk can end too early.\n\($limits)"
            else "The walk is done: VoiceOver is at the last element (stayed)." end
        else empty end') || stop
    [[ -z $words ]] || print -r -- "$words" 2> /dev/null || stop
    stops=(${${(f)text%$'\n'*}:#\{\"type\":\"heard\"*}) # what was said in between is no place to compare with
    ((! $#stops)) || last=$stops[-1]$'\n'
    text=${text##*$'\n'}
  fi
  ((result == 3)) && stop # nobody reads our stdout any more
}

# iOS's own bar with VoiceOver's words. Apple does not document these two: a setting, and the process that draws the bar,
# which reads the setting when it starts and which iOS starts again by itself. $panel is what to put back.
panel=
# A Ctrl-C reaches these commands too. They run to their end, or for 30 seconds when they hang.
in_simulator() (trap '' INT TERM HUP; exec /usr/bin/perl -e 'alarm 30; exec @ARGV' xcrun simctl spawn "$udid" "$@" 2>> "$log")
panel_setting() { in_simulator defaults "$1" com.apple.VoiceOverTouch VoiceOverCaptionPanelEnabled "${@:2}"; }
draw_again() { in_simulator launchctl stop com.apple.AccessibilityUIServer; }
panel_back() {
  case $panel in
    none) panel_setting delete ;;
    *) panel_setting write -bool false ;;
  esac
}
captions_on() {
  # Exit code 1: there is no such setting. Any other one: it broke off, and nobody knows what to put back.
  panel=$(panel_setting read || [[ $? != 1 ]] || print none)
  [[ $panel != 1 ]] || { panel=; return; } # somebody has it on all the time
  [[ -n $panel ]] && panel_setting write -bool true && draw_again && return
  say "The captions could not be turned on. The log may say why: $log"
  [[ -z $panel ]] || { panel_back; draw_again; } # it can be on all the same
  panel=
}
captions_off() {
  [[ -z $panel ]] || { panel_back && draw_again; } || say "The captions could not be turned off. The log may say why: $log"
}

waited= began=
# Once, when a walk has written its start line and no stop for a while.
not_there_yet() {
  [[ -z $waited && -s $run/out.jsonl ]] || return
  : ${began:=$EPOCHREALTIME}
  ((EPOCHREALTIME - began >= way_limit)) || return
  waited=1
  [[ $(wc -l < "$run/out.jsonl") -gt 1 || -e $run/stop ]] ||
    say "The walk is still busy: VoiceOver has not come to the first element yet. It can take minutes to load on a new simulator, or to go back to the top of a long screen."
}

: > "$run/out.jsonl"
exec 3< "$run/out.jsonl"
trap stop INT TERM HUP
[[ $command != walk ]] || listen
((! $given[(Ie)--captions])) || captions_on
start $method
while kill -0 $pid 2> /dev/null; do
  copy
  [[ $command != walk ]] || not_there_yet
  [[ $sysparams[ppid] == $PPID ]] || stop # our caller is gone; PPID keeps its first value
  [[ -e $run/stop ]] && ((SECONDS > 60)) && kill -9 $pid # it hangs; testTurnOff has to do it
  sleep 0.1
done
copy
trap '' INT TERM HUP # a signal would break off the commands that check that VoiceOver is off
[[ ! -e $run/voice.ndjson.lost ]] || say "VoiceOver's own log could not be read. So a text can be cut off at 64 characters, as possiblyTruncated says."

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
captions_off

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
elif [[ -n $on_page && $(jq -r .reason <<< "$end") == (stayed|repeat|silent) ]]; then
  say "The page was not walked to its end: VoiceOver did not go on. Walk again."
  code=1
fi
# Who reads only the list has no other sign of it. In a subshell, as in say.
if ((text_too)) && [[ $(jq -r .reason <<< "${end:-null}") == (null|error) ]]; then
  (print -r -- "The walk broke off, so this list is not whole: $(jq -r '.message // "the runner ended early" | gsub("[[:cntrl:]]"; " ")' <<< "${end:-null}")") 2> /dev/null
fi
[[ -e $run/stop ]] && code=1 # also when the runner was done before it saw the stop, or a line was not written
rm -rf "$run/"voice.ndjson{,.lost} "$run/out.jsonl" "$run/stop" "$run/Products" "$run/$method.xcresult" "$run/testTurnOff.xcresult"
exit $code
