# Rapporto delle prove

Versione 0.4.0, 26/12/2026. Windows 11, Ryzen 5 1600, GTX 1080, Godot 4.7.2. Qui c'è solo ciò che è stato eseguito.

## Batteria completa: `python tests/run_all.py`
Ultimo giro: 16 gruppi su 16 in 325 s. Dopo il giro sono cambiati solo due messaggi (uscita dall'account, cambio di host): rifatti `unit`, `translations`, `account` e `open`.

| Gruppo | Cosa verifica | Esito |
|---|---|---|
| unit | regole, simulazione, salvataggi, stadi, economia | 1125 verifiche, 0 fallite |
| parity | stesse regole in Godot e nel backend | 1227 confronti, 0 differenze |
| translations | chiavi italiane e inglesi | nessuna mancante |
| backend | account, registro DNA, ricompense | 18 su 18 |
| net_smoke | server dedicato e collegamenti | 13 su 13 |
| security | client ostile, biglietti, bonus di gruppo | 15 su 15 |
| first_run | dal primo avvio alla prima partita, solo nome utente come primo tasto | superato |
| match / touch | partita intera / comandi a tocco | superati |
| sea | metamorfosi, caccia, mappa, morte, partenza dal mare; "Gioca" senza rete parte da soli in meno di 6 s | superato |
| store | proposta d'acquisto su Android simulato, nulla su PC, nessun accredito | 11 su 11 |
| account | creazione, copia dei progressi, secondo dispositivo, progressi diversi, uscita, recupero, sessione scaduta, profilo truccato, cancellazione, classifica | superato |
| open | tre giochi premono "Gioca": uno ospita, due entrano, chi ospita esce, la partita continua, chi era uscito rientra | superato |
| friends / friends_sea | tre giochi veri, cambio di host / amici in stadi diversi | superati |
| online | due account, party, server dedicato, tutto in locale | 32 su 32 |

`account`, `open`, `friends` e `friends_sea` usano una copia locale di Supabase (`tests/cloud_mock.py`).

## Supabase vero
Installate il 26/12/2026 le funzioni di `supabase_accounts.sql` e `supabase_play.sql`; da allora provato attraverso Internet, sempre su questo PC:
- `python tests/account_flow.py --live`: 28 passaggi su 28, anche con `--release`.
- `python tests/friends_flow.py --open --live`: tre giocatori con il solo tasto "Gioca", cambio di host e rientro, anche con `--release`.
- `python tests/friends_flow.py --live --release`: tre amici con lo stesso codice, host chiuso di colpo.
- `python tests/cloud_abuse.py`: 20 su 20. Tabelle irraggiungibili, DNA ed esperienza inventati rifiutati, blocco dopo 10 password sbagliate, cinque "Gioca" simultanei nella stessa partita.

Dopo le prove il database non conteneva account né stanze di prova.

## Eseguibile finale (motore di rilascio)
- `account` e `open`: superati sulla versione definitiva 0.4.0, con la copia locale e con Supabase vero.
- Amici con la rubrica vera: superato con la 0.4.0. Primo avvio, mare, partita e tocco: superati con la 0.3.0, non ripetuti.
- `store` non può girare sul motore di rilascio: la modalità Android simulata esiste solo nelle versioni di sviluppo.

## Pacchetti
- Windows: installato, avviato e disinstallato.
- Android: firma valida, archivio integro. Mac: archivio integro, due architetture. **Verificati come file. Mai avviati su un telefono o su un Mac.**

## Prestazioni nel mare (GTX 1080, circa 35 creature in vista)
| Qualità | Fotogrammi/s | p99 | Simulazione, passo peggiore |
|---|---|---|---|
| bassa | 181 | 8,3 ms | 12,7 ms |
| media | 169 | 8,7 ms | 11,2 ms |
| alta | 173 | 8,3 ms | 9,8 ms |

## Crescita nel mare
Sei minuti di gioco automatico, tre diete: massa mostrata tra circa 1.950 e 2.600 (`tests/growth.tscn`).

## Prove instabili, da tenere d'occhio
- `security`: il bonus di gruppo falliva quando i due giocatori di prova stavano vicini senza mangiare (il bonus richiede compagni attivi). Corretto il comportamento dei giocatori di prova.
- `first_run` e `online`: il pilota automatico si bloccava contro i sassi. Ora li aggira; aggiunto il controllo che il cibo non sia sepolto nei sassi.
- `online`: una volta il clic su "Party" non è stato ricevuto. Causa probabile, non dimostrata: il fuoco passato a un'altra finestra a metà clic. Non si è ripetuto nei quattro giri successivi.

## Mai provato
APK su un telefono, app su un Mac, amici in case diverse, UPnP su un router reale, Rivali con più persone, audio dalle casse, controller, `postgres_001_init.sql`, Dockerfile.
