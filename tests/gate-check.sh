#!/usr/bin/env bash
# Tests for the gate check report (base/reports/gateCheck) and the gate
# predicates (base/calculations/gate).
#
# Run from the project root:
#
#     tests/gate-check.sh
#
# Set CYBERISMO to the command to use, if it is not "cyberismo". The report
# needs a Cyberismo version that supports exit codes in reports.
#
# Base has no gates, so the test copies the project to a temporary folder
# and adds a calculation with fixture facts: gates of the gate type
# base_gate_test, with assessments, policy checks, notifications, and an
# override. The test runs the report for each instance name, and checks the
# exit code and the output. It checks that the JUnit output is valid XML,
# with xmllint when it is installed.
#
# The test passes when it prints "PASS" and exits with 0.

set -uo pipefail

CYBERISMO="${CYBERISMO:-cyberismo}"
ROOT="$(pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
failed=0

fail() {
  echo "FAIL: $1"
  failed=1
}

PROJECT="$WORK/project"
mkdir -p "$PROJECT"
cp -R "$ROOT/.cards" "$ROOT/cardRoot" "$PROJECT/"
FIXTURE="$PROJECT/.cards/local/calculations"
cat >"$FIXTURE/gateCheckFixture.json" <<'JSON'
{
    "name": "base/calculations/gateCheckFixture",
    "displayName": "Gate check fixture",
    "description": "Fixture facts of tests/gate-check.sh"
}
JSON
mkdir -p "$FIXTURE/gateCheckFixture"
cat >"$FIXTURE/gateCheckFixture/calculation.lp" <<'LP'
% The display name of the gate type, for the test suite.
base_gateType("base_gate_test", "Test <check>").

% A gate type without a display name.
base_gate("gate-unnamed", "base_gate_unnamed", "1.0.0").
field("gate-unnamed", "title", "Release 10.0.0").
field("gate-unnamed", "base/fieldTypes/assessment", "ok").

% A gate that passes. Its scope has a card that is OK, a card that is not
% needed, and a card with a passing policy check and a notification. A
% title has XML special characters.
base_gate("gate-pass", "base_gate_test", "1.0.0").
field("gate-pass", "title", "Release 1.0.0").
field("gate-pass", "base/fieldTypes/assessment", "ok").
field("gate-pass", "base/fieldTypes/assessmentExplanation", "Ready").
base_gateScope("gate-pass", "card-ok").
field("card-ok", "title", "Review <A> & \"B\"").
field("card-ok", "base/fieldTypes/assessment", "ok").
base_gateScope("gate-pass", "card-na").
field("card-na", "title", "Not needed").
field("card-na", "base/fieldTypes/assessment", "notApplicable").
field("card-na", "base/fieldTypes/assessmentExplanation", "Out of scope").
base_gateScope("gate-pass", "card-check").
field("card-check", "title", "Checked").
policyCheckSuccess("card-check", "Test", "Has an owner").
notification("card-check", "Test", "Deferred issue", "Fix it in 1.1 & later").
% The gate has a policy check and a notification of its own, and is in its
% own scope: it still has one assessment case. A card without a title shows
% its key.
policyCheckSuccess("gate-pass", "Test", "Has a version").
notification("gate-pass", "Test", "Release notes", "Write them").
base_gateScope("gate-pass", "gate-pass").
base_gateScope("gate-pass", "card-untitled").
field("card-untitled", "base/fieldTypes/assessment", "ok").

% The target of the passing gate: cards that are not in order do not block
% it. A card that is OK, and the gate itself, are not shown. A card that is
% in the scope of the failing gate is not shown in its target.
base_gateTarget("gate-pass", "target-open").
field("target-open", "title", "Target <open>").
field("target-open", "base/fieldTypes/assessment", "notOk").
field("target-open", "base/fieldTypes/assessmentExplanation", "Evidence missing").
base_gateTarget("gate-pass", "target-none").
field("target-none", "title", "Target without assessment").
base_gateTarget("gate-pass", "target-ok").
field("target-ok", "title", "Target done").
field("target-ok", "base/fieldTypes/assessment", "ok").
base_gateTarget("gate-fail", "card-open").
base_gateTarget("gate-fail", "gate-fail").
base_gateTarget("gate-pass", "target-na").
field("target-na", "title", "Target not needed").
field("target-na", "base/fieldTypes/assessment", "notApplicable").
base_gateTarget("gate-pass", "gate-pass").

