#!/usr/bin/env bash
# Installs or updates 巢战 on homeserver. Run on the server from a folder holding this directory's files:
#   sudo bash deploy.sh
# Creates the system user "chao", /srv/chao (app, mirror), the relay and mirror services, and the Caddy site block.
# Leaves every other service alone. Safe to run again.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"

command -v node >/dev/null || { apt-get update -q && apt-get install -y -q nodejs; }
id chao >/dev/null 2>&1 || useradd --system --home-dir /srv/chao --shell /usr/sbin/nologin chao
install -d -o chao -g chao -m 755 /srv/chao /srv/chao/mirror
install -d -o root -g root -m 755 /srv/chao/app
install -o root -g root -m 644 "$here/relay.mjs" "$here/mirror_sync.mjs" /srv/chao/app/
# The pinned update key: the mirror only serves releases this key signed.
install -o root -g root -m 644 "$here/update_public.pem" /srv/chao/update_public.pem
install -o root -g root -m 644 "$here/chao-relay.service" "$here/chao-mirror.service" "$here/chao-mirror.timer" /etc/systemd/system/

if ! grep -q '^chao.xiangwu.cc' /etc/caddy/Caddyfile; then
  cp /etc/caddy/Caddyfile "/etc/caddy/Caddyfile.bak-$(date +%Y%m%d-%H%M%S)"
  printf '\n' >> /etc/caddy/Caddyfile
  cat "$here/chao.Caddyfile" >> /etc/caddy/Caddyfile
fi
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile

systemctl daemon-reload
systemctl enable --now chao-relay.service chao-mirror.timer
systemctl restart chao-relay.service
systemctl reload caddy
echo "deployed; first mirror sync: systemctl start chao-mirror.service (downloads about 1.5 GB)"
