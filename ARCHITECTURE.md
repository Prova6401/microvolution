# Architettura

```
data/*.json ── Catalog ──┬─ SimWorld ── GameServer ══ Transport ══ GameClient ── WorldScreen + HUD
                         │                  │
                         │            AccountBridge (dispositivo, amici, backend)
                         └─ backend Node (stesse regole, controllate da parity.mjs)
```

| Cartella | Compito |
|---|---|
| `scripts/core` | Catalogo, profilo, impostazioni, lingue, scene, negozio |
| `scripts/gameplay/sim` | Simulazione pura, senza nodi né grafica: mondo, creature, cibo, eventi |
| `scripts/ai` | Bot e fauna |
| `scripts/networking` | Server, client, protocollo, trasporti, partite aperte e tra amici, passaggio dell'host, account e amici in rete |
| `scripts/creatures`, `scripts/evolution` | Progetto della creatura, forma, statistiche, editor |
| `scripts/gameplay/view` | Disegno del mondo, comandi, effetti |
| `scripts/ui` | Menu, pagine, HUD, componenti |
| `server/` | Avvio del server dedicato |
| `backend/` | Account, economia, amici, classifiche (Node, SQLite) |

## Simulazione
- 20 tick al secondo. Il client prevede il proprio movimento e corregge con lo stato del server; gli altri sono interpolati.
- Le creature lontane da tutti i giocatori avanzano a turno, con un passo più lungo (`lod` in `stages.json`).
- Nascite e rinnovi dei branchi sono distribuiti su più tick per evitare scatti.

## Più mondi
`GameServer.sims` contiene un `SimWorld` per stadio (cinque). Il successivo nasce quando qualcuno inizia la metamorfosi: la geometria si genera su un altro thread (`WorldDef.Job`), la popolazione a piccoli passi (`SimWorld.fill`). Il client prepara lo stesso mondo in parallelo con i dati dell'evento `ascend_begin`. I mondi senza giocatori si fermano.

`massa mostrata = massa simulata × scale`: ogni stadio lavora con numeri simili, così combattimento e movimento non cambiano comportamento.

## Vista
Vegetazione, rocce e fondale sono divisi in settori caricati attorno alla telecamera (`world_decor.gd`). Piante, cibo e acqua sono disegnati dagli shader in `assets/shaders`, senza immagini.
