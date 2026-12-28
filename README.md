# MICROVOLUTION

![Cinque creature, dalla goccia all'oceano](site/img/anteprima.jpg)

**[Gioca nel browser](https://gattomorto24.github.io/microvolution/play/)** · **[Sito](https://gattomorto24.github.io/microvolution/)** · **[Scarica la 0.8 per Windows, Android, Mac e Linux](https://github.com/gattomorto24/microvolution/releases/tag/v0.8.0)** · [English](#english)

Gioco di evoluzione acquatica di Crono Games Studio. Si costruisce una creatura pezzo per pezzo, la si fa crescere mangiando e le si cambia corpo ogni volta che l'acqua intorno non basta più: goccia, acque basse, costa, barriera, oceano. A ogni mondo nuovo si sceglie anche un carattere genetico, per sempre: sono 48. Da soli contro il computer, con chi sta giocando in quel momento o con gli amici. Gratis, in italiano e inglese.

Versione attuale: 0.8.0, con la genetica ([novità](CHANGELOG.md), [relazione tecnica](GENETIC_EVOLUTION_UPDATE_REPORT.md)). È una **beta**. Su un Mac e su un Linux veri non l'abbiamo mai avviata: [che cosa è stato provato e che cosa no](TEST_REPORT.md).

## Installare
| Sistema | File | Al primo avvio |
|---|---|---|
| Windows 10/11, 64 bit | `MICROVOLUTION-0.8.0-Windows-Setup.exe` | Se compare "PC protetto": Ulteriori informazioni, poi Esegui comunque |
| Android 7+ | `MICROVOLUTION-0.8.0-Android.apk` | Consentire l'installazione da questa origine |
| Mac Intel e Apple Silicon | `MICROVOLUTION-0.8.0-Mac.zip` | Impostazioni di Sistema, Privacy e sicurezza, Apri comunque |
| Linux 64 bit | `MICROVOLUTION-0.8.0-Linux.tar.gz` | Estrarre e avviare `MICROVOLUTION.x86_64` |
| iPhone, iPad, browser | [/play](https://gattomorto24.github.io/microvolution/play/) | Niente da installare. Solo contro i bot |
| iPhone e iPad, app | `MICROVOLUTION-0.8.0-iOS.ipa` | Senza firma: va firmata da sé, per esempio con [Sideloadly](https://sideloadly.io/) |

Per giocare insieme serve la stessa versione. Il collegamento è diretto tra i giocatori: chi gioca con te può vedere il tuo indirizzo Internet ([privacy](https://gattomorto24.github.io/microvolution/privacy.html)).

## Avviare dal sorgente
Godot 4.7.2, GDScript tipizzato, renderer Compatibility. Aprire `project.godot` e premere F5. Non serve alcun servizio esterno: senza rete il gioco crea un profilo sul dispositivo.

## Prove
```
python tests/run_all.py              tutte, circa 7 minuti e mezzo (apre finestre di gioco)
python tests/run_all.py --headless   senza finestre
python tests/run_all.py unit1 sea    solo i gruppi indicati
```
Servono Python 3.12 e Node 24. `tools/gd.py` cerca Godot da solo o tramite la variabile `GODOT`.

## Documenti
| File | Contenuto |
|---|---|
| [GAME_DESIGN.md](GAME_DESIGN.md) | Regole, mondi, livelli, ambienti |
| [ECONOMY.md](ECONOMY.md) | DNA, esperienza, acquisti |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Come è diviso il codice |
| [NETWORKING.md](NETWORKING.md) | Rete, partite aperte e tra amici, account |
| [UI_DESIGN_SYSTEM.md](UI_DESIGN_SYSTEM.md) | Aspetto e componenti dell'interfaccia |
| [AGENTS.md](AGENTS.md) | Regole per chi modifica il progetto |
| [docs/BUILD.md](docs/BUILD.md) | Creare i pacchetti |
| [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) | Server dedicato e backend |
| [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) | Stato reale e limiti |
| [TEST_REPORT.md](TEST_REPORT.md) | Ultime prove eseguite e misure |
| [ROADMAP.md](ROADMAP.md) | Prossimi passi |

## Licenza
© 2026 Crono Games Studio, tutti i diritti riservati: il codice è pubblico per essere letto, non è a licenza libera ([LICENSE](LICENSE)). Il motore Godot è distribuito con [licenza MIT](installer/LICENZA_GODOT.txt).

## English
An aquatic evolution game by Crono Games Studio. Build a creature piece by piece, grow it by eating, and give it a new body every time the water around it becomes too small: droplet, shallows, coast, reef, ocean. Alone against the computer, with whoever is playing right now, or with friends. At each new world you also pick a permanent genetic trait, 48 in all. Ninety-eight real animals, from tardigrades to humpback whales, live alongside invented creatures. Free, in Italian and English.

This is a **beta**: we have never run it on a real Mac or Linux machine. [Download it here](https://github.com/gattomorto24/microvolution/releases/tag/v0.8.0) or [play in the browser](https://gattomorto24.github.io/microvolution/play/), alone against bots. Playing together requires the same version, and connections are direct: people in your match can see your Internet address. Found a bug? [Open an issue](https://github.com/gattomorto24/microvolution/issues), in English or Italian. The source is public to read, not under an open licence.
