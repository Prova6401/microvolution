# Economia

Tutti i valori sono in `data/balance.json`, `data/parts.json` e `data/shop.json`.

- **DNA iniziale:** 2.000, una volta sola per profilo.
- **Si guadagna** con missioni, obiettivi, livelli (30 + 5 per livello), scoperta di un ambiente (100), uccisioni (5–80 secondo la massa), prede ingoiate, sopravvivenza (4 al minuto), metamorfosi (150).
- **Limiti:** oltre 900 DNA in una partita la resa scende al 35%. Uccidere di nuovo la stessa creatura entro 5 minuti rende il 25%, un compagno di squadra nulla.
- **Si spende** per sbloccare parti, motivi, materiali e specializzazioni. Uno sblocco è permanente.
- **Registro:** ogni movimento è scritto con una causale e una chiave che impedisce di accreditarlo due volte. Il saldo lo calcola chi custodisce il profilo (server o dispositivo), mai la schermata di gioco.
- **Livelli:** 1–100, esperienza richiesta `80 × livello^1,55`.

Nel profilo offline e tra amici i dati stanno sul dispositivo del giocatore: chi vuole barare con il proprio può farlo. Le classifiche vere richiedono la versione online.

## Acquisti con denaro reale
Solo Android (`scripts/core/store.gd`). Quando mancano DNA o livelli, editor, albero evolutivo e negozio propongono i pacchetti adatti; premendo "Compra" il gioco dichiara che i pagamenti non sono attivi, senza addebiti né accrediti. Su PC e Mac la proposta non esiste.

Per attivarli: creare in Play Console i prodotti con i codici di `data/shop.json`, collegare Google Play Billing in `Store.buy`, verificare la ricevuta prima di accreditare e registrare l'accredito con il codice dell'ordine. Nessuna cassa a sorpresa.
