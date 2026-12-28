# Stato dello sviluppo

Versione 0.9.0 (28/12/2026). Giocabile da soli, con chiunque prema "Gioca" e tra amici, in cinque mondi.

Account, classifiche, partite aperte e lista amici sono **attivi** sul progetto Supabase dal 26/12/2026.

## Completato e provato
- **Animali veri e simili (0.9):** 98 specie, 58 parti, 14 livree, modelli nell'editor, regola dei simili e del Cannibale. Prove `g_species`, `g_kin`, `g_dwellers`; tutte le specie guardate una per una.
- **Genetica (0.8):** 48 caratteri permanenti, scelta nella metamorfosi, recupero delle scelte per i profili della 0.7, pagina Genoma, indicatori, mutazioni visibili, ambiente, carcasse, nutrienti, filtrazione, fotosintesi, concorrenti con un genoma. Dettagli, valori e misure in [GENETIC_EVOLUTION_UPDATE_REPORT.md](GENETIC_EVOLUTION_UPDATE_REPORT.md).
- Razze, attacco e vita in numeri, colpo potente, potenziamenti legati al livello, campo visivo, grandezza vera, skin (prove unitarie, `play_flow -- first_run` e `match`, immagini guardate su schermo da telefono e da PC).
- Primo avvio, editor, partita contro il computer, evoluzione in partita, morte e rientro, missioni, salvataggi: prove automatiche che usano la vera interfaccia.
- Cinque mondi: passaggio dall'uno all'altro con cambio di corpo obbligatorio, caccia, mappa, morte e rientro, partenza diretta da un mondo già raggiunto (`play_flow -- sea`).
- Stesso mondo calcolato da Windows e dal motore del browser: 25 confronti su 25 (`tests/worlds.py`).
- Proposta d'acquisto: presente con la modalità Android simulata, assente su PC, nessun accredito (`play_flow -- store`).
- "Gioca" con tre giochi veri sullo stesso PC, passaggio dell'host con posizione e massa conservate, rientro (`python tests/friends_flow.py --open`), anche con l'eseguibile finale e Supabase vero (`--live --release`).
- Lista amici: codice, richiesta, accettazione, presenza, "Raggiungi" (`python tests/friends_flow.py --mates`), anche con `--live --release`.
- Amicizia e party chiesti in partita, tre giochi veri: richiesta, avviso, risposta senza uscire, chi non ha un account, party unito dopo l'uscita di chi ospita (`friends_flow.py --asks`).
- Comandi a tocco nella finestra di un iPhone in orizzontale, con tacca e bordi: menu, leva, due dita, morso, avviso, mappa, disposizione dei comandi, editor (`play_flow -- touch`). Impaginazione controllata a occhio anche per telefoni più piccoli e tablet.
- Eventi, sfide, potenziamenti, crescita senza limite, classifica unica, creature di altri stadi solo sullo sfondo: prove unitarie.
- Partite private tra amici, uscita dell'host e chiusura di colpo, amici in mondi diversi (`python tests/friends_flow.py`, `--sea`).
- Account: creazione, salvataggio, secondo dispositivo, progressi diversi, recupero, sessione scaduta, profilo truccato, cancellazione (`python tests/account_flow.py`), anche con `--live --release`.
- Versione per il browser su `/play`: primo avvio, scrittura, editor, partita a tocco, salvataggi, avvio senza rete, nel motore Chromium.
- Reti che rifiutano il collegamento diretto e partite tra browser e PC, attraverso il punto di appoggio locale (`friends_flow.py --blocked`, `tests/web_serve.py`).
- Telefono sui dati mobili (rete che cambia porta a ogni destinazione), come ospite e come chi ospita, su una rete simulata (`friends_flow.py --mobile=b`, `--mobile=a`). Con la 0.6.0 la stessa prova fallisce come sull'iPhone dell'autore.
- Passaggio tra i mondi con regioni, luoghi e sfide; vita, cibo ed eventi sparsi nella mappa (prove unitarie `passage`, `scattered`, `border`).
- Installer Windows: installazione, avvio e disinstallazione.
- Database Supabase: tabelle chiuse alla chiave pubblica, dati inventati e tentativi ripetuti respinti (`python tests/cloud_abuse.py`).
- Server dedicato, backend, party e account online: provati in locale.

## Non ancora provato
- Il collegamento da una rete mobile vera e il permesso "Rete locale" su un iPhone vero.
- Due telefoni tutti e due sui dati mobili: serve il punto di appoggio.
- La 0.8 su un telefono vero: tutte le prove a tocco sono simulate su questo PC.
- `/play` su un iPhone vero e con Safari.
- Il punto di appoggio su Cloudflare: provato solo in locale, non ancora pubblicato.
- Partita aperta o tra amici tra due case diverse, tramite Internet; UPnP su un router reale; modalità Rivali con più persone.
- Prestazioni e passaggio tra i mondi su un telefono; proposta d'acquisto su un telefono vero.
- Telefono e PC nella stessa partita.
- Audio dalle casse e controller reali.
- `backend/sql/postgres_001_init.sql`, `postgres_003_genetics.sql` e i Dockerfile.
- La funzione `mv_acc_save` aggiornata, sul progetto Supabase vero: provata solo con la copia locale (`tests/cloud_mock.py`).

- **APK e app Mac**: creati e controllati come file (firma, architetture, contenuto), mai avviati su un telefono o un Mac.

## Rimandato
- Versione online vera (server sempre acceso e database): su richiesta, dopo la beta tra amici.

## Da fare
- Eseguire `backend/sql/supabase_accounts.sql` sul progetto Supabase: fino ad allora i salvataggi della 0.8 funzionano, ma il servizio non controlla i caratteri genetici.
- Ottimizzare l'invio degli aggiornamenti con 16 giocatori. Il resto è in [ROADMAP.md](ROADMAP.md).

## Blocchi esterni
- Android: l'APK usa una chiave di prova; per il Play Store serve una chiave definitiva, custodita dal proprietario (cambiandola, chi ha la beta deve disinstallarla).
- Mac senza avvisi e iOS: servono un account Apple Developer e un Mac. Windows senza avvisi: serve un certificato di firma. Acquisti reali: servono le credenziali dei negozi; il punto da collegare è `Store.buy` in `scripts/core/store.gd`, con accredito solo dopo la verifica della ricevuta. I codici prodotto sono in `data/shop.json`.
