#!/usr/bin/env bash
# Downloads the corpus described by a manifest and verifies every file.
#
# Usage: fetch-corpus.sh [manifest.csv] [output-dir]
#
# Downloads run one at a time with a pause between them, and a failed
# download is retried with a growing delay: the sources throttle or
# refuse clients without a User-Agent, and 34 files back to back are
# enough to trip a rate limit. Still sequential and from scratch (no
# resume); add parallelism and partial-file resume only if a corpus
# refresh ever needs them.

set -euo pipefail

manifest="${1:-manifest.csv}"
outdir="${2:-photos}"
ua="albumen-corpus-fetch/1.0 (https://github.com/albumen-rs/albumen-corpus)"

usage() {
  echo "usage: $0 [manifest.csv] [output-dir]" >&2
  exit 2
}

fail() {
  echo "error: $*" >&2
  exit 1
}

command -v b3sum >/dev/null 2>&1 || fail "b3sum is required: https://github.com/BLAKE3/BLAKE3"
command -v curl >/dev/null 2>&1 || fail "curl is required"
[ -f "$manifest" ] || fail "manifest not found: $manifest"

mkdir -p "$outdir"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

expected_header='filename, source_url, license, author, blake3, size, format, notes'
read -r first_line < "$manifest"
[ "$first_line" = "$expected_header" ] || fail "unexpected manifest header: $first_line"

ok=0
failed=0
skipped=0

while IFS= read -r line || [ -n "$line" ]; do
  # Skip the header, blank lines, and comments.
  [ "$line" = "$expected_header" ] && continue
  [ -z "$line" ] && continue
  case "$line" in \#*) continue ;; esac

  # Fields are separated by ", " (comma and space); trim the leading space.
  IFS=',' read -r -a f <<< "$line"
  for i in "${!f[@]}"; do f[i]="${f[i]# }"; done
  filename="${f[0]}"; url="${f[1]}"; license="${f[2]}"; author="${f[3]}"
  expected_hash="${f[4]}"; size="${f[5]}"; format="${f[6]}"

  if [ -z "$filename" ] || [ -z "$url" ] || [ -z "$license" ] || [ -z "$expected_hash" ] || [ -z "$size" ]; then
    echo "SKIP  incomplete row: $line"
    skipped=$((skipped + 1))
    continue
  fi

  # Never write outside the output directory.
  case "$filename" in
    */* | .. | .) echo "SKIP  unsafe filename: $filename"; skipped=$((skipped + 1)); continue ;;
  esac

  dest="$outdir/$filename"
  part="$tmp/$filename.part"

  # Three attempts; a rate limit answers 429 and wants a pause, not a
  # hammer. The delays are the same in both fetch scripts.
  downloaded=""
  for delay in 0 5 15; do
    [ "$delay" -gt 0 ] && sleep "$delay"
    if curl --fail --silent --show-error --location --user-agent "$ua" \
        --output "$part" "$url"; then
      downloaded="yes"
      break
    fi
  done
  if [ -z "$downloaded" ]; then
    echo "FAIL  $filename: download failed after 3 attempts"
    failed=$((failed + 1))
    continue
  fi
  sleep 1

  actual_hash="$(b3sum "$part" | awk '{print $1}')"
  actual_size="$(wc -c < "$part" | tr -d '[:space:]')"
  actual_size="${actual_size##* }"

  if [ "$actual_hash" != "$expected_hash" ]; then
    echo "FAIL  $filename: BLAKE3 mismatch (expected $expected_hash, got $actual_hash)"
    failed=$((failed + 1))
    continue
  fi
  if [ "$actual_size" != "$size" ]; then
    echo "FAIL  $filename: size mismatch (expected $size, got $actual_size)"
    failed=$((failed + 1))
    continue
  fi

  mv "$part" "$dest"
  echo "OK    $filename ($license, $format)"
  ok=$((ok + 1))
done < "$manifest"

echo "done: $ok verified, $failed failed, $skipped skipped"
[ "$failed" -eq 0 ]
