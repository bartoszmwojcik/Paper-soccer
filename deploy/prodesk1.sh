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
#                       [--accounts] [--https [--https-port N]] [--caddy-only]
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
#   --accounts      start the server with --accounts-key-file ~/ps/accounts-key (login with an
#                   authenticator code). The file is created once with `openssl rand -hex 32`
#                   (mode 600) when missing and is never overwritten.
#   --https         also run Caddy (`tls internal`, local CA, no root) on
#                   https://192.168.68.129:<https-port> in front of the server, which stays on
#                   127.0.0.1:<port>; needed because the session cookie is Secure. Install
#                   Caddy first with deploy/caddy-install.sh. Refused with a --host other than
#                   127.0.0.1. Config and log: ~/ps/caddy (Caddyfile, caddy.log, caddy.pid);
#                   the public root certificate is served at https://192.168.68.129:<n>/ca.crt.
#                   See docs/lan-https.md.
#   --https-port N  HTTPS port (default 8443)
#   --caddy-only    only (re)start Caddy for --https, proxying to <port>; leaves the server alone
#                   (use with --https, e.g. to test against a scratch server)
#
#   --no-engine     deploy without the browser engine of training mode (Config.engine false)
#
# The browser engine (E59-S06): web/engine/engine-wasm.wasm and ghc_wasm_jsffi.js are build
# outputs, not in git, so `git archive` does not carry them. The build step runs wasm/build.sh,
# as release.yml does, with ghc-wasm-meta (FLAVOUR=9.10) from $GHC_WASM_ENV (default
# ~/.ghc-wasm/env of the deploying account). Without the toolchain the deploy stops before
# touching the running server, unless --no-engine is given.
#
# The installed version (#411): after a successful build the script writes web/build.json
# (deploy/build-info.sh: the release number only when REF is exactly a tag vX.Y.Z in the repo,
# else the commit), which the server reads at start and shows at the bottom of the start screen
# and the admin view. A failed build leaves the old file with the old binary.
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
ACCOUNTS=0
HTTPS=0
HTTPS_PORT=8443
CADDY_ONLY=0
ENGINE=1
GHC_WASM_ENV=${GHC_WASM_ENV:-$HOME/.ghc-wasm/env}
LAN_IP=192.168.68.129

while [ $# -gt 0 ]; do
  case "$1" in
    --creator) CREATOR=1 ;;
    --host) HOST="${2:?--host needs a value}"; shift ;;
    --port) PORT="${2:?--port needs a value}"; shift ;;
    --ref) REF="${2:?--ref needs a value}"; shift ;;
    --restart-only) RESTART_ONLY=1 ;;
    --accounts) ACCOUNTS=1 ;;
    --https) HTTPS=1 ;;
    --https-port) HTTPS_PORT="${2:?--https-port needs a value}"; shift ;;
    --caddy-only) CADDY_ONLY=1 ;;
    --no-engine) ENGINE=0 ;;
    -h|--help) sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done

if [ "$HTTPS" = 1 ] && [ "$HOST" != 127.0.0.1 ]; then
  echo "--https needs the server on 127.0.0.1 (got --host $HOST): Caddy is the only public listener" >&2
  exit 2
fi
if [ "$CADDY_ONLY" = 1 ] && [ "$HTTPS" = 0 ]; then
  echo "--caddy-only needs --https" >&2
  exit 2
fi

export PATH=/home/bartek/.ghcup/bin:$PATH
git_() { git -c safe.directory='*' -C "$REPO" "$@"; }

# (Re)start Caddy: HTTPS on $LAN_IP:$HTTPS_PORT with its own local CA, proxying to 127.0.0.1:$PORT.
start_caddy() {
  local dir=$PS/caddy bin=$PS/bin/caddy old
  [ -x "$bin" ] || { echo "no Caddy at $bin; run deploy/caddy-install.sh first" >&2; exit 1; }
  mkdir -p "$dir/data" "$dir/public"
  cat > "$dir/Caddyfile" <<CADDY
{
	admin off
	skip_install_trust
	auto_https disable_redirects
	servers {
		protocols h1 h2
	}
	storage file_system $dir/data
}

https://$LAN_IP:$HTTPS_PORT {
	tls internal
	bind $LAN_IP

	# the public root certificate, for installing on phones (see docs/lan-https.md)
	handle /ca.crt {
		root * $dir/public
		header Content-Type application/x-x509-ca-cert
		file_server
	}
	handle {
		# Caddy passes the Host header through as sent, port included
		reverse_proxy 127.0.0.1:$PORT
	}
}
CADDY
  "$bin" validate --config "$dir/Caddyfile" --adapter caddyfile > "$dir/validate.log" 2>&1 \
    || { cat "$dir/validate.log" >&2; exit 1; }
  if [ -f "$dir/caddy.pid" ]; then
    old=$(cat "$dir/caddy.pid")
    if [ -n "$old" ] && [ "$(readlink "/proc/$old/exe" 2>/dev/null)" = "$bin" ]; then
      echo "==> stopping Caddy pid $old"
      kill "$old"
      for _ in $(seq 1 40); do kill -0 "$old" 2>/dev/null || break; sleep 0.25; done
    fi
    rm -f "$dir/caddy.pid"
  fi
  echo "==> starting Caddy on https://$LAN_IP:$HTTPS_PORT -> 127.0.0.1:$PORT (log: $dir/caddy.log)"
  # every descriptor of the background job is redirected, so an `ssh … deploy.sh` returns
  (cd "$dir" && exec setsid "$bin" run --config "$dir/Caddyfile" --adapter caddyfile --pidfile "$dir/caddy.pid") \
    > "$dir/caddy.log" 2>&1 < /dev/null &
  # the root certificate appears once the first certificate is issued
  local root=$dir/data/pki/authorities/local/root.crt
  for _ in $(seq 1 80); do [ -f "$root" ] && break; sleep 0.25; done
  [ -f "$root" ] && cp -f "$root" "$dir/public/ca.crt"
  for _ in $(seq 1 40); do
    curl -sS -m 5 -o /dev/null --cacert "$dir/public/ca.crt" "https://$LAN_IP:$HTTPS_PORT/ca.crt" 2>/dev/null && break
    sleep 0.25
  done
  if curl -fsS -m 5 -o /dev/null --cacert "$dir/public/ca.crt" "https://$LAN_IP:$HTTPS_PORT/ca.crt"; then
    echo "==> OK: https://$LAN_IP:$HTTPS_PORT (root certificate: $dir/public/ca.crt)"
  else
    echo "Caddy did not answer on $HTTPS_PORT; log:" >&2
    cat "$dir/caddy.log" >&2
    exit 1
  fi
}

