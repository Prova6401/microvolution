# Prossimi passi

## Subito
1. Aggiornare la funzione dei salvataggi su Supabase ([docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)): la 0.8.0 è pubblicata e salva, ma il servizio non controlla ancora i caratteri genetici.
2. Provare la 0.8.0 su telefoni veri, Android e iPhone: partita aperta con uno sui dati mobili, comandi, fluidità nella barriera e nell'oceano.
3. Pubblicare il punto di appoggio (`relay/`): senza, due telefoni entrambi sui dati mobili non si collegano. Il gioco ne legge l'indirizzo dal database, quindi si accende senza una versione nuova.
4. Avviare l'app su un Mac.

## Prima del Play Store
- Collegare Google Play Billing in `scripts/core/store.gd`, con verifica della ricevuta prima dell'accredito ([ECONOMY.md](ECONOMY.md)).
- Chiave di firma definitiva e scheda del negozio. L'informativa sulla privacy è in `site/privacy.html`.

## Gioco
- Guardare nelle partite vere se gli animali veri rendono Barriera e Oceano più duri: i solitari hanno un attacco del 25% più alto e circa il 10% di vita in meno rispetto alle creature inventate.
- Bilanciare i 48 caratteri sulle partite vere: ora sono misurati solo con giocatori automatici. I primi da guardare nell'Oceano sono Necrofago opportunista (+30%) e il genoma "luce" dell'erbivoro (+37%).
- Tarare sulle partite vere quanto dura ogni mondo e quanto cibo c'è: ora è misurato solo con giocatori automatici.
- Inviare meno dati con 16 giocatori nella stessa zona.

## Rete
- Server sempre acceso e backend pubblico, schema Postgres, Dockerfile da provare ([docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)).

## Dipende da fuori
- Mac senza avvisi e iOS: account Apple Developer e un Mac.
- Windows senza avvisi: certificato di firma.
- Pagamenti su PC: da decidere.
