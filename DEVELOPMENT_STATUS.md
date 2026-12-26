# Stato dello sviluppo

Versione 0.4.0 (26/12/2026). Giocabile da soli, con chiunque prema "Gioca" e tra amici.

Account, classifiche e partite aperte sono **attivi** sul progetto Supabase dal 26/12/2026.

## Completato e provato
- Primo avvio, editor, partita contro bot, evoluzione in partita, morte e rientro, missioni, salvataggi: prove automatiche che usano la vera interfaccia.
- Secondo stadio (mare): metamorfosi, caccia, mappa, morte e rientro, partenza diretta dal mare (`play_flow -- sea`).
- Proposta d'acquisto: presente con la modalità Android simulata, assente su PC, nessun accredito (`play_flow -- store`).
- Amici in stadi diversi: uno in mare, l'altro nella goccia, poi l'host esce (`python tests/friends_flow.py --sea`), anche con l'eseguibile finale e la rubrica Supabase vera.
- "Gioca" con tre giochi veri sullo stesso PC: il primo apre la partita, gli altri entrano, chi ospita esce e la partita continua, chi era uscito rientra (`python tests/friends_flow.py --open`), anche con l'eseguibile finale e Supabase vero (`--live --release`).
- Account: creazione, salvataggio, secondo dispositivo, progressi diversi, recupero, sessione scaduta, profilo truccato, cancellazione (`python tests/account_flow.py`), anche con l'eseguibile finale e Supabase vero (`--live --release`).
- Partite tra amici: tre giochi veri sullo stesso PC, uscita dell'host e chiusura di colpo (`python tests/friends_flow.py`).
- Eseguibile Windows finale: primo avvio, partita, tocco e partita tra amici con la rubrica Supabase vera (preset "Prove Windows", `python tests/friends_flow.py --live --release`).
- Installer Windows: installazione e disinstallazione.
- Database Supabase: tabelle chiuse alla chiave pubblica, dati inventati e tentativi ripetuti respinti (`python tests/cloud_abuse.py`).
- Server dedicato, backend, party e account online: provati in locale.

## Non ancora provato
- Partita aperta o tra amici tra due case diverse, tramite Internet; UPnP su un router reale; modalità Rivali con più persone.
- Prestazioni del mare su un telefono; proposta d'acquisto su un telefono vero.
- Audio dalle casse e controller reali.
- `backend/sql/postgres_001_init.sql` e i Dockerfile.

- **APK e app Mac**: creati e controllati come file (firma, architetture, contenuto), mai avviati su un telefono o un Mac.

## Rimandato
- Versione online vera (server sempre acceso e database): su richiesta, dopo la beta tra amici.

## Da fare
- Ottimizzare l'invio degli aggiornamenti con 16 giocatori. Il resto è in [ROADMAP.md](ROADMAP.md).

## Blocchi esterni
- Android: l'APK usa una chiave di prova; per il Play Store serve una chiave definitiva, custodita dal proprietario (cambiandola, chi ha la beta deve disinstallarla).
- Mac senza avvisi e iOS: servono un account Apple Developer e un Mac. Windows senza avvisi: serve un certificato di firma. Acquisti reali: servono le credenziali dei negozi; il punto da collegare è `Store.buy` in `scripts/core/store.gd`, con accredito solo dopo la verifica della ricevuta. I codici prodotto sono in `data/shop.json`.
