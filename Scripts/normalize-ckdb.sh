#!/bin/sh
# Normalize a CloudKit schema (.ckdb) into a canonical, line-oriented form so a
# hand-written schema.ckdb and a `cktool export-schema` dump compare equal.
#
# Usage: Scripts/normalize-ckdb.sh [file]      (reads stdin when no file given)
#
# Rules:
#   - strip comments (# and //, outside quotes) and blank lines
#   - collapse whitespace; drop trailing commas / semicolons; unquote names
#   - drop the system record type `Users` (export-only)
#   - drop system fields (___createTime, ___createdBy, ___etag, ___modTime,
#     ___modifiedBy); keep ___recordID only when it is QUERYABLE (an absent
#     ___recordID is equivalent to a non-queryable one)
#   - sort field modifiers, GRANT permissions, and every output line
#
# Output is one line per fact, e.g.:
#   RestoreImage TYPE
#   RestoreImage FIELD version STRING QUERYABLE SEARCHABLE SORTABLE
#   RestoreImage GRANT CREATE,READ,WRITE TO _creator
# Portable POSIX sh + awk (macOS and Linux).
set -eu

LC_ALL=C
export LC_ALL

awk '
function strip_comment(s,   i, c, inq, out) {
  inq = 0; out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\"") inq = !inq
    if (!inq && (c == "#" || (c == "/" && substr(s, i + 1, 1) == "/"))) break
    out = out c
  }
  return out
}
function sortwords(str,   n, a, i, j, t, out) {
  n = split(str, a, " ")
  for (i = 2; i <= n; i++) {
    t = a[i]
    for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]
    a[j + 1] = t
  }
  out = ""
  for (i = 1; i <= n; i++) out = out (i > 1 ? " " : "") a[i]
  return out
}
{
  line = strip_comment($0)
  gsub(/\t/, " ", line)
  gsub(/^ +| +$/, "", line)
  if (line == "") next
  if (line == "DEFINE SCHEMA") next

  if (line ~ /^RECORD TYPE /) {
    name = line
    sub(/^RECORD TYPE +/, "", name)
    sub(/ *\( *$/, "", name)
    gsub(/"/, "", name)
    cur = name
    skip = (cur == "Users")
    if (!skip) print cur " TYPE"
    next
  }
  if (line ~ /^\) *;? *$/) { cur = ""; skip = 0; next }
  if (cur == "" || skip) next

  sub(/[,;] *$/, "", line)

  if (line ~ /^GRANT /) {
    perms = line; sub(/^GRANT +/, "", perms)
    role = perms; sub(/^.* TO +/, "", role); gsub(/"/, "", role)
    sub(/ +TO +.*$/, "", perms)
    gsub(/ *, */, " ", perms)
    perms = sortwords(" " perms)      # leading placeholder keeps word 1 sorted too
    sub(/^ /, "", perms); gsub(/ /, ",", perms)
    print cur " GRANT " perms " TO " role
    next
  }

  # field: name TYPE [MODIFIERS...]
  fname = line; sub(/ .*$/, "", fname); gsub(/"/, "", fname)
  rest = line; sub(/^[^ ]+ */, "", rest)
  if (fname ~ /^___/) {
    if (fname == "___recordID" && rest ~ /(^| )QUERYABLE( |$)/) print cur " FIELD ___recordID REFERENCE QUERYABLE"
    next
  }
  ftype = rest; sub(/ .*$/, "", ftype)
  mods = rest; sub(/^[^ ]+ */, "", mods)
  mods = (mods == "") ? "" : sortwords(" " mods)
  sub(/^ /, "", mods)
  print cur " FIELD " fname " " ftype (mods == "" ? "" : " " mods)
}
' "$@" | sort
