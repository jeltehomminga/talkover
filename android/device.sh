# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Runs on the device, in its own shell: run.sh hands this text to `adb shell`, after a line with command=walk or
# command=back. It turns TalkBack on with the helper as its speech engine, sends the swipes, and puts everything
# back when its input ends. That happens however run.sh ends, also with kill -9. When the device goes down first, or
# Android stops this shell too, as it can when a cable is pulled, the old values are still in $old, for `command=back`
# of the next run or doctor.
old=/data/local/tmp/talkover-before
helper=dev.talkover.helper
talkback=com.google.android.marvin.talkback
dialog="$talkback android.permission.POST_NOTIFICATIONS user-fixed"
trap '' HUP INT TERM PIPE # adb can be gone while the settings still have to go back

get() { settings get secure "$1" < /dev/null; }
put() {
  if [ "$2" = null ]; then settings delete secure "$1"; else settings put secure "$1" "$2"; fi < /dev/null > /dev/null
}
ask() { dumpsys activity service $helper/.Reader "$@" < /dev/null; }

without() { # a list of services, and what to leave out of it
  list=$(echo "$1" | tr : '\n' | grep -E -v "$2" | tr '\n' :)
  list=${list%:}
  echo "${list:-null}"
}

# Takes away only what a run brought: after a broken one, a person can have set the engine or a service by hand.
put_back() {
  # Something can have emptied the folder: then the settings still tell that a run was here.
  [ -e $old ] || case $(get tts_default_synth)$(get enabled_accessibility_services) in *$helper*) ;; *) return 0 ;; esac
  services= enabled= engine= asks= ours=
  [ ! -e $old ] || { read -r services; read -r enabled; read -r engine; read -r asks; } < $old
  case $asks in
    yes | no) ;;
    *) # lost, or not whole: only what is surely ours can go
      services=$(without "$(get enabled_accessibility_services)" "^$helper/")
      enabled=$(get accessibility_enabled) engine=null
      [ "$services" != null ] || enabled=0 ;;
  esac
  brought="^$helper/|^$talkback/.*TalkBackService\$"
  case :$services: in
    *:$talkback/.TalkBackService:* | *:$talkback/$talkback.TalkBackService:*) brought="^$helper/" ;;
  esac
  for try in 1 2 3 4 5 6; do # Android can write its own list once more, a moment later
    if list=$(get enabled_accessibility_services) && now=$(get tts_default_synth); then
      rest=$(without "$list" "$brought")
      [ "$rest" != null ] || [ -n "$services" ] || rest=
      if [ "$rest" != "$list" ] || [ "$now" = $helper ]; then
        put enabled_accessibility_services "$rest"
        case $rest in
          "$services") ours=yes ;;
          null) ours=yes enabled=0 ;; # the others are gone since
        esac
      elif [ -z "$ours" ] || [ "$(get accessibility_enabled)" = "$enabled" ]; then
        break
      fi
      [ -z "$ours" ] || put accessibility_enabled "$enabled"
      sleep 1 # TalkBack says that it goes off: to the silent engine, so before the engine changes
      [ "$now" != $helper ] || put tts_default_synth "$engine"
    else
      sleep 1
    fi
    [ $try != 6 ] || return 1
  done
  # Without TalkBack on the device there is no flag any more, but a device that goes down knows no app at all.
  [ "$asks" != yes ] || pm clear-permission-flags $dialog < /dev/null ||
    { pm path android && ! pm path $talkback; } < /dev/null > /dev/null || return 1
  sleep 3 # Android writes its settings to the disk a moment later, and the power can go right after a walk
  rm -f $old && sync
}

# One run per device, also when the other one comes from another Mac. Android's shell keeps 9 from the commands it runs.
exec 9< /data/local/tmp
for try in 1 2 3 4 5 6 7 8; do # an earlier run can still be putting things back
  flock -n 0 <&9 && break
  [ $try != 8 ] || { echo busy; exit 1; }
  sleep 1
done

if [ $command = back ]; then
  put_back && echo back
  exit
fi

put_back || exit 1 # what a run that was killed left behind
services=$(get enabled_accessibility_services) && enabled=$(get accessibility_enabled) &&
  engine=$(get tts_default_synth) || exit 1
# TalkBack asks for the permission to send notifications when it comes on, over the app. Not when it was refused for good.
asks=no
case $(dumpsys package $talkback < /dev/null | grep -m 1 'POST_NOTIFICATIONS: granted=') in
  *granted=false*USER_FIXED*) ;;
  *granted=false*) asks=yes ;;
