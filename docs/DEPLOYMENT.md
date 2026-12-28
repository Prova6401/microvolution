# Server dedicato e backend

Rimandato: nella beta le partite sono ospitate dai giocatori e non richiedono server. I file seguenti sono pronti ma **i Dockerfile e lo schema Postgres non sono mai stati eseguiti**. Server dedicato e backend sono provati solo in locale.

1. Copiare `.env.example` in `.env` e compilare almeno `MV_SERVER_SECRET` (casuale e lungo). Non salvarlo nel repository.
2. `docker compose -f deploy/docker-compose.yml up --build`
3. Porte: 24560 UDP (gioco), 24561 TCP (WebSocket), 24570 TCP (backend). In pubblico il backend e il WebSocket vanno dietro HTTPS.
4. Client: indirizzo del backend nella variabile `MV_BACKEND_URL` o nell'impostazione `backend_url`.

Copie di sicurezza: il volume `db` contiene account ed economia. Client e server devono avere la stessa versione di protocollo.

## Supabase (rubrica, account, classifiche)
Nell'editor SQL del progetto eseguire in ordine, una volta: `backend/sql/supabase_rooms.sql`, `supabase_accounts.sql`, `supabase_play.sql`, `supabase_friends.sql`. Sul progetto attuale sono già attivi, ma `supabase_accounts.sql` è cambiato con la 0.8 (genoma nel profilo) e **la versione nuova non è ancora stata eseguita lì**: finché non lo si fa il gioco salva lo stesso, senza il controllo sul genoma. Si possono rieseguire senza perdere dati; l'editor avvisa di "operazioni distruttive" per le cancellazioni scritte dentro le funzioni. Dopo ogni modifica: `python tests/cloud_abuse.py`.

Con il piano gratuito Supabase mette in pausa i progetti senza attività per una settimana: i dati restano, ma va riattivato dal pannello. Nel frattempo il gioco funziona da soli.
