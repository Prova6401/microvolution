# Server dedicato e backend

Rimandato: la beta usa le partite tra amici, che non richiedono server. I file seguenti sono pronti ma **i Dockerfile e lo schema Postgres non sono mai stati eseguiti**. Server dedicato e backend sono provati solo in locale.

1. Copiare `.env.example` in `.env` e compilare almeno `MV_SERVER_SECRET` (casuale e lungo). Non salvarlo nel repository.
2. `docker compose -f deploy/docker-compose.yml up --build`
3. Porte: 24560 UDP (gioco), 24561 TCP (WebSocket), 24570 TCP (backend). In pubblico il backend e il WebSocket vanno dietro HTTPS.
4. Client: indirizzo del backend nella variabile `MV_BACKEND_URL` o nell'impostazione `backend_url`.

Copie di sicurezza: il volume `db` contiene account ed economia. Client e server devono avere la stessa versione di protocollo.

La rubrica delle stanze tra amici è già attiva su Supabase con `backend/sql/supabase_rooms.sql`.
