#!/bin/sh
# Fixture tests for Scripts/normalize-ckdb.sh. Run from anywhere; exits non-zero on failure.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
norm="$here/normalize-ckdb.sh"
fx="$here/../Tests/fixtures/ckdb"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0

check() { # name, expected (same|differ), fileA, fileB
  "$norm" "$3" > "$tmp/a"; "$norm" "$4" > "$tmp/b"
  if cmp -s "$tmp/a" "$tmp/b"; then got=same; else got=differ; fi
  if [ "$got" = "$2" ]; then echo "PASS: $1"; else echo "FAIL: $1 (expected $2, got $got)"; diff "$tmp/a" "$tmp/b" || true; fail=1; fi
}

check "committed-style equals export-style" same "$fx/committed.ckdb" "$fx/export.ckdb"
check "field type difference is detected" differ "$fx/committed.ckdb" "$fx/export-drift.ckdb"
check "export with no deployed types differs from committed" differ "$fx/committed.ckdb" "$fx/export-empty.ckdb"

"$norm" "$fx/export-empty.ckdb" > "$tmp/e"
if [ ! -s "$tmp/e" ]; then echo "PASS: Users-only export normalizes to empty"; else echo "FAIL: Users-only export not empty"; fail=1; fi

"$norm" < "$fx/committed.ckdb" > "$tmp/s"; "$norm" "$fx/committed.ckdb" > "$tmp/f"
if cmp -s "$tmp/s" "$tmp/f"; then echo "PASS: stdin matches file input"; else echo "FAIL: stdin differs"; fail=1; fi

exit $fail
