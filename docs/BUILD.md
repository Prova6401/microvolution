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

## iPhone e iPad (test nativi, senza Xcode sul computer locale)

Il workflow manuale [Microvolution iOS (IPA senza firma)](https://github.com/gattomorto24/microvolution/actions/workflows/build-ios.yml) usa un runner macOS 26 con Xcode 26.6 (SDK iOS 26) e Godot 4.7.2, scaricato dalla release ufficiale e verificato tramite SHA-256. Modifica il preset iOS solo nella copia temporanea di CI, genera il progetto Xcode, compila per iPhoneOS ARM64 senza firma e prepara l'artifact `MICROVOLUTION-iOS-unsigned`. Non servono segreti Apple in GitHub, né si modificano gli altri preset.

1. Aprire Actions, selezionare il workflow e premere Run workflow sul ramo main.
2. A compilazione riuscita, scaricare l'artifact ZIP ed estrarre `MICROVOLUTION.ipa`.
3. Firmare e installare l'IPA tramite [Sideloadly](https://sideloadly.io/) con il proprio account Apple. Con un account gratuito, la firma normalmente va rinnovata ogni sette giorni.

**Stato:** la compilazione riesce. Ultimo IPA: 0.8.0, prodotto il 28/12/2026 dal fork `Prova6401/microvolution` ([run 52356709525](https://github.com/Prova6401/microvolution/actions/runs/52356709525)). Se GitHub non trova un `macos-26-intel` libero annulla dopo 15 minuti ("not acquired by Runner"): scegliere `macos-26`, che funziona. Il repository originale ha un blocco di fatturazione su GitHub Actions: per una versione nuova si aggiorna il fork (Sync fork) e si avvia il workflow da lì. Prima di dichiarare iOS supportato occorre ottenere l'IPA, installarlo su un dispositivo reale e verificare avvio, safe area, touch, grafica, rete, sospensione e salvataggi. Il renderer del progetto non è stato cambiato.

Al cambio di versione Godot, aggiornare anche `GODOT_VERSION` e i due checksum nel workflow, prendendoli dalla release ufficiale.
