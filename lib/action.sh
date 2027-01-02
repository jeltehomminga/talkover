#!/bin/bash
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# The steps of action.yml, with its inputs in INPUT_* variables: doctor, a walk, one more walk after a minute
# when the first ends in an error, and talkover diff when a baseline is given. Writes a job summary, the
# outputs and the files of the walk into the folder. Exits 1 when an input is wrong, when doctor, the walk or
# the comparison fails, and when the walk differs from the baseline and fail-on-change is true.
set -u

talkover="$(cd "$(dirname "$0")/.." && pwd)/bin/talkover"
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
output=${GITHUB_OUTPUT:-/dev/null}
out=$INPUT_FOLDER
wait=${TALKOVER_ACTION_WAIT:-60} # seconds before the second walk; the tests set 0

# The app's texts become markdown in which nothing is markup: every ASCII punctuation mark as a character
# reference, also a | that would end a table cell, and a line break as <br>. In <code>, GitHub makes no emoji,
# mention or issue link of it. A character of an icon font shows as nothing, so it is written out, as in a walk's list.
defs='
def hex: [recurse(if . > 15 then . / 16 | floor else empty end) % 16 | "0123456789ABCDEF"[.:. + 1]] | reverse | add;
def md: tostring | gsub("(?<icon>\\p{Co})"; "(icon U+\(.icon | explode[0] | hex))")
  | gsub("(?<c>[!-/:-@\\[-`{-~])"; "&#\(.c | explode[0]);") | gsub("\r\n|\r|\n"; "<br>")
  | gsub("[[:cntrl:]]"; " ");
def where: if .type == "stay" then "stay" else .index | md end;
def said: if .utterance == null then "*nothing*"
  else "<code>\(.utterance | md)</code>" + (if .possiblyTruncated == true then " *(may be cut off)*" else "" end) end;
def cell($stop; $other): if $stop == null then ""
  else ($stop | where) + ": " + ($stop | said)
    + (if $other != null and $stop.moved != $other.moved then " (moved: \($stop.moved | md))" else "" end) end;'
md() { jq -nr --arg s "$1" "$defs"' $s | md'; }
note() { printf '%s\n' "$1" >> "$summary"; }

finish() { # the result and the exit code
  echo "result=$1" >> "$output"
  exit "$2"
}

fail() {
  echo "${1//$'\n'/ }" >&2 # an input with a newline would start a workflow command
  note "$(md "$1")"
  finish error 1
}

# Into the job log. A line of the app's text that starts with :: would otherwise be read as a workflow command.
show() {
  local token
  token=$(uuidgen)
  echo "::stop-commands::$token"
  cat "$@"
  echo "::$token::"
}

note "### TalkOver: $(md "$INPUT_BUNDLE_ID")"
note ""
[[ $INPUT_FAIL_ON_CHANGE == true || $INPUT_FAIL_ON_CHANGE == false ]] ||
  fail "fail-on-change has to be true or false, not $INPUT_FAIL_ON_CHANGE."
[[ $INPUT_PICTURES == true || $INPUT_PICTURES == false ]] || fail "pictures has to be true or false, not $INPUT_PICTURES."
[[ $INPUT_WORDS_ONLY == true || $INPUT_WORDS_ONLY == false ]] ||
  fail "words-only has to be true or false, not $INPUT_WORDS_ONLY."
[[ -n $out && $out != *$'\n'* ]] || fail "folder has to be a path on one line."
# Before the walk, so that a wrong path costs no minutes.
[[ -z $INPUT_BASELINE || (-f $INPUT_BASELINE && -r $INPUT_BASELINE) ]] || fail "The baseline cannot be read: $INPUT_BASELINE"
mkdir -p -- "$out" || fail "The folder cannot be made: $out"

"$talkover" doctor --udid "$INPUT_UDID" > "$out/doctor.jsonl" 2> "$out/doctor.log"
if (($?)); then
  show "$out/doctor.jsonl" "$out/doctor.log"
  note "doctor found what keeps this runner from a walk:"
  note ""
  failed=$(jq -r "$defs"'select(.type == "check" and .ok == false) | "- **\(.name | md)**: \(.detail | md) \(.fix // "" | md)"' \
    "$out/doctor.jsonl")
  note "${failed:-$(md "$(cat "$out/doctor.log")")}" # doctor that refused its options has no check line
  finish error 1
fi

