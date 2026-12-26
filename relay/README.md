# Punto di appoggio

Fa da ponte tra due giocatori quando le loro reti rifiutano il collegamento diretto (alcune reti mobili, VPN, reti d'ufficio) e per chi gioca dal browser. È un WebSocket sulla porta 443. Non legge e non conserva i pacchetti.

- `room.js`: le regole (stanze, limiti, tetto giornaliero). `worker.js`: la versione per Cloudflare. `local.mjs`: la copia per le prove.
- La stanza si ricava dalla chiave segreta di chi ospita (`SHA-256`): conoscere la stanza permette di entrare, non di prenderne il posto.
- Tetto: 1.200.000 messaggi al giorno, circa 60.000 delle 100.000 richieste gratuite (20 messaggi contano una richiesta). Una partita con un solo ospite ne usa circa 6.000 all'ora. Finito il tetto si torna al solo collegamento diretto fino alle 00:00 UTC.

## Prove
`node tests/unit/relay.mjs` (copia locale) · `node tests/unit/relay.mjs wss://indirizzo` (servizio vero) · `python tests/friends_flow.py --open --blocked` (partite intere senza strada diretta) · `python tests/web_serve.py` (browser).

## Pubblicazione
Serve un account Cloudflare gratuito. Dalla cartella `relay/`:

    npx wrangler login
    npx wrangler deploy
    npx wrangler pages project create microvolution-relay --production-branch main
    npx wrangler pages deploy --cwd pages --branch main

Poi scrivere `wss://microvolution-relay.pages.dev` nel campo `relay` di `data/rooms.json`. Campo vuoto: il gioco usa solo il collegamento diretto e il browser gioca da solo.
