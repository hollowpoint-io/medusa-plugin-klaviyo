#!/usr/bin/env bash
# Hollowpoint leak-scan — fail the build on Grey Haze / credential / PII leaks.
# Usage: leak-scan.sh [path-to-scan]
# Exit 1 on any error-severity hit. Warnings print but do not fail
# (except linnworks/PIXL/ShipStation inside a starter tree).
#
# Scans tracked + unignored files (git ls-files) when <root> is a git work
# tree; otherwise grep -RInE with the same exclude set.
#
# Allowlist: <root>/.leak-scan-allow
#   # one-line justification
#   relative/path
#   relative/path:substring
set -u
set -o pipefail

ROOT="${1:-.}"
if [ ! -d "$ROOT" ]; then
  echo "leak-scan: not a directory: $ROOT" >&2
  exit 2
fi
ROOT="$(cd "$ROOT" && pwd)"

IS_STARTER=0
if [ -d "$ROOT/apps/backend" ] && [ -d "$ROOT/apps/storefront" ]; then
  IS_STARTER=1
fi

ALLOW="$ROOT/.leak-scan-allow"
FILELIST="$(mktemp -t leak-scan-files.XXXXXX)"
HITS="$(mktemp -t leak-scan-hits.XXXXXX)"
FILTERED="$(mktemp -t leak-scan-filt.XXXXXX)"
trap 'rm -f "$FILELIST" "$HITS" "$FILTERED"' EXIT

skip_name() {
  case "$1" in
    package-lock.json|yarn.lock|pnpm-lock.yaml|.leak-scan-allow) return 0 ;;
    leak-scan.sh|check-branding.sh) return 0 ;;
    *.png|*.jpg|*.jpeg|*.gif|*.webp|*.ico|*.woff|*.woff2|*.pdf|*.map) return 0 ;;
  esac
  case "$(basename "$1")" in
    package-lock.json|yarn.lock|pnpm-lock.yaml|leak-scan.sh|check-branding.sh|.leak-scan-allow) return 0 ;;
  esac
  return 1
}

# Populate FILELIST with paths relative to ROOT.
if [ -d "$ROOT/.git" ] && command -v git >/dev/null 2>&1; then
  {
    git -C "$ROOT" ls-files
    git -C "$ROOT" ls-files --others --exclude-standard
  } | sort -u | while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    skip_name "$rel" && continue
    [ -f "$ROOT/$rel" ] || continue
    printf '%s\n' "$rel"
  done > "$FILELIST"
else
  find "$ROOT" \
    \( -name node_modules -o -name .git -o -name .medusa -o -name dist \
       -o -name build -o -name coverage -o -name .next -o -name .turbo \
       -o -name .yarn -o -name .pnpm-store \) -prune -o \
    -type f -print \
  | while IFS= read -r abs; do
      rel="${abs#"$ROOT"/}"
      skip_name "$rel" && continue
      case "$rel" in
        .env|.env.*|**/.env|**/.env.*) continue ;;
      esac
      printf '%s\n' "$rel"
    done > "$FILELIST"
fi

allowed() {
  local rel="$1" line="$2"
  [ -f "$ALLOW" ] || return 1
  local pending_comment="" al_line path rest
  while IFS= read -r al_line || [ -n "$al_line" ]; do
    case "$al_line" in
      ""|\#*)
        pending_comment="$al_line"
        continue
        ;;
    esac
    case "$pending_comment" in
      \#*) ;;
      *)
        echo "leak-scan: allowlist entry without justification comment: $al_line" >&2
        exit 2
        ;;
    esac
    path="${al_line%%:*}"
    rest=""
    if [ "$al_line" != "$path" ]; then
      rest="${al_line#*:}"
    fi
    case "$rel" in
      "$path"|*/"$path")
        if [ -z "$rest" ] || printf '%s' "$line" | grep -F -q -- "$rest"; then
          return 0
        fi
        ;;
    esac
    pending_comment=""
  done < "$ALLOW"
  return 1
}

