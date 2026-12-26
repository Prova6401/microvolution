# Creare i pacchetti

Serve Godot 4.7.2 con i modelli di esportazione ufficiali. Strumenti in `../Microvolution_strumenti` (fuori dal repository): Java 17, build-tools Android 36, chiave di prova, dati di Godot separati per Android.

| Pacchetto | Preset | Uscita |
|---|---|---|
| Windows | `Windows Desktop`, poi `ISCC.exe installer/microvolution.iss` (Inno Setup 6) | `builds/installer/` |
| Mac | `macOS` (firma ad hoc, universale) | `builds/macos/` |
| Android | `Android` (arm64 e armv7) | `builds/android/` |
| Browser (`/play` nel sito) | `Web`, con `python tools/build_web.py` | `builds/web/`, sito di prova in `builds/sito/` |
| Confronto dei mondi tra piattaforme | `Prove Web`, con `python tests/worlds.py export` e poi `serve` | `builds/prove_web/` |
| Prova del motore finale | `Prove Windows`: parte dai test invece che dal gioco | `builds/prove/` |

Comando: `godot --headless --path . --export-release "<preset>" <file>`.

Per Android servono `APPDATA=../Microvolution_strumenti/godot_dati` e le variabili `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER`, `_PASSWORD`.

Prima di ogni pubblicazione aumentare `config/version` (project.godot), le versioni e `version/code` in `export_presets.cfg`, e `Version` in `installer/microvolution.iss`. Le partite tra amici richiedono la stessa versione per tutti.

Le icone si rigenerano con `python tools/gd.py -- -s res://tools/make_icons.gd`.
