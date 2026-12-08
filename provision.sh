#!/bin/bash
# Uso (dentro il container hub):  provision.sh nome:password[:s|l] ...
#   s = slave (si collega all'hub, default)   l = leaf (si collega a uno slave)
# Crea l'owner al primo avvio (modalita' "creation") e poi aggiunge/aggiorna i bot.
# Env: OWNERPASS (pass partyline dell'hub), OWNER + OWNER_PASS (>=8 car.), LISTEN
set -eu
: "${OWNERPASS:?}" "${OWNER:?}" "${OWNER_PASS:?}"
port=${LISTEN:-9000}
for _ in $(seq 60); do (exec 3<>/dev/tcp/127.0.0.1/$port) 2>/dev/null && break; sleep 1; done
sleep 1                       # il bot ignora connessioni a raffica: una sola sessione
exec 3<>/dev/tcp/127.0.0.1/$port
send() { printf '%s\n' "$1" >&3; sleep 0.5; }
out=$(mktemp); cat <&3 >"$out" & rd=$!
send "$OWNERPASS"; send "$OWNER"; send "$OWNER_PASS"   # login, oppure "new login" al primo avvio
for spec in "$@"; do
  IFS=: read -r name pass role <<<"$spec"
  send ".+bot $name -"; send ".chpass $name $pass"; send ".chattr $name +${role:-s}"
done
send ".save"; send ".bye"; sleep 1; kill $rd 2>/dev/null || true
sed 's/\x1b\[[0-9;]*m//g' "$out" | tr -d '\000\r' | grep -aiE "account created|adding new bot|handle exits|changing|invalid|no perm|wrong|conflict" || true
[ -s "$out" ] || { echo "provision: nessuna risposta dall'hub (login fallito?)" >&2; exit 1; }
