#!/bin/bash
# Renders a psotnic config from env vars, encrypts it, runs the bot.
# Role is implied by the vars: LISTEN+OWNERPASS=hub, LISTEN+HUB=slave, HUB only=leaf.
set -eu
: "${NICK:?NICK required}"
conf=/data/$NICK.conf
{
  echo "nick ${NICK}"
  echo "nickappend ${NICKAPPEND:-_-^\`|}"
  echo "realname ${REALNAME:-$NICK}"
  echo "myipv4 ${MYIPV4:-0.0.0.0}"
  echo "dontfork 1"   # stay in foreground, container lives as long as the bot
  echo "keepnick ${KEEPNICK:-1}"
  for p in IDENT:ident VHOST:vhost LISTEN:listen SSL_LISTEN:ssl_listen HUB:hub; do
    var=${p%%:*}; [ -z "${!var:-}" ] || echo "${p#*:} ${!var}"
  done
  # l'hash e' legato al seed di build: va calcolato con il binario stesso
  [ -z "${OWNERPASS:-}" ] || echo "ownerpass $(printf '%s\n' "$OWNERPASS" | psotnic -p | sed -n 's/.*MD5 hash *: *\([0-9a-f]\{32\}\).*/\1/p')"
  # comma-separated lists: ALT="host port,host port"  SERVERS="host port [pass],..."
  IFS=,
  for a in ${ALT:-};         do echo "alt $a"; done
  for s in ${SERVERS:-};     do echo "server $s"; done
  for s in ${SSL_SERVERS:-}; do echo "ssl_server $s"; done
  unset IFS
  [ -z "${EXTRA:-}" ] || printf '%s\n' "$EXTRA"   # raw lines, newline-separated
} > "$conf"
# la config deve essere cifrata; se psotnic la rifiuta (es. host non risolvibile) mostra l'errore e fermati
psotnic -c "$conf" || { echo "[entrypoint] config rifiutata da psotnic: vedi l'errore sopra" >&2; exit 1; }
rm -f "$conf.dec"
# hub: crea owner + bot (BOTS="nome:pass[:s|l],...") in background mentre il bot parte
if [ -n "${OWNER:-}" ] && [ -n "${OWNERPASS:-}" ]; then
  IFS=, read -ra specs <<<"${BOTS:-}"
  provision.sh "${specs[@]}" >&2 &
fi
exec psotnic "$conf"