walk() { # $1 ends the names of this walk's files
  lines=$out/lines$1.jsonl runlog=$out/run$1.log
  local pictures=()
  [[ $INPUT_PICTURES == true ]] && pictures=(--pictures "$out/pictures$1")
  "$talkover" walk --udid "$INPUT_UDID" --bundle-id "$INPUT_BUNDLE_ID" --max-moves "$INPUT_MAX_MOVES" \
    --pause "$INPUT_PAUSE" ${pictures[@]+"${pictures[@]}"} > "$lines" 2> "$runlog"
  code=$?
  show "$lines" "$runlog"
  local log
  log=$(sed -n 's/^Output of xcodebuild: //p' "$runlog")
  [[ -n $log && -f $log ]] && cp "$log" "$out/xcodebuild$1.log"
  end=$(tail -n 1 "$lines" | jq -c 'select(.type == "end")' 2> /dev/null)
}

walk ""
# On a new simulator VoiceOver can take longer to load than a walk waits for it.
if [[ $(jq -r .reason <<< "$end" 2> /dev/null) == error ]]; then
  echo "The walk ended in an error: one more walk in $wait seconds." >&2
  note "The first walk ended in an error: $(jq -r "$defs"'.message | md' <<< "$end"). One more walk, after $wait seconds:"
  note ""
  sleep "$wait"
  walk -2
fi
echo "lines=$lines" >> "$output"

reader=$(jq -r 'select(.type == "start") | if .platform == "android" then "TalkBack" else "VoiceOver" end' "$lines" 2> /dev/null)
[[ -n $end ]] && jq -r --arg reader "$reader" "$defs"'
  def names: map("<code>\(.label | md)</code>") | join(", ");
  "The walk ended: \(.reason | md), after \(.steps | md) steps." + if .message then " " + (.message | md) else "" end,
  (.notReached // empty | {before, between, after} | map_values(. // [])
    | (.before + .between + .after | length) as $count | "",
    "**\($reader) was not on \($count) element\(if $count == 1 then "" else "s" end) that the tree of the app has.**"
      + if .before != [] then " Above the first stop: \(.before | names)." else "" end
      + if .between != [] then " Between or beside the stops: \(.between | names)." else "" end
      + if .after != [] then " Below the last stop: \(.after | names)." else "" end
      + " Walk again, unless your app hides them on purpose.")' <<< "$end" >> "$summary"
if ((code)); then
  note ""
  note "The walk failed. What it said:"
  note ""
  note "$(md "$(cat "$runlog")")"
  finish error 1
fi
note ""
note "| Stop | $reader said |"
note "|---|---|"
jq -r "$defs"'select(.type == "step" or .type == "stay") | "| \(where) | \(said) |"' "$lines" >> "$summary"

[[ -n $INPUT_BASELINE ]] || finish "" 0
words=()
[[ $INPUT_WORDS_ONLY == true ]] && words=(--words)
"$talkover" diff ${words[@]+"${words[@]}"} "$INPUT_BASELINE" "$lines" > "$out/diff.jsonl" 2> "$out/diff.log"
code=$?
show "$out/diff.jsonl" "$out/diff.log"
note ""
if ((code > 1)); then
  note "talkover diff could not compare the walk with $(md "$INPUT_BASELINE"): $(md "$(cat "$out/diff.log")")"
  finish error 1
fi
counts=$(tail -n 1 "$out/diff.jsonl")
jq -r '"added=\(.added)", "removed=\(.removed)", "changed=\(.changed)", "unchanged=\(.unchanged)"' <<< "$counts" >> "$output"
note "Compared with $(md "$INPUT_BASELINE"): $(jq -r \
  '"**\(.type)**, \(.added) added, \(.removed) removed, \(.changed) changed, \(.unchanged) the same."' <<< "$counts")"
((code == 0)) && finish same 0
note ""
# A walk that an older TalkOver saved can differ although the app did not change: diff says so.
[[ -s $out/diff.log ]] && note "$(md "$(cat "$out/diff.log")")" && note ""
note "| Change | Before | After |"
note "|---|---|---|"
jq -r "$defs"'select(.before or .after) | "| \(.type) | \(cell(.before; .after)) | \(cell(.after; .before)) |"' \
  "$out/diff.jsonl" >> "$summary"
[[ $INPUT_FAIL_ON_CHANGE == true ]] && finish different 1
finish different 0
