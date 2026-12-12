#!/usr/bin/env bash
set -uo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

# shellcheck source=../lib/rotate.sh
. "$ROOT_DIR/lib/rotate.sh"

PASS=0
FAIL=0

check() {
  local name=$1 got=$2 want=$3
  if [ "$got" = "$want" ]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
    printf 'FAIL %s: got [%s] want [%s]\n' "$name" "$got" "$want"
  fi
}

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

USAGE_LOG_DIR="$WORK/logs"
USAGE_ARCHIVE_DIR="$WORK/logs/archive"
USAGE_RETENTION_MONTHS=6
mkdir -p "$USAGE_LOG_DIR"

check "shift forward" "$(shift_month 2024-11 3)" "2025-02"
check "shift back" "$(shift_month 2025-01 -2)" "2024-11"
check "shift same" "$(shift_month 2025-06 0)" "2025-06"
check "month from log" "$(month_from_log "$USAGE_LOG_DIR/usage-2025-03.log")" "2025-03"

if month_from_log "$USAGE_LOG_DIR/notes.txt" > /dev/null 2>&1; then
  check "reject foreign file" accepted rejected
else
  check "reject foreign file" rejected rejected
fi

printf 'tokens 12\n' > "$USAGE_LOG_DIR/usage-2024-01.log"
printf 'tokens 30\n' > "$USAGE_LOG_DIR/usage-2024-02.log"
printf 'tokens 44\n' > "$USAGE_LOG_DIR/usage-$(now_month).log"

dest=$(archive_log "$USAGE_LOG_DIR/usage-2024-01.log")
check "archive path" "$dest" "$USAGE_ARCHIVE_DIR/usage-2024-01.log.gz"

if [ -f "$USAGE_ARCHIVE_DIR/usage-2024-01.log.gz" ]; then
  check "archive written" yes yes
else
  check "archive written" no yes
fi

if [ -e "$USAGE_LOG_DIR/usage-2024-01.log" ]; then
  check "open log removed" present gone
else
  check "open log removed" gone gone
fi

USAGE_RETENTION_MONTHS=1
check "prune count" "$(prune_archives)" "1"

if [ -e "$USAGE_ARCHIVE_DIR/usage-2024-01.log.gz" ]; then
  check "old archive gone" present gone
else
  check "old archive gone" gone gone
fi

cat > "$WORK/sample.toml" <<'EOF'
[rotate]
retention_months = 3
compress = "gzip"
EOF

load_config "$WORK/sample.toml"
check "config retention" "$USAGE_RETENTION_MONTHS" "3"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
if [ "$FAIL" -ne 0 ]; then
  exit 1
fi
