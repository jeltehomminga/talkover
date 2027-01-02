#!/bin/zsh -f
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Takes the place of both run.sh in the tests: keeps its platform, arguments (argv has one on each line),
# TALKOVER_BUILD_DIR and pid in $FAKE, writes $FAKE_STDERR in the pieces between its |, and plays run.sh as $FAKE_RUN says.
oldest=27.2
print -r -- ${0:A:h:t} > $FAKE/platform
print -r -- "$*" > $FAKE/args
print -rl -- "$@" > $FAKE/argv
print -r -- "${TALKOVER_BUILD_DIR-unset}" > $FAKE/build-dir
print $$ > $FAKE/pid
step() { print -r -- "{\"type\":\"step\",\"schemaVersion\":1,\"index\":$1,\"utterance\":\"Stop $1\",\"possiblyTruncated\":false,\"moved\":true,\"ring\":{\"x\":16,\"y\":119.67,\"width\":133,\"height\":40.67},\"seconds\":0.5}"; }
print -r -- '{"type":"start","schemaVersion":1,"runner":"0.7.0","xcode":"27.2","ios":"27.2","bundleId":"x"}'
[[ -z $FAKE_STDERR ]] || for piece in "${(@s:|:)FAKE_STDERR}"; do print -rn -u2 -- "$piece"; sleep 0.2; done
case $FAKE_RUN in
  long) # until SIGINT, which it answers as run.sh does: a last step, an end line, a moment to turn VoiceOver off, exit 1
    trap 'print INT > $FAKE/signal; step 99; print -r -- "{\"type\":\"end\",\"schemaVersion\":1,\"reason\":\"error\",\"message\":\"The walk was stopped.\",\"steps\":1}"; sleep 0.3; print > $FAKE/ended; exit 1' INT
    for i in {1..300}; do step $i; sleep 0.1; done ;;
  signal) kill -TERM $$ ;;
  error)
    step 1
    print -r -- '{"type":"end","schemaVersion":1,"reason":"error","message":"The app \"x\" is not running.","steps":1}'
    print -u2 'The walk ended with an error: The app "x" is not running.'
    exit 1 ;;
  no-end) step 1; exit 0 ;;
  cut-character)
    print -n -u2 'After step 1 TalkBack also said "Caf\xc3'; sleep 0.2; print -u2 '\xa9", too late for its line. No line has these words.'
    print -r -- '{"type":"end","schemaVersion":1,"reason":"stayed","steps":0}' ;;
  heard)
    step 1
    print -r -- '{"type":"heard","schemaVersion":1,"utterance":"In 26 minutes"}'
    step 2
    print -r -- '{"type":"end","schemaVersion":1,"reason":"page-end","steps":2}' ;;
  busy)
    print -u2 'Installing the helper.'
    print -u2 'The walk is still busy: TalkBack has not come to the first element yet. It can take minutes.'
    print -u2 'The walk did not start: TalkBack did not come on.'
    exit 1 ;;
  not-opened) print -u2 "No app opens the link."; exit 2 ;;
  texts)
    print -r -- '{"type":"step","schemaVersion":1,"index":1,"utterance":"Pay. Button. Double-tap to activate","possiblyTruncated":false,"texts":["Pay. Button","Double-tap to activate"],"moved":false,"ring":null,"seconds":1.2}'
    print -r -- '{"type":"end","schemaVersion":1,"reason":"stayed","steps":1,"notReached":{"before":[],"after":[],"between":[{"type":"TextView","label":"Milk","identifier":"","frame":{"x":16,"y":136,"width":27.05,"height":20.19}}]}}' ;;
  *)
    step 1
    print -r -- '{"type":"stay","schemaVersion":1,"utterance":"Stop 1","possiblyTruncated":false,"moved":false,"ring":null,"seconds":0.4}'
    print -r -- '{"type":"step","schemaVersion":1,"index":2,"utterance":null,"error":"noSpeech","moved":null,"ring":null,"seconds":1.5,"picture":"002.png"}'
    print -r -- '{"type":"end","schemaVersion":1,"reason":"limit","steps":2}' ;;
esac
