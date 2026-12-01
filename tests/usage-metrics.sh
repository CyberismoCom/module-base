#!/usr/bin/env bash
# Test for the usage metrics report (base/reports/usageMetrics).
#
# Run from the project root:
#
#     tests/usage-metrics.sh
#
# The test runs the report on the fixture "Usage metrics" (under "Test
# content"), and checks that:
#   - the four score cards render to SVG images,
#   - no macro is left unrendered,
#   - "Cards" is the number of cards in cardRoot,
#   - "External items" is 0, because this module has no connector,
#   - "Cards and external items" is the sum of the two,
#   - "Cards that are not hidden" and "Hidden cards" add up to "Cards",
#   - some cards are hidden (the checklist items of the test content).
#
# The test passes when it prints "PASS" and exits with 0.

set -uo pipefail

FIXTURE=base_3tc51pw9
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
failed=0

fail() {
  echo "FAIL: $1"
  failed=1
}

# The value in the row of the metrics table that starts with the given name.
metric() {
  awk -v name="|$1" '$0 == name { getline; sub(/^\|/, ""); print; exit }' "$OUT/report.adoc"
}

echo "{\"name\": \"base/reports/usageMetrics\", \"parameters\": {\"cardKey\": \"$FIXTURE\"}}" >"$OUT/params.json"
if ! cyberismo report "$OUT/params.json" >"$OUT/report.adoc" 2>"$OUT/report.log"; then
  cat "$OUT/report.log"
  echo "FAIL: the report did not run"
  exit 1
fi

images="$(grep -c 'image::data:image/svg+xml' "$OUT/report.adoc")"
[ "$images" -eq 4 ] || fail "$images SVG images, expected 4"
if grep -q '{{#' "$OUT/report.adoc"; then
  fail "a macro is not rendered"
fi

expected="$(find cardRoot -name index.json | wc -l | tr -d ' ')"
cards="$(metric "Cards")"
items="$(metric "External items")"
total="$(metric "Cards and external items")"
visible="$(metric "Cards that are not hidden")"
hidden="$(metric "Hidden cards")"

for value in "$cards" "$items" "$total" "$visible" "$hidden"; do
  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    fail "a metric is missing from the table, or is not a number"
    echo "FAIL"
    exit 1
  fi
done

[ "$cards" -eq "$expected" ] || fail "Cards is $cards, expected $expected"
[ "$items" -eq 0 ] || fail "External items is $items, expected 0"
[ "$total" -eq $((cards + items)) ] || fail "the sum is $total, expected $((cards + items))"
[ $((visible + hidden)) -eq "$cards" ] || fail "$visible not hidden and $hidden hidden do not add up to $cards"
[ "$hidden" -gt 0 ] || fail "no hidden cards, but the checklist items of the test content are hidden"

if [ "$failed" -eq 0 ]; then
  echo "PASS"
  exit 0
fi
exit 1
