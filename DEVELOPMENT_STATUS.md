# Stato dello sviluppo

Progetto **in pausa** dal 25/12/2026, su richiesta. Versione 0.1.0, non ancora giocabile dall'inizio alla fine.

## Completato e provato
- Dati di gioco, creature procedurali, simulazione, server autoritativo, backend (ultimo esito: backend 17/17, prova di rete con 4 client reali 13/13).
- Kit grafico "Aquatic Glass", 105 icone, 43 file audio (audio controllato solo come file, non ancora ascoltato in gioco).
- Editor delle creature: quattro pagine (corpo, attacco, colori, motivi) aperte e controllate a schermo.

## Scritto ma non provato
- Editor: trascinamento, salvataggio, acquisto delle parti, disposizione touch, controller.
- Avvio con il video dello studio, filmato iniziale, prima configurazione.
- Menu principale e le nove pagine (gioca, creature, evoluzione, missioni, amici, party, negozio, profilo, impostazioni). La prima prova a schermo è stata interrotta dalla pausa: nessun esito.
- Profilo offline, account online dal gioco, party e amici dal gioco.

## Mancante
- Schermata di gioco (`scripts/gameplay/view/world_screen.gd` è un segnaposto vuoto): mondo, HUD, mappa, comandi, tutorial, evoluzione in partita, sandbox.
- Test automatici completi e misura delle prestazioni, preset di esportazione, schema PostgreSQL, Docker, resto della documentazione.

## Correzioni già individuate, da applicare per prime
1. Missioni di gruppo: nei dati la categoria si chiama `party`, mentre `missions_page.gd` e `party_page.gd` cercano `group`, quindi non compaiono. Serve anche il testo `MCAT_PARTY`.
2. Il testo sulla password dice 10 caratteri (`ACC_PASSWORD_HINT`, `ERR_PASSWORD`), ma il backend ne richiede 8.
3. `tools/loc.py check` segnala per errore il prefisso `SET_ACT_`.
4. In `project.godot` e nei test ricontrollare il benchmark: il cibo nel mondo è passato da 900 a 2400 e le prestazioni non sono state rimisurate.

## Per riprendere
1. Applicare le correzioni qui sopra.
2. Fotografare le pagine del menu: `python tools/gd.py --limit 100 --shot -- res://tests/visual_screens.tscn -- menu:play menu:creatures` (immagini in `tests/output/`).
3. Scrivere la schermata di gioco.

## Blocchi esterni
- Eseguibili veri: servono i modelli di esportazione di Godot 4.7.2 (da scaricare, con autorizzazione).
- Android: mancano Java e Android SDK. iOS e macOS: servono certificati Apple. Acquisti reali: servono le credenziali dei negozi.
