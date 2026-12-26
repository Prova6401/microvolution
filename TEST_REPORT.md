# Rapporto delle prove

Versione 0.3.0, 26/12/2026. Windows 11, Ryzen 5 1600, GTX 1080, Godot 4.7.2. Qui c'è solo ciò che è stato eseguito.

## Batteria completa: `python tests/run_all.py`
Ultimo giro: 14 gruppi su 14 in 241 s.

| Gruppo | Cosa verifica | Esito |
|---|---|---|
| unit | regole, simulazione, salvataggi, stadi, economia | 1085 verifiche, 0 fallite |
| parity | stesse regole in Godot e nel backend | 1227 confronti, 0 differenze |
| translations | chiavi italiane e inglesi | nessuna mancante |
| backend | account, registro DNA, ricompense | 18 su 18 |
| net_smoke | server dedicato e collegamenti | 13 su 13 |
| security | client ostile, biglietti, bonus di gruppo | 15 su 15 |
| first_run | dal primo avvio alla prima partita, offline come primo tasto | 21 su 21 |
| match / touch | partita intera / comandi a tocco | 21 / 10 |
| sea | metamorfosi, caccia, mappa, morte, partenza dal mare | 22 su 22 |
| store | proposta d'acquisto su Android simulato, nulla su PC, nessun accredito | 11 su 11 |
| friends / friends_sea | tre giochi veri, cambio di host / amici in stadi diversi | 30 / 20 |
| online | due account, party, server dedicato, tutto in locale | 32 su 32 |

## Eseguibile finale (motore di rilascio)
- Primo avvio e mare: superati sulla versione definitiva.
- Partita, tocco e amici in stadi diversi con la rubrica Supabase vera: superati prima dell'ultimo ritocco ai tasti del menu.
- `store` non può girare sul motore di rilascio: la modalità Android simulata esiste solo nelle versioni di sviluppo.

## Pacchetti
- Windows: installato, avviato e disinstallato.
- Android: firma valida, archivio integro. Mac: archivio integro, due architetture. **Mai avviati su un telefono o su un Mac.**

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
