#!/usr/bin/env bash
# Deploy Paper-soccer on prodesk1 (run as claude-admin; installed there as ~/ps/deploy.sh).
#
# Copies a ref (default: main) of the repo in /home/bartek/cezar/projects/Paper-soccer
# into ~/ps/src, builds paper-soccer-server and restarts it on <host>:<port>
# (default 127.0.0.1:8090, reachable only from prodesk1 itself or through an SSH tunnel).
#
# This script does NOT fetch from GitHub (claude-admin has no access to the private repo).
# Update the repo first as bartek (or from the dev machine through the sshfs mount):
#   git -C /home/bartek/cezar/projects/Paper-soccer pull --ff-only
#
# Usage: ~/ps/deploy.sh [--creator] [--host H] [--port N] [--ref REF] [--restart-only]
#   --creator       start the server in creator mode (bot catalogue, bot vs bot)
#   --host H        address to listen on (default 127.0.0.1). --host 0.0.0.0 opens the server
#                   to the home network, e.g. to test person vs person from a phone: open the
#                   game at http://192.168.68.129:<port> (not through a tunnel), so the invite
#                   link carries an address the phone can reach. prodesk1 has no firewall, so
#                   every device on the main LAN sees the port (with --creator: the bot
#                   catalogue too). Never forward this port to the internet.
#   --port N        port to listen on (default 8090)
#   --ref REF       git ref to deploy (default main)
#   --restart-only  skip sync and build, only restart the current build
#
# Always saves games to ~/ps/data (--data-dir, outside ~/ps/src). When ~/ps/admin-token
# exists (chmod 600, at least 16 characters) the server also gets --admin-token-file.
set -euo pipefail

REPO=/home/bartek/cezar/projects/Paper-soccer
PS=$HOME/ps
SRC=$PS/src
HOST=127.0.0.1
PORT=8090
REF=main
CREATOR=0
RESTART_ONLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --creator) CREATOR=1 ;;
    --host) HOST="${2:?--host needs a value}"; shift ;;
    --port) PORT="${2:?--port needs a value}"; shift ;;
    --ref) REF="${2:?--ref needs a value}"; shift ;;
    --restart-only) RESTART_ONLY=1 ;;
    -h|--help) sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

export PATH=/home/bartek/.ghcup/bin:$PATH
git_() { git -c safe.directory='*' -C "$REPO" "$@"; }

if [ "$RESTART_ONLY" = 0 ]; then
  COMMIT=$(git_ rev-parse --short "$REF")
  echo "==> deploying $REF ($COMMIT): $(git_ log -1 --format=%s "$REF")"
  if [ "$REF" = main ] && [ "$(git_ rev-parse main)" != "$(git_ rev-parse origin/main 2>/dev/null || true)" ]; then
    echo "    warning: main differs from the last fetched origin/main; is the repo up to date?" >&2
  fi

  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  git_ archive "$REF" | tar -x -C "$TMP"
  mkdir -p "$SRC"
  rsync -a --delete --exclude dist-newstyle "$TMP"/ "$SRC"/

  echo "==> building (log: $PS/build.log)"
  if ! (cd "$SRC" && cabal build paper-soccer-server) > "$PS/build.log" 2>&1; then
    tail -30 "$PS/build.log" >&2
    echo "BUILD FAILED; the running server was left untouched" >&2
    exit 1
  fi
  echo "$COMMIT $(date -Is)" > "$PS/DEPLOYED"
fi

BIN=$(cd "$SRC" && cabal list-bin paper-soccer-server)
[ -x "$BIN" ] || { echo "no binary at $BIN" >&2; exit 1; }

OLD=$(ss -ltnpH "sport = :$PORT" | grep -oP 'pid=\K[0-9]+' | sort -u || true)
if [ -n "$OLD" ]; then
  echo "==> stopping pid $OLD on port $PORT"
  kill $OLD
  for _ in $(seq 1 40); do ss -ltnH "sport = :$PORT" | grep -q . || break; sleep 0.25; done
fi

ARGS=(--host "$HOST" --port "$PORT" --web "$SRC/web")
[ "$CREATOR" = 1 ] && ARGS+=(--creator)
ARGS+=(--data-dir "$PS/data")
[ -f "$PS/admin-token" ] && ARGS+=(--admin-token-file "$PS/admin-token")
# GHC runtime: a 64 MB allocation area cuts GC runs ~60x; +17% search speed for one game,
# +20%/+27% with 2/4 games at once (E48-S02, #263; approved by the owner 2026-12-15).
ARGS+=(+RTS -A64m -RTS)
echo "==> starting: $BIN ${ARGS[*]} (log: $PS/server.log)"
cd "$SRC"
setsid nohup "$BIN" "${ARGS[@]}" > "$PS/server.log" 2>&1 < /dev/null &

for _ in $(seq 1 40); do
  curl -fsS -o /dev/null "http://127.0.0.1:$PORT/" 2>/dev/null && break
  sleep 0.25
done
if curl -fsS -o /dev/null "http://127.0.0.1:$PORT/"; then
  echo "==> OK: $(head -1 "$PS/server.log")"
  [ -f "$PS/DEPLOYED" ] && echo "    deployed: $(cat "$PS/DEPLOYED")"
else
  echo "server did not answer on port $PORT; log:" >&2
  cat "$PS/server.log" >&2
  exit 1
fi
