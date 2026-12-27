# Prossimi passi

## Subito
1. Provare la 0.6 su un telefono vero, Android e iPhone: comandi, fluidità nella barriera e nell'oceano, tacca e bordi.
2. "Gioca", "Raggiungi" e il passaggio dell'host tra due case diverse, anche con un telefono in rete mobile.
3. Avviare l'app su un Mac.

## Prima del Play Store
- Collegare Google Play Billing in `scripts/core/store.gd`, con verifica della ricevuta prima dell'accredito ([ECONOMY.md](ECONOMY.md)).
- Chiave di firma definitiva e scheda del negozio. L'informativa sulla privacy è in `site/privacy.html`.

## Gioco
- Tarare la velocità di crescita sulle partite vere, soprattutto oltre i 100.000 punti: ora è misurata solo con giocatori automatici.
- Inviare meno dati con 16 giocatori nella stessa zona.

## Rete
- Server sempre acceso e backend pubblico, schema Postgres, Dockerfile da provare ([docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)).

## Dipende da fuori
- Mac senza avvisi e iOS: account Apple Developer e un Mac.
- Windows senza avvisi: certificato di firma.
- Pagamenti su PC: da decidere.
