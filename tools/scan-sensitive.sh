#!/usr/bin/env bash
# scan-sensitive.sh - run before every commit/push. Flags things that must not be published:
# IP addresses, internal hostnames/domains, SAP SIDs/instance numbers, credentials.
# Usage: tools/scan-sensitive.sh [path]   (exit 1 if anything is found)
set -uo pipefail
target="${1:-.}"
found=0
ALLOW="$(dirname "$0")/../.scan-allow"   # sanitised placeholder values that are OK to publish
check() {  # $1 = label, $2 = extended regex
  local hits
  hits=$(grep -rInE --exclude-dir=.git --exclude="$(basename "$0")" --exclude=.scan-allow "$2" "$target" \
          | grep -vE 'example\.(com|org|net)|<[A-Za-z_]+>' \
          | { if [[ -s "$ALLOW" ]]; then grep -vEf <(grep -vE '^\s*(#|$)' "$ALLOW"); else cat; fi; } || true)   # placeholders are fine
  if [[ -n "$hits" ]]; then
    echo "=== $1 ==="; echo "$hits"; echo; found=1
  fi
}
check "IPv4 addresses"               '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b'
check "Internal domains"             '\.(corp|local|internal|intra|lan)\b|\.rei\.com\b'
check "Likely hostnames (prefix+digits)" '\b[a-z]{2,}[0-9]{2,}[a-z0-9]*\b'
check "SAP SID-style tokens (<SID>adm)"  '\b[a-z][a-z0-9]{2}adm\b'
check "Passwords / secrets"          '(passw(or)?d|secret|token|api[_-]?key)[[:space:]]*[=:]'
check "AWS account / key ids"        '\b[0-9]{12}\b|AKIA[0-9A-Z]{16}'
if (( found )); then
  echo "Review the matches above. Replace real values with placeholders (e.g. <SID>, app01.example.com)."
  exit 1
fi
echo "No sensitive patterns found."
