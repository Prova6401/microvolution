# Regole per chi modifica il progetto

1. **I numeri stanno in `data/*.json`.** Il codice li legge con `Catalog`. Il backend (`backend/src/rules.js`) applica le stesse regole: dopo ogni modifica eseguire `node tests/unit/parity.mjs`.
2. **Il server decide.** Client e interfaccia mostrano e chiedono. Mai fidarsi di massa, DNA, esperienza o posizione inviati dal client.
3. **Un solo percorso.** Offline, amici e server dedicato usano gli stessi `SimWorld`, `GameServer` e `GameClient`; cambia solo il `Transport`.
4. **Testi solo tramite chiavi** in `locale/strings.csv`: `python tools/loc.py add` (righe `CHIAVE|italiano|inglese`), poi `python tools/loc.py check`.
5. **Interfaccia solo con i componenti di `UI`**, mai controlli Godot con lo stile predefinito.
6. **Niente segreti nel codice.** Nel client c'è solo la chiave pubblica della rubrica delle stanze.
7. **Niente acquisti finti.** `Store.buy` dichiara che i pagamenti non sono attivi finché non lo saranno davvero.
8. **Cambia il formato di rete?** Aumentare `net/protocol` in `data/balance.json` e `VERSION` in `protocol.gd`.
9. **Generazione del mondo:** `WorldDef.generate` deve restare deterministica e senza stato condiviso, perché gira anche su un altro thread e client e server devono ottenere lo stesso risultato.
10. **Dire "provato" solo di ciò che è stato eseguito**, e scriverlo in `TEST_REPORT.md`.

## Attrezzi
- `python tools/gd.py [--limit N] [--shot] -- res://scena.tscn -- argomenti`: avvia una scena; `--shot` apre la finestra, serve per le immagini.
- `tests/play_flow.tscn`: gioca attraverso l'interfaccia con tasti, clic e tocchi. Una finestra alla volta: chi perde il fuoco perde i tasti premuti.
- `tests/cloud_mock.py`: copia locale di Supabase usata da `friends_flow.py` e `account_flow.py`. Avvia anche il punto di appoggio locale (`relay/local.mjs`). Se cambia un file in `backend/sql/`, cambiare anche questa. Le altre prove non raggiungono mai Supabase, tranne `cloud_abuse.py` e le opzioni `--live`.
- `python tests/friends_flow.py --open --blocked`: partite tra reti che rifiutano il collegamento diretto; con `--no-relay` devono fallire. Con `--mobile=b` il giocatore B è su una rete mobile simulata (`tests/carrier.py`): deve entrare anche con `--no-relay`; `--mobile=a` è chi ospita, `--near` dà porte vicine tra loro invece che a caso. `python tests/web_serve.py`: il gioco nel browser con i servizi locali.
- `tests/visual_screens.tscn`, `tests/visual_creatures.tscn`: immagini in `tests/output/`.
- `tests/unit/genes.tscn`: prove della genetica (`genes1`–`genes3` in `run_all.py`). `play_flow -- genes`: un profilo della 0.7 recupera le scelte, muore, tiene i caratteri.
- `python tests/builds.py traits|late|combos|idle`: quanto rende ogni carattere, da solo o in genomi completi. `tests/chase.tscn`: chi è grande raggiunge chi scappa? (argomenti: caratteri di chi insegue, di chi scappa, mondo; ambiente `STRIDE`, `INERTIA`).
- `visual_screens.tscn -- genes:<mondo>`, `genome:<caratteri>`, `traits:<mondo>,<bioma>,<caratteri>`; `visual_creatures.tscn -- genes carn` e `foods`: immagini della genetica.
- Un animale vero si aggiunge in `data/species.json` (formato in `scripts/creatures/species.gd`), con il testo `SPECIES_*`; una parte con una forma nuova in `scripts/creatures/anatomy.gd`. `visual_creatures.tscn -- species N` e `anatomy N`: venti per pagina, con il nome. `visual_screens.tscn -- folk:<mondo>,<bioma>,<specie>`: nei panni di quell'animale, accanto a un simile. Prove: `genes.tscn -- g_species g_kin g_dwellers`.
- Un carattere nuovo si aggiunge in `data/genetics.json`, con i testi `GENE_*` e l'icona di `tools/gene_icons.py`.
- `tests/duel.tscn`: vita, attacco e durata degli scontri per mondo e razza (`UPS=30` per i potenziamenti). `tests/growth.tscn` accetta la razza (`nuovo-herb`), `UPS` e `GENES`.
- `tests/spikes.tscn` (picchi della simulazione), `tests/perf.tscn` (fotogrammi), `tests/growth.tscn` (durata dei mondi: il pilota 2 esplora e va alle sfide), `tests/spread.tscn` (quanta vita e quanto cibo si vedono, quanto sono lontane le sfide).
- `python tests/run_all.py unit3 sea`: solo i gruppi indicati. `python tests/worlds.py`: stesso mondo su motori diversi. `tests/quit.tscn`: uscita pulita.
- `TestKit.veteran(mondo)` (`tests/kit.gd`): profilo e corpo adatti a un mondo avanzato.
- Con `--live` ogni prova crea account veri: al massimo 12 registrazioni all'ora per rete, e un giro interrotto li lascia nel database.
- `python tools/site_logo.py` e `python tools/site_media.py`: logo e immagini del sito (`site/`), prese dal gioco.
- `python tools/build_web.py`: versione per il browser (`builds/web`) e sito completo da provare (`builds/sito`). La pagina è `site/play/index.html`.
- `python tools/publish_site.py`: pubblica `site/` e il gioco di `builds/web` in `/play` (ramo `gh-pages`, letto da GitHub Pages). GitHub Actions non è usabile su questo account, quindi niente flussi automatici.