if [ "$CADDY_ONLY" = 1 ]; then
  start_caddy
  exit 0
fi

if [ "$RESTART_ONLY" = 0 ] && [ "$ENGINE" = 1 ] && [ ! -f "$GHC_WASM_ENV" ]; then
  echo "no ghc-wasm-meta at $GHC_WASM_ENV: the browser engine cannot be built (install it with" >&2
  echo "  wasm/install-toolchain.sh   (the pinned ghc-wasm-meta, as CI and release.yml use)" >&2
  echo "or deploy with --no-engine); the running server was left untouched" >&2
  exit 1
fi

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
  # the engine's build outputs are not in the archive: keep the last ones until rebuilt
  # build.json (#411) is replaced only together with the binary, below
  rsync -a --delete --exclude dist-newstyle --exclude /web/engine/engine-wasm.wasm --exclude /web/engine/ghc_wasm_jsffi.js --exclude /web/build.json "$TMP"/ "$SRC"/

  echo "==> building (log: $PS/build.log)"
  if ! (cd "$SRC" && cabal build paper-soccer-server) > "$PS/build.log" 2>&1; then
    tail -30 "$PS/build.log" >&2
    echo "BUILD FAILED; the running server was left untouched" >&2
    exit 1
  fi
  if [ "$ENGINE" = 1 ]; then
    echo "==> building the browser engine (log: $PS/build-wasm.log)"
    if ! (cd "$SRC" && GHC_WASM_ENV="$GHC_WASM_ENV" wasm/build.sh) > "$PS/build-wasm.log" 2>&1 \
      || [ ! -s "$SRC/web/engine/engine-wasm.wasm" ] || [ ! -s "$SRC/web/engine/ghc_wasm_jsffi.js" ]; then
      tail -30 "$PS/build-wasm.log" >&2
      echo "ENGINE BUILD FAILED; the running server was left untouched (or deploy with --no-engine)" >&2
      exit 1
    fi
    pin=$(tr -d ' \n\r' < "$SRC/wasm/ghc-wasm-meta.ref")
    have=$(cat "$(dirname "$GHC_WASM_ENV")/ghc-wasm-meta.ref" 2>/dev/null || echo unknown)
    [ "$pin" = "$have" ] || echo "WARNING: ghc-wasm-meta here is $have, CI checks $pin (re-run wasm/install-toolchain.sh)" >&2
  else
    # no engine this time: drop the one an earlier deploy built, so Config.engine is false
    rm -f "$SRC/web/engine/engine-wasm.wasm" "$SRC/web/engine/ghc_wasm_jsffi.js"
  fi
  # the installed version (#411), now that the new binary is built; the script is the ref's own
  if ! "$TMP/deploy/build-info.sh" --repo "$REPO" "$REF" > "$SRC/web/build.json.new"; then
    rm -f "$SRC/web/build.json.new" "$SRC/web/build.json"
    echo "    warning: could not tell the version of $REF; the page will say dev" >&2
  else
    mv -f "$SRC/web/build.json.new" "$SRC/web/build.json"
    echo "    version: $(cat "$SRC/web/build.json")"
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
if [ "$ACCOUNTS" = 1 ]; then
  if [ ! -f "$PS/accounts-key" ]; then
    (umask 077 && openssl rand -hex 32 > "$PS/accounts-key")
    echo "==> created $PS/accounts-key (mode 600)"
  fi
  ARGS+=(--accounts-key-file "$PS/accounts-key")
fi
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
  if curl -fsS "http://127.0.0.1:$PORT/api/v1/config" | grep -q '"engine":true'; then
    echo "    browser engine served (Config.engine true)"
  else
    echo "    no browser engine (Config.engine false): training mode is hidden" >&2
  fi
  [ -f "$PS/DEPLOYED" ] && echo "    deployed: $(cat "$PS/DEPLOYED")"
else
  echo "server did not answer on port $PORT; log:" >&2
  cat "$PS/server.log" >&2
  exit 1
fi

if [ "$HTTPS" = 1 ]; then
  start_caddy
fi