esac
# On the disk before anything changes: the power can go at any moment.
save() { printf '%s\n' "$services" "$enabled" "$engine" $asks > $old.new && mv $old.new $old && sync; }
save || exit 1
[ $asks = no ] || pm set-permission-flags $dialog < /dev/null
put tts_default_synth $helper
list=$helper/$helper.Reader
case $services in
  null | '') ;;
  *) list=$services:$list ;;
esac
case :$services: in
  *:$talkback/.TalkBackService:* | *:$talkback/$talkback.TalkBackService:*) ;;
  *) list=$list:$talkback/$talkback.TalkBackService ;; # its other services, such as Select to Speak, are not TalkBack
esac
put enabled_accessibility_services "$list"
put accessibility_enabled 1
echo ready

# A touchscreen of 10,000 by 10,000, which Android stretches over the display as it is when held upright. Numbers and
# no names, for Android 12. The first events of a new device come in late, and a slow swipe counts as a touch: so
# ten empty ones go first.
touchscreen='{"id":1,"command":"register","name":"TalkOver","vid":6353,"pid":1,"bus":"usb","configuration":[
{"type":100,"data":[1,3]},{"type":101,"data":[330]},{"type":103,"data":[47,53,54,57]},{"type":110,"data":[1]}],"abs_info":[
{"code":47,"info":{"value":0,"minimum":0,"maximum":9,"fuzz":0,"flat":0,"resolution":0}},
{"code":53,"info":{"value":0,"minimum":0,"maximum":9999,"fuzz":0,"flat":0,"resolution":0}},
{"code":54,"info":{"value":0,"minimum":0,"maximum":9999,"fuzz":0,"flat":0,"resolution":0}},
{"code":57,"info":{"value":0,"minimum":0,"maximum":65535,"fuzz":0,"flat":0,"resolution":0}}]}'
warm_up() {
  echo "$touchscreen"
  sleep 1
  for i in 1 2 3 4 5 6 7 8 9 10; do
    echo '{"id":1,"command":"inject","events":[0,0,0]} {"id":1,"command":"delay","duration":8}'
  done
}

# Right after an install Android may not know the helper yet, and then takes it out of the list for good. Only the
# helper goes back in: a person can have turned TalkBack off.
again() {
  list=$(get enabled_accessibility_services) || return
  case $list in
    *$helper/*) return ;;
    null | '') list=$helper/$helper.Reader ;;
    *) list=$list:$helper/$helper.Reader ;;
  esac
  put enabled_accessibility_services "$list"
  put accessibility_enabled 1
}

# Each line of input: a question for the helper in four words, then the events of a swipe that has to go first, or
# nothing. After each answer comes a line with a dot.
exec 3>&1
{ warm_up; while read -r question n touch most swipe; do
  if [ -n "$swipe" ]; then
    # Without TalkBack a swipe would scroll the app or press something in it.
    said=$(ask on)
    case $said in *'"on":'*) ;; *) said=$(ask on) ;; esac # dumpsys can give up on a slow device
    case $said in
      *'"on":true'*) echo "$swipe" ;;
      *) question=off ;;
    esac
  fi
  [ $question != voice ] || n=${engine:-null}
  case $question in
    off) echo '{"type":"off"}' >&3 ;;
    about | on) # before the first swipe
      said=$(ask $question)
      printf '%s\n' "$said" >&3
      case $said in
        *'"android"'* | *'"on"'*) ;;
        *) again ;;
      esac ;;
    *) ask $question $n $touch $most >&3 ;;
  esac
  echo . >&3
done
# The end of uinput's input. On a busy Mac it did not end by itself, and everything below waited for it. Not TERM, which
# it ignores as this shell does. The pattern is not in this shell's own arguments, which are this whole text. LC_ALL=C:
# on a Mac, where the checks run this, -f breaks off over another program with bytes in its command that are no text.
exec >&-
its='input[^ ]* -$'
for try in 1 2 3 4 5 6 7 8 9 10 11; do
  LC_ALL=C pgrep -P $$ -f "$its" > /dev/null || break
  [ $try != 11 ] || LC_ALL=C pkill -9 -P $$ -f "$its"
  sleep 0.5
done; } | uinput - > /dev/null
[ -e $old ] || save # something emptied the folder during the walk
put_back && echo back
