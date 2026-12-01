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
#   - some cards are hidden (the checklist items of the test content),
#   - the table of card types has the highest numbers first, its numbers add
#     up to "Cards", and the number of pages is the number of page cards in
#     cardRoot.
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

# The rows of the table of card types, as "<number> <card type>" lines.
sed -n '/^== Cards by card type/,$p' "$OUT/report.adoc" |
  awk '/^\|===/ { table++; next } table == 1 && /^\|/ && !/^\|Card type/ { sub(/^\|/, ""); if (name == "") name = $0; else { print $0, name; name = "" } }' >"$OUT/types.txt"

[ -s "$OUT/types.txt" ] || fail "the table of card types is empty"
typeSum="$(awk '{ sum += $1 } END { print sum + 0 }' "$OUT/types.txt")"
[ "$typeSum" -eq "$cards" ] || fail "the card types add up to $typeSum, expected $cards"
if ! sort -c -s -k1,1nr "$OUT/types.txt" 2>/dev/null; then
  fail "the table of card types does not have the highest numbers first"
fi
pages="$(awk '$2 == "Page" && NF == 2 { print $1 }' "$OUT/types.txt")"
expectedPages="$(grep -l '"cardType": "base/cardTypes/page"' $(find cardRoot -name index.json) | wc -l | tr -d ' ')"
[ "${pages:-0}" -eq "$expectedPages" ] || fail "Page has ${pages:-no} cards in the table, expected $expectedPages"

if [ "$failed" -eq 0 ]; then
  echo "PASS"
  exit 0
fi
exit 1
