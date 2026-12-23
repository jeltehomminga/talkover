# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Runs on the device, in its own shell: run.sh hands this text to `adb shell`, after a line with command=walk or
# command=back. It turns TalkBack on with the helper as its speech engine, sends the swipes, and puts everything
# back when its input ends. That happens however run.sh ends, also with kill -9 or when the cable is pulled. When
# the device itself goes down first, the old values are still in $old, for `command=back` of the next run or doctor.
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

put_back() {
  [ -e $old ] || return 0
  { read -r services; read -r enabled; read -r engine; read -r asks; } < $old
  for try in 1 2 3 4 5; do # Android can write its own list once more, a moment later
    put enabled_accessibility_services "$services"
    put accessibility_enabled "$enabled"
    sleep 1 # TalkBack says that it goes off: to the silent engine, so before the engine changes
    put tts_default_synth "$engine"
    [ "$(get enabled_accessibility_services)" = "$services" ] && [ "$(get accessibility_enabled)" = "$enabled" ] &&
      [ "$(get tts_default_synth)" = "$engine" ] && break
    [ $try != 5 ] || return 1
  done
  [ "$asks" != yes ] || pm clear-permission-flags $dialog < /dev/null || return 1
  rm $old
}

if [ $command = back ]; then
  put_back && echo back
  exit
fi

put_back || exit 1 # what a run that was killed left behind
services=$(get enabled_accessibility_services)
# TalkBack asks for the permission to send notifications when it comes on, over the app. Not when it was refused for good.
asks=no
case $(dumpsys package $talkback < /dev/null | grep -m 1 'POST_NOTIFICATIONS: granted=') in
  *granted=false*USER_FIXED*) ;;
  *granted=false*) asks=yes ;;
esac
engine=$(get tts_default_synth)
printf '%s\n' "$services" "$(get accessibility_enabled)" "$engine" $asks > $old.new && mv $old.new $old || exit 1
[ $asks = no ] || pm set-permission-flags $dialog < /dev/null
put tts_default_synth $helper
list=$helper/$helper.Reader
case $services in
  null | '') ;;
  *) list=$services:$list ;;
esac
case :$services: in
  *:$talkback/*) ;;
  *) list=$list:$talkback/$talkback.TalkBackService ;;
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

# Each line of input: a question for the helper in four words, then the events of a swipe that has to go first, or
# nothing. After each answer comes a line with a dot.
exec 3>&1
{ warm_up; while read -r question n touch most swipe; do
  if [ -n "$swipe" ]; then
    # Without TalkBack a swipe would scroll the app or press something in it.
    case $(ask on) in
      *'"on":true'*) echo "$swipe" ;;
      *) question=off ;;
    esac
  fi
  [ $question != voice ] || n=${engine:-null}
  if [ $question = off ]; then echo '{"type":"off"}' >&3; else ask $question $n $touch $most >&3; fi
  echo . >&3
done; } | uinput - > /dev/null
put_back && echo back
