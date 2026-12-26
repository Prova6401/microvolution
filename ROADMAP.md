# Prossimi passi

## Subito
1. Provare l'APK su un telefono vero: fluidità del mare, comandi, proposta d'acquisto.
2. Partita tra amici tra due case diverse.

## Prima del Play Store
- Collegare Google Play Billing in `scripts/core/store.gd`, con verifica della ricevuta prima dell'accredito ([ECONOMY.md](ECONOMY.md)).
- Chiave di firma definitiva, scheda del negozio, informativa sulla privacy.

## Gioco
- Terzo stadio dopo il Leviatano: `data/stages.json` e `GameServer` gestiscono già più stadi; servono ambienti, prede e parti.
- Inviare meno dati con 16 giocatori nella stessa zona.

## Versione online
- Server sempre acceso e backend pubblico, schema Postgres, Dockerfile da provare ([docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)).

## Dipende da fuori
- Mac senza avvisi e iOS: account Apple Developer e un Mac.
- Windows senza avvisi: certificato di firma.
- Pagamenti su PC: da decidere.
