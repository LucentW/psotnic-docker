#!/bin/bash
# Renders a psotnic config from env vars, encrypts it, runs the bot.
# Role is implied by the vars: LISTEN+OWNERPASS=hub, LISTEN+HUB=slave, HUB only=leaf.
set -eu
: "${NICK:?NICK required}"
conf=/data/$NICK.conf
# psotnic risolve i DNS UNA volta all'avvio e rifiuta tutta la config se uno solo fallisce; inoltre, con
# host dual-stack sceglie l'IPv6 e poi prova comunque un connect IPv4 (bug upstream: non si collega mai).
# Quindi risolviamo noi in IPv4 (con qualche retry) e scriviamo l'IP: "host porta [pass]" -> "ip porta [pass]".
v4() { local i ip; for ((i=0; i<${2:-3}; i++)); do ip=$(getent ahostsv4 "$1" | awk 'NR==1{print $1}'); [ -n "$ip" ] && { echo "$ip"; return 0; }; sleep 2; done; return 1; }
fixhost() { local IFS=$' \t\n' h rest ip; read -r h rest <<<"$1"; ip=$(v4 "$h" "${2:-3}") || return 1; echo "$ip $rest"; }
skip() { echo "[entrypoint] WARN: ${1%% *} non ha un IPv4 risolvibile, lo salto" >&2; }
{
  echo "nick ${NICK}"
  echo "nickappend ${NICKAPPEND:-_-^\`|}"
  echo "realname ${REALNAME:-$NICK}"
  echo "myipv4 ${MYIPV4:-0.0.0.0}"
  echo "dontfork 1"   # stay in foreground, container lives as long as the bot
  echo "keepnick ${KEEPNICK:-1}"
  for p in IDENT:ident VHOST:vhost LISTEN:listen SSL_LISTEN:ssl_listen; do
    var=${p%%:*}; [ -z "${!var:-}" ] || echo "${p#*:} ${!var}"
  done
  # l'hash e' legato al seed di build: va calcolato con il binario stesso
  [ -z "${OWNERPASS:-}" ] || echo "ownerpass $(printf '%s\n' "$OWNERPASS" | psotnic -p | sed -n 's/.*MD5 hash *: *\([0-9a-f]\{32\}\).*/\1/p')"
  # senza riga hub uno slave diventerebbe un hub: aspetta (retry lunghi) e poi esci, docker riavvia
  if [ -n "${HUB:-}" ]; then
    l=$(fixhost "$HUB" 15) || { echo "[entrypoint] ERRORE: hub ${HUB%% *} non si risolve" >&2; exit 1; }
    echo "hub $l"
  fi
  # comma-separated lists: ALT="host port,host port"  SERVERS="host port [pass],..."
  IFS=,
  for a in ${ALT:-};         do l=$(fixhost "$a") && echo "alt $l" || skip "$a"; done
  for s in ${SERVERS:-};     do l=$(fixhost "$s") && echo "server $l" || skip "$s"; done
  for s in ${SSL_SERVERS:-}; do l=$(fixhost "$s") && echo "server ssl:$l" || skip "$s"; done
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
