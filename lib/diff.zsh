#!/bin/zsh -f
# SPDX-FileCopyrightText: 2026 The TalkOver contributors
# SPDX-License-Identifier: Apache-2.0
# talkover diff: compares the stops of two walks and prints JSON lines, as docs/src/content/docs/json-output.md
# describes them. Only zsh and jq, and nothing of iOS, so that it runs on any machine and for any walk.

usage="Usage: talkover diff [--ring] [--words] <before.jsonl> <after.jsonl>
talkover diff --help gives an example and the exit codes."
help="Usage: talkover diff [--ring] [--words] <before.jsonl> <after.jsonl>

Compares the step and stay lines of two walks: utterance, possiblyTruncated and moved. The stops are lined up
by their texts, so one stop more or less shows as one added or removed line. seconds, picture and ring change
from walk to walk and are left out; --ring compares the ring too, with a tolerance of 2 points. --words leaves
out moved, which can differ after a scroll.

Example, with the lines of a known-good walk kept in the app's repo:
  talkover diff walks/known-good.jsonl walk.jsonl

It prints only JSON lines on stdout: one per stop that was added, removed or changed, then same or different
with the counts: https://jeltehomminga.github.io/talkover/json-output/
Exit codes:
  0  the same
  1  different
  2  a file that cannot be read or holds no walk, lines that cannot be written, or a wrong option"

fail() {
  print -r -- "$1" >&2
  exit 2
}

ring=false words=false
files=()
for arg; do
  case $arg in
    help | --help | -h) print -r -- "$help"; exit 0 ;;
    --ring) ring=true ;;
    --words) words=true ;;
    -?*) fail "Unknown option: $arg"$'\n'"$usage" ;;
    *) files+=("$arg") ;;
  esac
done
(($#files == 2)) || fail "$usage"

# The step and stay lines of a walk as one array, each with its line number and only the fields compared.
stops='
(["type", "index", "utterance", "possiblyTruncated", "moved"] + if $ring then ["ring"] else [] end) as $keys
| [inputs
    | if type != "object" or (.type | IN("start", "step", "stay", "heard", "end") | not) then
        error("line \(input_line_number) is not a line of a walk")
      elif .type | IN("start", "heard", "end") then empty # heard lines come by the clock, and not by the walk
      elif has("utterance") | not then error("line \(input_line_number) has no utterance")
      else {line: input_line_number} + with_entries(select(.key | IN($keys[]))) end]
| if length == 0 then error("it has no step or stay line") else . end'

walks=() texts=()
for file in "${files[@]}"; do
  [[ -r $file && ! -d $file ]] || fail "$file cannot be read."
  # Once, because a file can be a pipe. print ends the last line, which makes its number right.
  text=$(cat -- "$file") || fail "$file cannot be read."
  texts+=("$text")
  walk=$(print -r -- "$text" | jq -c -n --argjson ring $ring "$stops" 2>&1) ||
    fail "$file holds no walk: ${walk#jq: error \(at *\): }"
  walks+=("$walk")
done

compare='
def near($p; $q):
  if $p == null or $q == null then $p == $q
  else all("x", "y", "width", "height"; ($p[.] - $q[.]) * 100 | round | fabs <= 200) end;
def same($x; $y):
  $x.utterance == $y.utterance and $x.possiblyTruncated == $y.possiblyTruncated
  and ($words or $x.moved == $y.moved) and (($ring | not) or near($x.ring; $y.ring));
input as $a | input as $b | ($a | length) as $n | ($b | length) as $m
# .[i][j]: the length of the longest common subsequence of the texts of $a[i:] and $b[j:].
| (reduce range($n - 1; -1; -1) as $i ([range($n + 1) | [range($m + 1) | 0]];
    reduce range($m - 1; -1; -1) as $j (.;
      .[$i][$j] = if $a[$i].utterance == $b[$j].utterance then .[$i + 1][$j + 1] + 1
        else [.[$i + 1][$j], .[$i][$j + 1]] | max end))) as $t
# The stops in walk order: [i, j] for the same text, [i, null] only before, [null, j] only after.
| [{i: 0, j: 0}
    | recurse(
        if .i == $n and .j == $m then empty
        elif .i < $n and .j < $m and $a[.i].utterance == $b[.j].utterance then {i: (.i + 1), j: (.j + 1), pair: [.i, .j]}
        elif .j == $m or (.i < $n and $t[.i + 1][.j] >= $t[.i][.j + 1]) then {i: (.i + 1), j, pair: [.i, null]}
        else {i, j: (.j + 1), pair: [null, .j]} end)
    | .pair // empty] as $pairs
# Between two stops with the same text, the stops only before and only after pair up as changed, in order.
| def flush:
    ([(.gone | length), (.new | length)] | min) as $k
    | .lines += [range($k) as $x | {type: "changed", before: $a[.gone[$x]], after: $b[.new[$x]]}]
      + [.gone[$k:][] | {type: "removed", before: $a[.]}]
      + [.new[$k:][] | {type: "added", after: $b[.]}]
    | .gone = [] | .new = [];
  reduce $pairs[] as [$i, $j] ({lines: [], gone: [], new: [], unchanged: 0};
    if $i == null then .new += [$j]
    elif $j == null then .gone += [$i]
    else flush | if same($a[$i]; $b[$j]) then .unchanged += 1
      else .lines += [{type: "changed", before: $a[$i], after: $b[$j]}] end end)
| flush
| [.lines[].type] as $types | .unchanged as $unchanged
| def count($type): $types | map(select(. == $type)) | length;
  (.lines[] | {type, schemaVersion: 1} + .),
  ({added: count("added"), removed: count("removed"), changed: count("changed")}
    | {type: (if add == 0 then "same" else "different" end), schemaVersion: 1} + . + {unchanged: $unchanged})'

out=$(print -r -- ${(F)walks} | jq -c -n --argjson ring $ring --argjson words $words "$compare") ||
  fail "jq could not compare the two walks."
# Node's readline ends a line at these two characters, which jq writes as they are.
out=${${out//$'\xe2\x80\xa8'/\\u2028}//$'\xe2\x80\xa9'/\\u2029}
print -r -- "$out" || fail "The lines could not be written."
[[ ${out##*$'\n'} == '{"type":"same",'* ]] && exit 0

# Up to 0.15.1 a walk on iOS cut long texts off, so a walk that it saved differs although the app did not change.
cut_off=()
for text in "${texts[@]}"; do
  cut_off+=("$(jq -n -r 'first(inputs | select(.type == "start" and .platform != "android" and (.runner | type) == "string")
    | .runner | select(test("^[0-9]+([.][0-9]+)+")) | if (split(".") | map(tonumber? // 0)) < [0, 16] then . else "no" end) // ""' <<< "$text" 2> /dev/null)")
done
for i in 1 2; do
  [[ $cut_off[i] == [0-9]* && $cut_off[3-i] == no ]] &&
    print -r -- "$files[i] was saved with TalkOver $cut_off[i], which cut long texts off at 64 characters. Look at the differences once, and save the walk again." >&2
done
exit 1
