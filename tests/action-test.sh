#!/bin/bash
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# Checks lib/action.sh, the script of action.yml, without a simulator: a copy of it runs next to a fake
# bin/talkover, whose doctor and walk print what the test asks for and whose diff is the real lib/diff.zsh.
set -u
cd "$(dirname "$0")/.." || exit 1
export REPO=$PWD

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export FAKE=$work/fake FAKE_DOCTOR="" FAKE_WALKS=settings.jsonl
mkdir -p "$work/checkout/bin" "$work/checkout/lib" "$FAKE"
cp lib/action.sh "$work/checkout/lib/"
touch "$FAKE/xcodebuild.log"

cat > "$work/checkout/bin/talkover" << 'END'
#!/bin/bash
[[ $1 == diff ]] && exec "$REPO/lib/diff.zsh" "${@:2}"
echo "$*" >> "$FAKE/calls"
if [[ $1 == doctor ]]; then
  [[ $FAKE_DOCTOR == fails ]] || exit 0
  echo '{"type":"check","schemaVersion":1,"name":"xcode","ok":false,"detail":"Xcode 27.1","fix":"Select Xcode 27.2."}'
  exit 1
fi
walks=($FAKE_WALKS) # the walks to play, one after the other
file=$FAKE/${walks[$(grep -c ^walk "$FAKE/calls") - 1]}
echo "Output of xcodebuild: $FAKE/xcodebuild.log" >&2
echo "::error::a line of the app" >&2
cat "$file"
! tail -n 1 "$file" | grep -q '"reason":"error"'
END
chmod +x "$work/checkout/bin/talkover"

jq -c 'select(.index != 5) | if .index > 5 then .index -= 1 elif .type == "end" then .steps -= 1 else . end
  | if .index == 3 then .moved = null else . end' examples/settings/lines.jsonl > "$work/without-5.jsonl"
cp examples/settings/lines.jsonl "$FAKE/settings.jsonl"
printf '%s\n' '{"type":"start","schemaVersion":1}' \
  '{"type":"end","schemaVersion":1,"reason":"error","message":"Failed to send moveBackward command","steps":0}' > "$FAKE/error.jsonl"
printf '%s\n' '{"type":"start","schemaVersion":1}' \
  '{"type":"step","schemaVersion":1,"index":1,"utterance":"a | b <i>x</i> `c`\nd\u001be","possiblyTruncated":false,"moved":false}' \
  '{"type":"end","schemaVersion":1,"reason":"stayed","steps":1}' > "$FAKE/texts.jsonl"

jq -c 'def el: {type: "button", label: ., identifier: "", frame: {x: 0, y: 0, width: 9, height: 9}};
  if .type == "end" then .reason = "stayed" | .notReached = {before: [], after: [("Pay | now", "\uf5f6") | el]} else . end' \
  examples/settings/lines.jsonl > "$FAKE/missed.jsonl"
printf '%s\n' '{"type":"start","schemaVersion":1,"platform":"android"}' \
  '{"type":"end","schemaVersion":1,"reason":"stayed","steps":0,"notReached":{"before":[],"after":[],"between":[{"label":"Milk"}]}}' \
  > "$FAKE/android.jsonl"

failed=0
check() { # prints how the command just before it went
  if (($? == 0)); then
    echo "ok    $1"
  else
    echo "FAIL  $1"
    sed 's/^/      stderr: /' "$work/err"
    failed=1
  fi
}

act() { # runs the action's script in a new workspace, with inputs as NAME=value
  rm -rf "$work/ws" && mkdir "$work/ws" && : > "$FAKE/calls" && : > "$work/summary.md" && : > "$work/output"
  (cd "$work/ws" && env INPUT_UDID=AAAAAAAA-0000-0000-0000-00000000000A INPUT_BUNDLE_ID=com.apple.Preferences \
    INPUT_MAX_MOVES=12 INPUT_PAUSE=0 INPUT_PICTURES=false INPUT_BASELINE= INPUT_FAIL_ON_CHANGE=true INPUT_WORDS_ONLY=false \
    INPUT_FOLDER=walk TALKOVER_ACTION_WAIT=0 GITHUB_STEP_SUMMARY="$work/summary.md" GITHUB_OUTPUT="$work/output" "$@" \
    bash "$work/checkout/lib/action.sh" > "$work/out" 2> "$work/err")
}
walks() { [[ $(grep -c ^walk "$FAKE/calls") == "$1" ]]; }
outputs() { [[ $(cat "$work/output") == "$(printf '%s\n' "$@")" ]]; }
summary() { grep -q -x -F -- "$1" "$work/summary.md"; }

act && walks 1 && outputs lines=walk/lines.jsonl result= && summary "The walk ended: limit, after 13 steps." &&
  summary "| Stop | VoiceOver said |" &&
  summary "| 13 | <code>Passcode Button</code> |" && [[ $(grep -c '^| [0-9]' "$work/summary.md") == 13 ]] &&
  cmp -s "$work/ws/walk/lines.jsonl" "$FAKE/settings.jsonl" && [[ -f $work/ws/walk/xcodebuild.log ]]
check "a walk that ends at its limit, no baseline: 13 stops in the summary, the lines and the log kept, exit 0"

