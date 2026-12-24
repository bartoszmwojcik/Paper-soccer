#!/usr/bin/env bash
# Install one pinned Caddy v2 release into ~/ps/bin/caddy (no root; run as claude-admin).
#
# Downloads caddy_<ver>_linux_amd64.tar.gz and the release's checksums file from GitHub,
# verifies the SHA-512 of the archive against both the checksums file and the hash pinned
# below, and refuses on any mismatch. Idempotent: does nothing when ~/ps/bin/caddy already
# reports the pinned version.
#
# Usage: deploy/caddy-install.sh
set -euo pipefail

VERSION=2.11.9
PINNED_SHA512=0e85544340290a16ce4bfb76fe7d65e9de1bf3a6e67f5ccfff30b30d27ea4c73e078077b7bf3e58ae60b6b12e44327705287059c775bca5782e8ee85ea7edd75

PS=$HOME/ps
DEST=$PS/bin/caddy
NAME=caddy_${VERSION}_linux_amd64.tar.gz
BASE=https://github.com/caddyserver/caddy/releases/download/v$VERSION

if [ -x "$DEST" ] && "$DEST" version 2>/dev/null | grep -q "^v$VERSION"; then
  echo "caddy v$VERSION already installed: $DEST"
  exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
curl -fsSL -o "$TMP/$NAME" "$BASE/$NAME"
curl -fsSL -o "$TMP/checksums.txt" "$BASE/caddy_${VERSION}_checksums.txt"

LISTED=$(awk -v n="$NAME" '$2 == n { print $1 }' "$TMP/checksums.txt")
ACTUAL=$(sha512sum "$TMP/$NAME" | cut -d' ' -f1)
if [ -z "$LISTED" ] || [ "$ACTUAL" != "$LISTED" ] || [ "$ACTUAL" != "$PINNED_SHA512" ]; then
  echo "CHECKSUM MISMATCH for $NAME; refusing to install" >&2
  echo "  downloaded: $ACTUAL" >&2
  echo "  release:    ${LISTED:-<not listed>}" >&2
  echo "  pinned:     $PINNED_SHA512" >&2
  exit 1
fi
echo "sha512 ok: $ACTUAL"

mkdir -p "$TMP/x" "$PS/bin"
tar -xzf "$TMP/$NAME" -C "$TMP/x" caddy
install -m 755 "$TMP/x/caddy" "$DEST.new"
mv -f "$DEST.new" "$DEST"
"$DEST" version
