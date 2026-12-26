# MICROVOLUTION

Gioco di evoluzione acquatica di Crono Games Studio. Si costruisce una creatura pezzo per pezzo, si cresce in una goccia d'acqua e, a massa 300, si esce in mare. Da soli contro i bot, con chi sta giocando in quel momento o tra amici con un codice. Italiano e inglese.

- Motore: Godot 4.7.2, GDScript tipizzato, renderer Compatibility.
- Piattaforme pronte: Windows, Mac, Android. Preset presenti e non provati: Linux, iOS, Web.
- Stato reale, limiti e cose non provate: [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md).

## Avvio
Aprire `project.godot` con Godot 4.7.2 e premere F5. Non serve alcun servizio esterno: senza rete il gioco crea un profilo sul dispositivo e si gioca da soli.

## Prove
```
python tests/run_all.py              tutte, circa 5 minuti e mezzo (apre finestre di gioco)
python tests/run_all.py --headless   senza finestre, circa 40 secondi
```
Servono Python 3.12 e Node 24. `tools/gd.py` cerca Godot da solo o tramite la variabile `GODOT`.

## Documenti
| File | Contenuto |
|---|---|
| [GAME_DESIGN.md](GAME_DESIGN.md) | Regole, stadi, livelli, ambienti |
| [ECONOMY.md](ECONOMY.md) | DNA, esperienza, acquisti |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Come è diviso il codice |
| [NETWORKING.md](NETWORKING.md) | Rete, partite aperte e tra amici, account |
| [UI_DESIGN_SYSTEM.md](UI_DESIGN_SYSTEM.md) | Aspetto e componenti dell'interfaccia |
| [AGENTS.md](AGENTS.md) | Regole per chi modifica il progetto |
| [docs/BUILD.md](docs/BUILD.md) | Creare i pacchetti |
| [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) | Server dedicato e backend |
| [TEST_REPORT.md](TEST_REPORT.md) | Ultime prove eseguite e misure |
| [ROADMAP.md](ROADMAP.md) | Prossimi passi |