% A gate that fails, with a scope card that is open and a failing policy
% check.
base_gate("gate-fail", "base_gate_test", "2.0.0").
field("gate-fail", "title", "Release 2.0.0").
field("gate-fail", "base/fieldTypes/assessment", "notOk").
field("gate-fail", "base/fieldTypes/assessmentExplanation", "The review is open").
base_gateScope("gate-fail", "card-open").
field("card-open", "title", "Open review").
field("card-open", "base/fieldTypes/assessment", "open").
base_gateScope("gate-fail", "card-broken").
field("card-broken", "title", "Broken").
policyCheckFailure("card-broken", "Test", "Has an owner", "The owner is missing").
% A second failure with the same card, category, and title keeps its message.
policyCheckFailure("card-broken", "Test", "Has an owner", "The deputy is missing").
% A failing policy check of the gate card.
policyCheckFailure("gate-fail", "Test", "Has a version", "The version is missing").

% A gate with an explained override: the waiver.
base_gate("gate-override", "base_gate_test", "3.0.0").
field("gate-override", "title", "Release 3.0.0").
fieldOverride("gate-override", "base/fieldTypes/assessment", "ok").
fieldCalculated("gate-override", "base/fieldTypes/assessment", "notOk").
fieldOverride("gate-override", "base/fieldTypes/assessmentExplanation", "Accepted by the product owner").
field("gate-override", "base/fieldTypes/assessmentExplanation", "Accepted by the product owner").

% A gate with an override that has no explanation fails.
base_gate("gate-unexplained", "base_gate_test", "7.0.0").
field("gate-unexplained", "title", "Release 7.0.0").
field("gate-unexplained", "base/fieldTypes/assessment", "ok").
fieldOverride("gate-unexplained", "base/fieldTypes/assessment", "ok").
fieldCalculated("gate-unexplained", "base/fieldTypes/assessment", "notOk").
field("gate-unexplained", "base/fieldTypes/assessmentExplanation", "Calculated text").

% Two gates with the same instance name.
base_gate("gate-a", "base_gate_test", "4.0.0").
base_gate("gate-b", "base_gate_test", "4.0.0").

% A gate without an assessment fails.
base_gate("gate-none", "base_gate_test", "5.0.0").
field("gate-none", "title", "Release 5.0.0").

% A gate that is not needed fails: only OK passes a gate.
base_gate("gate-na", "base_gate_test", "8.0.0").
field("gate-na", "title", "Release 8.0.0").
field("gate-na", "base/fieldTypes/assessment", "notApplicable").

% A passing and a failing policy check with the same card, category, and
% title are two test cases.
base_gate("gate-mixed", "base_gate_test", "9.0.0").
field("gate-mixed", "title", "Release 9.0.0").
field("gate-mixed", "base/fieldTypes/assessment", "ok").
base_gateScope("gate-mixed", "card-mixed").
field("card-mixed", "title", "Mixed").
policyCheckSuccess("card-mixed", "Test", "Has an owner").
policyCheckFailure("card-mixed", "Test", "Has an owner", "The deputy is missing").

% A gate with two instance names.
base_gate("gate-pass", "base_gate_test", "1.0").

% An instance name with a slash.
base_gate("gate-slash", "base_gate_test", "release/6.0.0").
field("gate-slash", "title", "Release 6.0.0").
field("gate-slash", "base/fieldTypes/assessment", "ok").
% A gate with a target and no notifications.
base_gateTarget("gate-slash", "target-open").
LP

# run <instance> <format> [gate]: runs the report into $OUT and sets $code.
run() {
  OUT="$WORK/out-$(printf '%s' "$1" | tr -c 'A-Za-z0-9.' '_')-$2.txt"
  (cd "$PROJECT" && "$CYBERISMO" report base/reports/gateCheck \
    --param "gate=${3:-base_gate_test}" --param "instance=$1" \
    --param "format=$2" "$OUT" >"$WORK/log.txt" 2>&1)
  code=$?
}

