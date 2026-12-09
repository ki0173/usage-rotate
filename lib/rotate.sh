# shellcheck shell=bash
# Helpers for usage-rotate. Sourced by bin/usage-rotate and the test runner.

: "${USAGE_LOG_DIR:=$HOME/.local/state/usage}"
: "${USAGE_ARCHIVE_DIR:=$USAGE_LOG_DIR/archive}"
: "${USAGE_RETENTION_MONTHS:=6}"
: "${USAGE_COMPRESS:=gzip}"

log() { printf '%s\n' "$*" >&2; }

die() {
  printf 'usage-rotate: %s\n' "$1" >&2
  exit "${2:-1}"
}

trim() {
  local s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

now_month() { date -u +%Y-%m; }

shift_month() {
  local month=$1 delta=$2 year rest
  year=${month%-*}
  rest=$((10#${month#*-} + delta))
  while [ "$rest" -le 0 ]; do
    rest=$((rest + 12))
    year=$((year - 1))
  done
  while [ "$rest" -gt 12 ]; do
    rest=$((rest - 12))
    year=$((year + 1))
  done
  printf '%04d-%02d\n' "$year" "$rest"
}

month_from_log() {
  local base=${1##*/} month
  case "$base" in
    usage-[0-9][0-9][0-9][0-9]-[0-9][0-9].log) ;;
    *) return 1 ;;
  esac
  month=${base#usage-}
  printf '%s\n' "${month%.log}"
}

month_from_archive() {
  local base=${1##*/} month
  case "$base" in
    usage-[0-9][0-9][0-9][0-9]-[0-9][0-9].log.gz) ;;
    *) return 1 ;;
  esac
  month=${base#usage-}
  printf '%s\n' "${month%.log.gz}"
}

load_config() {
  local file=$1 line key value section=''
  if [ ! -f "$file" ]; then
    return 0
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%%#*}
    line=${line//$'\r'/}
    case "$line" in
      \[*\]) section=${line#[}; section=${section%]}; continue ;;
    esac
    case "$line" in
      *=*) ;;
      *) continue ;;
    esac
    key=$(trim "${line%%=*}")
    value=$(trim "${line#*=}")
    value=${value%\"}
    value=${value#\"}
    if [ -z "$key" ]; then
      continue
    fi
    case "$section:$key" in
      rotate:retention_months) USAGE_RETENTION_MONTHS=$value ;;
      rotate:compress) USAGE_COMPRESS=$value ;;
      *) ;;
    esac
  done < "$file"
}

check_retention() {
  case "$USAGE_RETENTION_MONTHS" in
    ''|*[!0-9]*) die 'retention_months must be a whole number' 2 ;;
  esac
}

archive_log() {
  local src=$1 month dest
  month=$(month_from_log "$src") || die "unrecognised log name: $src"
  mkdir -p "$USAGE_ARCHIVE_DIR"
  dest="$USAGE_ARCHIVE_DIR/usage-$month.log.gz"
  if [ -f "$dest" ]; then
    log "archive exists, dropping open log: $dest"
    rm -f "$src"
    printf '%s\n' "$dest"
    return 0
  fi
  "$USAGE_COMPRESS" -c "$src" > "$dest.part"
  mv "$dest.part" "$dest"
  rm -f "$src"
  printf '%s\n' "$dest"
}

rotate_all() {
  local current=$1 file month count=0
  if [ ! -d "$USAGE_LOG_DIR" ]; then
    return 0
  fi
  for file in "$USAGE_LOG_DIR"/usage-*.log; do
    if [ ! -e "$file" ]; then
      continue
    fi
    month=$(month_from_log "$file") || continue
    if [ "$month" = "$current" ]; then
      continue
    fi
    archive_log "$file" > /dev/null
    count=$((count + 1))
  done
  printf '%s\n' "$count"
}

prune_archives() {
  local cutoff file month removed=0
  check_retention
  if [ "$USAGE_RETENTION_MONTHS" -le 0 ]; then
    printf '0\n'
    return 0
  fi
  if [ ! -d "$USAGE_ARCHIVE_DIR" ]; then
    printf '0\n'
    return 0
  fi
  cutoff=$(shift_month "$(now_month)" "-$USAGE_RETENTION_MONTHS")
  for file in "$USAGE_ARCHIVE_DIR"/usage-*.log.gz; do
    if [ ! -e "$file" ]; then
      continue
    fi
    month=$(month_from_archive "$file") || continue
    if [[ "$month" < "$cutoff" ]]; then
      rm -f "$file"
      removed=$((removed + 1))
    fi
  done
  printf '%s\n' "$removed"
}

list_state() {
  local file found=0
  if [ -d "$USAGE_LOG_DIR" ]; then
    for file in "$USAGE_LOG_DIR"/usage-*.log; do
      if [ ! -e "$file" ]; then
        continue
      fi
      printf 'open      %s\n' "${file##*/}"
      found=1
    done
  fi
  if [ -d "$USAGE_ARCHIVE_DIR" ]; then
    for file in "$USAGE_ARCHIVE_DIR"/usage-*.log.gz; do
      if [ ! -e "$file" ]; then
        continue
      fi
      printf 'archive   %s\n' "${file##*/}"
      found=1
    done
  fi
  if [ "$found" -eq 0 ]; then
    printf 'no usage logs under %s\n' "$USAGE_LOG_DIR"
  fi
}
