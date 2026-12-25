# Stato dello sviluppo

Versione 0.2.0 (25/12/2026). Giocabile da soli e tra amici (API dati di Supabase attiva).

## Completato e provato
- Primo avvio, editor, partita contro bot, evoluzione in partita, morte e rientro, missioni, salvataggi: prove automatiche che usano la vera interfaccia.
- Partite tra amici: tre giochi veri sullo stesso PC, uscita dell'host e chiusura di colpo (`python tests/friends_flow.py`).
- Eseguibile Windows finale: primo avvio, partita, tocco e partita tra amici con la rubrica Supabase vera (preset "Prove Windows", `python tests/friends_flow.py --live --release`).
- Installer Windows: installazione e disinstallazione.
- Funzioni delle stanze sul database Supabase, eseguite con il ruolo pubblico `anon` dall'editor SQL.
- Server dedicato, backend, party e account online: provati in locale.

## Non ancora provato
- Partita tra amici tra due case diverse, tramite Internet; UPnP su un router reale; modalità Rivali con più persone.
- Audio dalle casse e controller reali.
- `backend/sql/postgres_001_init.sql` e i Dockerfile.

- **APK e app Mac**: creati e controllati come file (firma, architetture, contenuto), mai avviati su un telefono o un Mac.

## Rimandato
- Versione online vera (server sempre acceso e database): su richiesta, dopo la beta tra amici.

## Da fare
- Ottimizzare l'invio degli aggiornamenti con 16 giocatori e misurare le prestazioni per profilo di qualità (`tests/perf.tscn`).
- Documenti mancanti: AGENTS, ROADMAP, ARCHITECTURE, GAME_DESIGN, ECONOMY, UI_DESIGN_SYSTEM, TEST_REPORT, README, DEPLOYMENT.

## Blocchi esterni
- Android: l'APK usa una chiave di prova; per il Play Store serve una chiave definitiva, custodita dal proprietario (cambiandola, chi ha la beta deve disinstallarla).
- Mac senza avvisi e iOS: servono un account Apple Developer e un Mac. Windows senza avvisi: serve un certificato di firma. Acquisti reali: servono le credenziali dei negozi.