# grep -nE over the file list (line numbers + rule). macOS BSD + GNU.
scan() {
  local severity="$1"
  local rule="$2"
  local regex="$3"
  shift 3
  [ -s "$FILELIST" ] || return 0
  local out
  out="$(
    {
      cd "$ROOT" || exit 0
      # -H always print filename; -n line; -E extended; -I skip binary
      tr '\n' '\0' < "$FILELIST" | xargs -0 grep -nHEI "$@" -e "$regex" 2>/dev/null || true
    }
  )"
  [ -n "$out" ] || return 0
  local rec loc text rel lineno
  while IFS= read -r rec || [ -n "$rec" ]; do
    [ -n "$rec" ] || continue
    loc="${rec%%:*}"
    rest="${rec#*:}"
    lineno="${rest%%:*}"
    text="${rest#*:}"
    rel="$loc"
    case "$rel" in
      "$ROOT"/*) rel="${rel#"$ROOT"/}" ;;
    esac
    case "$rel" in
      tools/test/fixtures/*) continue ;;
    esac
    if allowed "$rel" "$text"; then
      continue
    fi
    printf '%s\t%s\t%s:%s\t%s\n' "$severity" "$rule" "$ROOT/$rel" "$lineno" "$text"
  done <<EOF
$out
EOF
}

{
  scan ERROR brand 'greyhaze|grey[[:space:]]+haze|grey-haze' -i
  scan ERROR medusajs_app 'medusajs\.app'
  scan ERROR credential 'pk_[A-Za-z0-9_]{20,}|sk_[A-Za-z0-9_]{20,}|whsec_[A-Za-z0-9+/=_-]{16,}|shpat_[A-Za-z0-9_]{20,}'
  # SHOPIFY_/KLAVIYO_ secret-ish names assigned a quoted literal (not env reads)
  scan ERROR credential '(^|[^A-Za-z0-9_])(SHOPIFY_|KLAVIYO_)[A-Z0-9_]*(KEY|TOKEN|SECRET|PASSWORD)[A-Z0-9_]*[[:space:]]*[=:][[:space:]]*['\''"][^'\''"$]{6,}['\''"]'
  scan ERROR vendor_id '1account|one-account|lipscore' -i
  scan ERROR vendor_id 'entityId[[:space:]]*[=:[\{][[:space:]]*['\''"][a-fA-F0-9]{32}['\''"]'
  scan ERROR vendor_id 'Bearer[[:space:]]+[A-Za-z0-9._\-+/=]{20,}'
  scan ERROR pii '[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}'
  scan ERROR pii '\b[A-Z]{1,2}[0-9][A-Z0-9]? [0-9][A-Z]{2}\b'
  if [ "$IS_STARTER" -eq 1 ]; then
    scan ERROR ops 'linnworks|\bPIXL\b|shipstation' -i
  else
    scan WARN ops 'linnworks|\bPIXL\b|shipstation' -i
  fi
} > "$HITS"

# Customer dump / Shopify export paths — not application source (src/lib/data).
while IFS= read -r rel; do
  [ -n "$rel" ] || continue
  dump=0
  case "$rel" in
    src/*|*/src/*) ;;
    data/*|*/data/*) dump=1 ;;
    export/*|exports/*|*/export/*|*/exports/*) dump=1 ;;
  esac
  [ "$dump" -eq 1 ] || continue
  case "$rel" in
    tools/test/fixtures/*) continue ;;
    */README.md|README.md|.gitkeep|*/.gitkeep) continue ;;
  esac
  if allowed "$rel" "export-or-data path"; then
    continue
  fi
  printf '%s\t%s\t%s:1\t%s\n' "ERROR" "pii" "$ROOT/$rel" "export-or-data path: $rel"
done < "$FILELIST" >> "$HITS"

: > "$FILTERED"
while IFS= read -r rec || [ -n "$rec" ]; do
  [ -n "$rec" ] || continue
  sev="${rec%%	*}"
  rest1="${rec#*	}"
  rule="${rest1%%	*}"
  rest2="${rest1#*	}"
  loc="${rest2%%	*}"
  text="${rest2#*	}"
  file="$loc"
  base="$(basename "${file%%:*}")"
  if [ "$rule" = "pii" ]; then
    if [ "$base" = "package.json" ] || [ "$base" = "LICENSE" ]; then
      continue
    fi
    # RFC 2606 / docs examples — not a person
    if printf '%s' "$text" | grep -Eqi '@(example\.(com|org|net)|test\.com|localhost)([[:space:]>"'\''`,;)]|$)'; then
      continue
    fi
  fi
  if [ "$rule" = "credential" ]; then
    case "$text" in
      *process.env*|*import.meta.env*) continue ;;
    esac
  fi
  printf '%s\n' "$rec"
done < "$HITS" > "$FILTERED"

errors=0
warns=0
if [ -s "$FILTERED" ]; then
  echo "leak-scan: hits in $ROOT"
  while IFS= read -r rec || [ -n "$rec" ]; do
    [ -n "$rec" ] || continue
    sev="${rec%%	*}"
    rest1="${rec#*	}"
    rule="${rest1%%	*}"
    rest2="${rest1#*	}"
    loc="${rest2%%	*}"
    text="${rest2#*	}"
    printf '%s  %-14s  %s  %s\n' "$sev" "$rule" "$loc" "$text"
    if [ "$sev" = "ERROR" ]; then
      errors=$((errors + 1))
    else
      warns=$((warns + 1))
    fi
  done < "$FILTERED"
  echo "leak-scan: $errors error(s), $warns warning(s)"
else
  echo "leak-scan: clean ($ROOT)"
fi

if [ "$errors" -gt 0 ]; then
  exit 1
fi
exit 0