expect_code() {
  [ "$code" -eq "$2" ] || fail "$1: exit code $code, expected $2 ($(tr '\n' ' ' <"$WORK/log.txt"))"
}

expect_text() {
  grep -qF -- "$2" "$OUT" || fail "$1: the output has no \"$2\""
}

# expect_count <name> <text> <count>: the output has the text on <count> lines.
expect_count() {
  local n
  n=$(grep -cF -- "$2" "$OUT")
  [ "$n" -eq "$3" ] || fail "$1: \"$2\" is on $n lines, expected $3"
}

# expect_before <name> <first> <second>: the first text comes before the second.
expect_before() {
  local a b
  a=$(grep -nF -- "$2" "$OUT" | head -1 | cut -d: -f1)
  b=$(grep -nF -- "$3" "$OUT" | head -1 | cut -d: -f1)
  [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || fail "$1: \"$2\" does not come before \"$3\""
}

valid_xml() {
  head -1 "$OUT" | grep -qF '<?xml' || fail "$1: the output does not start with the XML declaration"
  if command -v xmllint >/dev/null 2>&1; then
    xmllint --noout "$OUT" 2>"$WORK/xml.txt" || fail "$1: invalid XML: $(cat "$WORK/xml.txt")"
  fi
}

run 1.0.0 junit
expect_code "passing gate" 0
valid_xml "passing gate"
expect_text "passing gate" 'tests="6" failures="0" errors="0" skipped="1"'
expect_count "passing gate" '<testcase classname="gate-pass" name="Release 1.0.0">' 1
expect_text "passing gate" '<testcase classname="gate-pass" name="Test: Has a version">'
expect_text "passing gate" '<testcase classname="card-untitled" name="card-untitled">'
expect_text "passing gate" '<skipped message="Assessment: Not needed. Out of scope"/>'
expect_text "passing gate" 'Release notes. Write them'
expect_before "passing gate" 'name="Release 1.0.0">' 'name="Test: Has a version">'
expect_before "passing gate" 'name="Test: Has a version">' 'classname="card-check"'
expect_text "passing gate" 'name="Review &lt;A&gt; &amp; &quot;B&quot;"'
expect_text "passing gate" '<testcase classname="card-check" name="Test: Has an owner">'
expect_text "passing gate" 'Deferred issue. Fix it in 1.1 &amp; later'
expect_text "passing gate" '<system-out>Assessment: OK. Ready</system-out>'
expect_text "passing gate" '<system-out>Assessment: OK.</system-out>'

expect_text "passing gate" '<testsuites name="Test &lt;check&gt;: Release 1.0.0">'
expect_text "passing gate" 'Toward the target, not blocking yet:'
expect_text "passing gate" '- Target &lt;open&gt; (target-open): Assessment: Needs attention. Evidence missing'
expect_text "passing gate" '- Target without assessment (target-none): No assessment.'
expect_count "passing gate" 'target-ok' 0
expect_count "passing gate" 'target-na' 0
expect_count "passing gate" '<system-out>Toward the target' 1
expect_before "passing gate" 'Toward the target' 'Items to track:'
expect_text "passing gate" '<testsuite name="Test &lt;check&gt;: Release 1.0.0" tests='

run 1.0 junit
expect_code "second instance name" 0

run 1.0.0 markdown
expect_code "passing gate, Markdown" 0
expect_text "passing gate, Markdown" '**Passed.** Gate: Release 1.0.0 (gate-pass). Assessment: OK.'
expect_text "passing gate, Markdown" '## Test <check>: Release 1.0.0'
expect_text "passing gate, Markdown" '### Toward the target'
expect_text "passing gate, Markdown" '- Target <open> (target-open): Assessment: Needs attention. Evidence missing'
expect_count "passing gate, Markdown" '(gate-pass): Assessment' 1
expect_text "passing gate, Markdown" '- Checked (card-check): Test: Deferred issue. Fix it in 1.1 & later'
expect_text "passing gate, Markdown" '- Not needed (card-na): Assessment: Not needed. Out of scope'
expect_text "passing gate, Markdown" '### Passed'
expect_text "passing gate, Markdown" '- Release 1.0.0 (gate-pass): Assessment: OK. Ready'
expect_text "passing gate, Markdown" '- Test: Has an owner (card-check)'

run 2.0.0 junit
expect_code "failing gate" 10
valid_xml "failing gate"
expect_text "failing gate" 'tests="4" failures="4"'
expect_text "failing gate" '<testcase classname="gate-fail" name="Test: Has a version">'
expect_text "failing gate" '<failure message="The version is missing">'
expect_text "failing gate" '<failure message="Assessment: Needs attention. The review is open">'
expect_text "failing gate" '<failure message="The deputy is missing The owner is missing">'

run 2.0.0 markdown
expect_code "failing gate, Markdown" 10
expect_count "failing gate, Markdown" 'Toward the target' 0
expect_count "failing gate, Markdown" '(card-open)' 1
expect_text "failing gate, Markdown" '**Failed.** Gate: Release 2.0.0 (gate-fail). Assessment: Needs attention.'
expect_text "failing gate, Markdown" '- Open review (card-open): Assessment: Open.'

run 3.0.0 junit
expect_code "overridden gate" 0
valid_xml "overridden gate"
expect_text "overridden gate" 'The assessment of the gate is overridden. The calculated assessment is Needs attention.'
expect_text "overridden gate" '<system-out>The assessment of the gate is overridden. The calculated assessment is Needs attention. Assessment: OK. Accepted by the product owner</system-out>'

run 3.0.0 markdown
expect_text "overridden gate, Markdown" 'Explanation: Accepted by the product owner'

run 7.0.0 junit
expect_code "override without an explanation" 10
valid_xml "override without an explanation"
expect_text "override without an explanation" '<testcase classname="gate-unexplained" name="Override explained">'
expect_text "override without an explanation" '<failure message="The assessment of the gate is overridden without an explanation.'

run 7.0.0 markdown
expect_code "override without an explanation, Markdown" 10
expect_text "override without an explanation, Markdown" '**Failed.** Gate: Release 7.0.0 (gate-unexplained).'
expect_text "override without an explanation, Markdown" 'The override has no explanation, so the check fails.'

run 4.0.0 junit
expect_code "two gates" 12
valid_xml "two gates"
expect_text "two gates" 'There are 2 gates of the type base_gate_test with the instance name 4.0.0.'
expect_text "two gates" '<testsuite name="Test &lt;check&gt;: 4.0.0" tests="1"'

run 9.9.9 junit
expect_code "no gate" 11
valid_xml "no gate"
expect_text "no gate" 'There is no gate of the type base_gate_test'
expect_text "no gate" '<testsuites name="Test &lt;check&gt;: 9.9.9">'

run 9.9.9 markdown
expect_text "no gate, Markdown" '## Test <check>: 9.9.9'

run 1.0.0 junit base_gate_unnamed
expect_code "gate type without a display name" 0
expect_text "gate type without a display name" '<testsuite name="base_gate_unnamed: Release 10.0.0" tests='

run 5.0.0 junit
expect_code "gate without an assessment" 10
valid_xml "gate without an assessment"
expect_text "gate without an assessment" 'tests="1" failures="1"'
expect_text "gate without an assessment" '<failure message="The gate has no assessment.">'

run 8.0.0 junit
expect_code "gate that is not needed" 10
expect_text "gate that is not needed" 'tests="1" failures="1" errors="0" skipped="0"'
expect_text "gate that is not needed" '<failure message="Assessment: Not needed.">'

run 9.0.0 markdown
expect_code "passing and failing check with one title" 0
expect_text "passing and failing check with one title" 'Tests: 3. Failed: 1. Passed: 2. Skipped: 0.'

run release/6.0.0 junit
expect_code "an instance name with a slash" 0
valid_xml "a target without notifications"
expect_text "a target without notifications" '<system-out>Toward the target, not blocking yet:'
expect_count "a target without notifications" 'Items to track' 0

run 1.0.0 junit 'base/gate'
expect_code "a gate type with a slash" 1

# The query escapes the instance name, so quotes cannot add logic.
run 'x"). base_gate("gate-pass", "base_gate_test", "x' junit
expect_code "an instance name with quotes" 11

run "$(printf 'a\tb')" junit
expect_code "an instance name with a control character" 1

if [ "$failed" -eq 0 ]; then
  echo "PASS"
else
  exit 1
fi
