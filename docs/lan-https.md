# HTTPS on the home network (login tests)

The session cookie of the login (E53) is always `Secure`, so a phone on the LAN needs
HTTPS. On prodesk1 Caddy runs in front of the server with `tls internal`: its own local
certificate authority, no root, no internet certificate.

```
phone ──https──> 192.168.68.129:8443 (Caddy, claude-admin) ──http──> 127.0.0.1:8090 (server)
```

## Install and start

As `claude-admin` (`ssh prodesk1-claude`):

```sh
~/ps/caddy-install.sh                        # once: pinned Caddy v2.11.9 into ~/ps/bin/caddy, SHA-512 checked
~/ps/deploy.sh --accounts --https            # server on 127.0.0.1:8090 + Caddy on :8443
~/ps/deploy.sh --https --https-port 9443     # another HTTPS port
```

`deploy/caddy-install.sh` is copied next to `deploy.sh` like the deploy script itself.
`--https` is refused with a `--host` other than 127.0.0.1: Caddy must be the only listener.
Files live in `~/ps/caddy`: `Caddyfile` (generated on every start), `caddy.log`,
`caddy.pid`, `data/` (the CA) and `public/ca.crt` (the public root certificate).

Stop Caddy by its pid, never with `pkill` on a pattern:

```sh
kill "$(cat ~/ps/caddy/caddy.pid)"
```

Restarting with `--https` stops the previous Caddy through that pid file first.
`--https --caddy-only --port N` restarts only Caddy against a server on port N.

## Getting the root certificate onto the phone

The certificate is public (the CA key is not in it). Caddy serves it at
`https://192.168.68.129:8443/ca.crt`. Open that address in the phone's browser; the
browser warns that the connection is not trusted. Proceed once just to download the
file, or fetch it another way (copy `~/ps/caddy/public/ca.crt` over `scp`, a USB cable,
or a messenger to yourself). Then install it:

**Android** (menu names vary by vendor): Settings → Security (or Security & privacy) →
More security settings → Encryption & credentials → Install a certificate → **CA
certificate** → Install anyway → pick `ca.crt`. Chrome then trusts
`https://192.168.68.129:8443`. Android shows a "network may be monitored" notice
while the certificate is installed; that is expected.

**iOS / iPadOS**: open the `ca.crt` link in Safari and allow the profile download.
Settings → General → VPN & Device Management → the downloaded profile → Install.
Then Settings → General → About → Certificate Trust Settings → switch on full trust for
"Caddy Local Authority". Without the second step Safari still rejects the certificate.

Check: `https://192.168.68.129:8443/` opens the game with a padlock and no warning.
The root certificate is valid for ten years; the leaf certificate is renewed by Caddy.
Remove the certificate from the phone when the tests are over.

## Security notes

- LAN only. Never forward port 8443 (or 8090) to the internet, and do not give the
  router a port rule for prodesk1. prodesk1 has no firewall: every device on the main
  LAN can reach the port.
- The CA private key stays in `~claude-admin/ps/caddy/data/pki/authorities/local/`. Never
  copy it to a phone or into the repository. Only `ca.crt` (public) leaves the machine;
  anyone who trusts it trusts certificates issued by that CA, so install it only on your
  own devices.
- The server stays on 127.0.0.1; plain `http://192.168.68.129:8090` is not used for
  login. `--accounts` keeps its key in `~/ps/accounts-key` (mode 600, created once, never
  overwritten).
- The certificate is for the IP address 192.168.68.129. If the router hands prodesk1 a
  new address, change `LAN_IP` in `deploy/prodesk1.sh` and reinstall nothing: the CA
  is the same, only the leaf is reissued.
