# psotnic-docker 🤖

Immagine Docker per [psotnic](https://github.com/psotnic/psotnic) (il bot IRC per proteggere i canali),
pensata per distribuire **una botnet di bot gestiti da te** su più macchine con Docker.
Tutta la configurazione si fa con **variabili d'ambiente**: niente file da scrivere a mano.

```
        ┌─────────┐
        │   HUB   │  ← ci entri tu (partyline) e comandi tutto da qui
        └────┬────┘
      ┌──────┴──────┐
  ┌───┴───┐     ┌───┴───┐
  │ SLAVE │     │ SLAVE │   ← si collegano all'hub
  └───┬───┘     └───────┘
  ┌───┴───┐
  │ LEAF  │                  ← si collegano a uno slave
  └───────┘
```

## Le tre regole da sapere

1. **Un bot che si collega all'hub deve essere uno SLAVE.** I **LEAF** si collegano a uno slave, non all'hub
   (altrimenti l'hub dice `not a slave`). Per iniziare: hub + qualche slave, e sei a posto.
2. **Tutte le macchine devono usare la stessa immagine.** Gli hash e i seed dipendono dalla build:
   non ricompilare su ogni macchina, fai `docker pull` (vedi sotto).
3. **Ogni bot ha un nome (`NICK`) e una password** che decidi tu *sull'hub* (variabile `BOTS`).
   Lo slave poi usa quella stessa password nella sua variabile `HUB`.

## Scaricare l'immagine

L'immagine viene pubblicata da GitHub Actions su GHCR a ogni push su `main`:

```bash
docker pull ghcr.io/lucentw/psotnic-docker:latest
```

> Se il repo è **privato**, il pacchetto lo è pure: sulle altre macchine fai prima
> `echo <TOKEN> | docker login ghcr.io -u LucentW --password-stdin`
> (token con permesso `read:packages`). Se lo rendi pubblico non serve.

## Esempio completo in 3 passi

Immagina: macchina **A** (IP `1.2.3.4`) fa da hub, macchina **B** fa da slave.

### 1. Sull'hub (macchina A)

```bash
docker run -d --init --name hub --restart unless-stopped \
  -p 9000:9000 -v hub-data:/data \
  -e NICK=hub \
  -e LISTEN=9000 \
  -e OWNERPASS=password-per-la-partyline \
  -e OWNER=lucy \
  -e OWNER_PASS=la-mia-password-lunga \
  -e BOTS="slaveB:passwordDiSlaveB:s" \
  -e SERVERS="irc.libera.chat 6667" \
  ghcr.io/lucentw/psotnic-docker:latest
```

Cosa fa: crea l'hub, crea **te** come owner (`lucy`, password di almeno 8 caratteri) e registra
il bot `slaveB` con la sua password e ruolo `s` (slave).

### 2. Sullo slave (macchina B)

```bash
docker run -d --init --name slaveB --restart unless-stopped \
  -p 8000:8000 -v slaveB-data:/data \
  -e NICK=slaveB \
  -e LISTEN=8000 \
  -e HUB="1.2.3.4 9000 passwordDiSlaveB" \
  -e SERVERS="irc.libera.chat 6667" \
  ghcr.io/lucentw/psotnic-docker:latest
```

`NICK` deve essere **identico** al nome messo in `BOTS` e la password pure.

### 3. Entra nella partyline e controlla

```bash
telnet 1.2.3.4 9000
```

Ti chiede, in ordine: la password della partyline (`OWNERPASS`), il tuo nome (`lucy`), la tua password (`OWNER_PASS`).
Poi digita `.bottree` e dovresti vedere:

```
hub (has 1 slave)
 `-slaveB
```

(Se non vedi nulla appena ti connetti è normale: scrivi direttamente la password.)

## Aggiungere un leaf (sotto uno slave)

Sull'hub registra il bot con ruolo `l` (anche a caldo, senza riavviare):

```bash
docker exec hub provision.sh leaf1:passwordDiLeaf1:l
```

Poi avvia il leaf, puntandolo allo **slave** (non all'hub!). L'ultimo valore di `HUB` è il nome dello slave:

```bash
docker run -d --init --name leaf1 --restart unless-stopped -v leaf1-data:/data \
  -e NICK=leaf1 \
  -e HUB="IP_DELLO_SLAVE 8000 passwordDiLeaf1 slaveB" \
  -e SERVERS="irc.libera.chat 6667" \
  ghcr.io/lucentw/psotnic-docker:latest
```

Per aggiungere un altro slave: `docker exec hub provision.sh slaveC:passwordC:s`.

## Docker Compose

Vedi [`docker-compose.example.yml`](docker-compose.example.yml): hub + slave + leaf già pronti, basta cambiare le password.

## Tutte le variabili

| Variabile | Serve per | Cosa fa |
|---|---|---|
| `NICK` | tutti (obbligatoria) | Nick del bot, e anche il suo nome nella botnet |
| `LISTEN` | hub, slave | Porta su cui accetta collegamenti (hub: slave e te; slave: leaf) |
| `HUB` | slave, leaf | `"ip porta password"`; per i leaf aggiungi `nome-dello-slave` |
| `ALT` | leaf | Slave alternativi `"ip porta,ip porta"` se il principale cade |
| `SERVERS` | tutti | Server IRC, separati da virgola: `"irc.a.org 6667,irc.b.org 6667 passwordserver"` |
| `SSL_SERVERS` | tutti | Come `SERVERS` ma con TLS (di solito porta `6697`): `"irc.example.org 6697"` |
| `OWNERPASS` | hub | Password d'ingresso alla partyline (la prima che ti chiede) |
| `OWNER`, `OWNER_PASS` | hub | Tuo utente e password (min. 8 caratteri), creato al primo avvio |
| `BOTS` | hub | `"nome:pass:ruolo,nome2:pass2:ruolo"` con ruolo `s` (slave) o `l` (leaf) |
| `REALNAME`, `IDENT` | opz. | Realname e ident del bot |
| `VHOST` | opz. | IP da cui il bot si presenta su IRC |
| `MYIPV4` | opz. | IP del bot (default `0.0.0.0` = qualsiasi) |
| `NICKAPPEND` | opz. | Caratteri aggiunti al nick se è occupato |
| `KEEPNICK` | opz. | `1` (default) = riprende il nick se si libera |
| `SSL_LISTEN` | hub | Porta partyline cifrata (`openssl s_client -connect ip:porta`) |
| `EXTRA` | opz. | Righe di config grezze (una per riga) per qualsiasi altra opzione di psotnic |

Esempio di `EXTRA` in compose:

```yaml
EXTRA: |
  ctcptype 5
  kickreason Fuori dai piedi!
```

## Comandi utili nella partyline

| Comando | Cosa fa |
|---|---|
| `.bottree` | Mostra la botnet ad albero |
| `.bots` / `.downbots` | Bot online / bot giù |
| `.+chan #canale` | Aggiunge un canale (i bot ci entrano) |
| `.+user nome` e `.+host nome *!*@host` | Aggiunge un utente e il suo host |
| `.chattr nome +o` | Dà flag (`o` op, `v` voice, `m` master, …) |
| `.help` | Aiuto completo |

Documentazione completa: [wiki di psotnic](https://github.com/psotnic/psotnic/tree/master/docs/wiki).

## Dati e backup

Tutto vive nel volume `/data`: sull'hub c'è `hub.ul` (la userlist: utenti, bot, canali). **Fanne un backup**
(`docker cp hub:/data/hub.ul .`). La config viene rigenerata (e cifrata) dalle variabili a ogni avvio.

## Problemi comuni

| Sintomo | Causa / soluzione |
|---|---|
| `[!] Unsupported file format` (vecchie versioni) | Psotnic aveva rifiutato la config e l'errore era nascosto. Ora l'entrypoint mostra la riga `[-] ... Unknown host: ...`: di solito un host in `SERVERS`/`HUB` non si risolve (o manca la porta). Controlla nome, porta e DNS |
| `WARN: xxx non si risolve, lo salto` | Un server in `SERVERS`/`ALT` non ha DNS: l'entrypoint riprova 3 volte e poi lo scarta, il bot parte con gli altri. Per `HUB` invece aspetta 30s e poi esce (con `restart: unless-stopped` Docker riprova da solo) |
| Il bot è su ma **non si collega a IRC** (si connette e dopo ~25s cade) | Molte reti (es. **IRCnet**) rifiutano chi non ha identd con `K-lined: Enable identd or use SSL/TLS`, e in Docker non c'è identd. **Usa `SSL_SERVERS` con porta 6697** invece di `SERVERS` |
| `Lost ... (xxx: not a slave)` | Un leaf si collega all'hub. Fallo collegare a uno slave, o registralo come `:s` |
| `wrong botpass` / `not a bot` | `NICK`/password diversi da quelli in `BOTS` sull'hub |
| Connessione partyline muta | Troppe connessioni ravvicinate: il bot le scarta (anti-flood). Aspetta un minuto |
| Non entra nel canale | Aggiungi il canale con `.+chan #canale` e controlla `SERVERS` |
| Nuovo owner non creato | Succede solo al primo avvio (quando non esiste `hub.ul`); poi usa `.+user` |

## Build locale

```bash
docker build -t psotnic .
```

Compila il codice upstream (del 2007) con qualche workaround per i compilatori moderni; vedi il `Dockerfile`.

## Licenza e avvertenze

psotnic è GPLv2 (progetto upstream). Usa i bot solo su server/canali dove hai il permesso di farlo.