FAKE_WALKS="error.jsonl settings.jsonl" act INPUT_PICTURES=true && walks 2 && outputs lines=walk/lines-2.jsonl result= &&
  grep -q -- "--pictures walk/pictures-2$" "$FAKE/calls" && [[ -s $work/ws/walk/lines.jsonl ]] &&
  summary "The first walk ended in an error: Failed to send moveBackward command. One more walk, after 0 seconds:"
check "a walk that ends in an error: one more walk, into files ending in -2, and that one counts"

FAKE_WALKS="error.jsonl error.jsonl" act
[[ $? == 1 ]] && walks 2 && outputs lines=walk/lines-2.jsonl result=error && summary "The walk failed. What it said:" &&
  grep -q "a line of the app" "$work/summary.md"
check "two walks that end in an error: exit 1, result error, what the second said in the summary"

act INPUT_BASELINE="$FAKE/settings.jsonl" && outputs lines=walk/lines.jsonl added=0 removed=0 changed=0 unchanged=13 result=same &&
  grep -q ': \*\*same\*\*, 0 added, 0 removed, 0 changed, 13 the same\.$' "$work/summary.md" &&
  ! grep -q '^| Change' "$work/summary.md"
check "the same as the baseline: result same, the counts, no table of changes, exit 0"

act INPUT_BASELINE="$work/without-5.jsonl"
[[ $? == 1 ]] && outputs lines=walk/lines.jsonl added=1 removed=0 changed=1 unchanged=11 result=different &&
  summary "| changed | 3: <code>General Button</code> (moved: null) | 3: <code>General Button</code> (moved: true) |" &&
  summary "| added |  | 5: <code>Action Button Button</code> |"
check "different from the baseline, fail-on-change true: the added stop and the changed moved in the table, exit 1"
act INPUT_BASELINE="$work/without-5.jsonl" INPUT_FAIL_ON_CHANGE=false && grep -q result=different "$work/output"
check "the same with fail-on-change false: result different, exit 0"

act INPUT_BASELINE="$work/without-5.jsonl" INPUT_WORDS_ONLY=true
outputs lines=walk/lines.jsonl added=1 removed=0 changed=0 unchanged=12 result=different
check "the same with words-only true: the changed moved does not count"

jq -c 'if .type == "start" then .runner = "0.15.1" else . end' "$work/without-5.jsonl" > "$work/old.jsonl"
jq -c 'if .type == "start" then .runner = "0.16.0" else . end' examples/settings/lines.jsonl > "$FAKE/new.jsonl"
FAKE_WALKS=new.jsonl act INPUT_BASELINE="$work/old.jsonl" INPUT_FAIL_ON_CHANGE=false &&
  grep -q 'old&#46;jsonl was saved with TalkOver 0&#46;15&#46;1' "$work/summary.md" && summary "| Change | Before | After |"
check "a baseline of an older TalkOver: the summary says it, next to the differences"

act INPUT_BASELINE=walks/missing.jsonl
[[ $? == 1 && ! -s $FAKE/calls ]] && outputs result=error && summary "The baseline cannot be read&#58; walks&#47;missing&#46;jsonl"
check "a baseline that is not there: exit 1 before doctor and the walk"
act INPUT_FAIL_ON_CHANGE=yes
[[ $? == 1 && ! -s $FAKE/calls ]] && outputs result=error
check "fail-on-change yes: refused, exit 1"
FAKE_DOCTOR=fails act
[[ $? == 1 ]] && walks 0 && outputs result=error && summary "- **xcode**: Xcode 27&#46;1 Select Xcode 27&#46;2&#46;"
check "doctor fails: its fix in the summary, no walk, exit 1"

FAKE_WALKS=texts.jsonl act && summary '| 1 | <code>a &#124; b &#60;i&#62;x&#60;&#47;i&#62; &#96;c&#96;<br>d e</code> |' &&
  grep -q '^::error::' "$work/out" && awk '/^::stop-commands::/ { end = "::" substr($0, 18) "::"; next }
    $0 == end { end = ""; next } /^::error::/ && end == "" { bad = 1 } END { exit bad }' "$work/out"
check "an app text with |, <, a backtick, a newline and ESC: one table row with nothing as markup; no workflow command in the log"

FAKE_WALKS=missed.jsonl act INPUT_BASELINE="$FAKE/settings.jsonl" &&
  summary "**VoiceOver was not on 2 elements that the tree of the app has.** Below the last stop: <code>Pay &#124; now</code>, <code>&#40;icon U&#43;F5F6&#41;</code>. Walk again, unless your app hides them on purpose."
check "a walk that missed elements: the summary names them, also when the words are the same as the baseline, exit 0"

FAKE_WALKS=android.jsonl act INPUT_UDID=emulator-5554 && summary "| Stop | TalkBack said |" &&
  summary "**TalkBack was not on 1 element that the tree of the app has.** Between or beside the stops: <code>Milk</code>. Walk again, unless your app hides them on purpose."
check "a walk on Android: the summary says TalkBack, also for an element between the stops"

[[ $(grep -o 'INPUT_[A-Z][A-Z_]*' action.yml | sort -u) == "$(grep -o 'INPUT_[A-Z][A-Z_]*' lib/action.sh | sort -u)" ]]
check "action.yml gives the script every INPUT_ variable that it reads"

exit $failed
