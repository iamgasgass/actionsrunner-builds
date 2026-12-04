# Build dell'IPA di Andarium (GitHub Actions)

`.github/workflows/build.yml` produce `Andarium.ipa` completa (runtime Android, frameworks GPU,
system image LineageOS dentro l'app), non firmata con certificato: firmata ad hoc con
`Andarium/Config/Andarium.entitlements`, pronta per SideStore / AltStore / TrollStore.

## Cosa serve

Un runner macOS con **Xcode 27+** (il progetto Andarium è nel formato JSON di Xcode 27 e il
deployment target è iOS 27.0). Default `xcode-27` (immagine GitHub in preview con Xcode 27.0–27.2; `macos-26` ha solo Xcode 26). Per la versione xlarge imposta la variabile `ANDARIUM_RUNNER` a `xcode-27-xlarge`.

Artifact prebuilt:

| Artifact | Nome atteso (da questo commit: vedi i file `accepted-*.env`) | Contenuto |
|---|---|---|
| Kernel Android (facoltativo: se manca viene compilato dal sorgente, ~1 h la prima volta, poi in cache) | `android-6.18-arm64-4k-order3-fix-d1` | `kernel-artifact.json`, `kernel/vmlinux`, ... |
| Artifact AOT (**sempre generato sul runner** dalla release Android con `tools/aot/release_artifact.py` e un `fsck.erofs` compilato con zstd, poi in cache; il runtime è configurato con `UML_AOT_MODE=ON` e lo staging verifica con `--aot-artifact` che l'AOT appartenga al sistema impacchettato) | `lineage24-mainline6.18-4k-20261201-los24-r33` | `artifact.json`, `blob.bin`, ... |
| Release LineageOS 24 (**obbligatoria**) | `lineage24-mainline6.18-4k-20261201-los24-r33` | `release-manifest.json`, `guest/system.img` (anche `.zst/.xz/.gz`), ... |

Facoltativi (se mancano vengono compilati dal sorgente e messi in cache, la prima volta 1-3 h):

- i prefissi `.build/dependencies/apple-gpu-vulkan-experiment/ios-device-arm64`,
  `.build/dependencies/ios-device-arm64/network`
  (usati solo se verificano contro `dependencies/manifest.tsv` di questo commit);
- oppure direttamente `.build/kernarium-xcframeworks` già impacchettato: salta runtime e dipendenze
  (il kernel allora non serve, è già dentro `KRuntime_Android_6_18_4K`).

## Come passarli

Archivi tar / tar.gz / tar.xz / tar.zst / zip / 7z, anche divisi in parti, con qualsiasi struttura
interna: il workflow li riconosce dal contenuto.

1. **Input `prebuilt`** di "Run workflow", oppure **variabile di repository `ANDARIUM_PREBUILT`**:
   ```
   https://example.com/kernel.tar.zst https://example.com/android.tar.zst
   https://host/a.tar.zst.001+https://host/a.tar.zst.002      # parti di un unico archivio
   gh-release:OWNER/REPO@prebuilt-1                           # tutti gli asset di una release
   gh-release:OWNER/REPO@prebuilt-1/android.tar.zst.*         # solo alcuni
   ```
   Per una repo privata aggiungi il secret `PREBUILT_TOKEN` (token con lettura su quella repo).
2. **Niente di tutto questo:** il workflow cerca da solo, tra le release della tua repo e poi di
   `imxieyi/Kernarium` (variabile `ANDARIUM_UPSTREAM` per cambiarla), gli asset il cui nome (o il
   tag della release) contiene gli ID accettati sopra (`order3-fix-d1`, `20261201-los24-r33`).
3. **Cartella `prebuilt/`** nella repo (archivi o cartelle già estratte). Attenzione: GitHub rifiuta
   file > 100 MB e `.gitignore` esclude `*.img`, quindi per la system image usa il punto 1.

Preparazione sul Mac che ha gli artifact:

```sh
tar -C .build/kernel/artifacts -cf - android-6.18-arm64-4k-order3-fix-d1 | zstd -19 -T0 -o kernel.tar.zst
tar -C .build/android/releases -cf - lineage24-mainline6.18-4k-20261201-los24-r33 | zstd -19 -T0 --long=31 -o android.tar.zst
split -b 1900m -d -a 3 android.tar.zst android.tar.zst.      # un asset di release deve stare sotto i 2 GiB
gh release create prebuilt-1 kernel.tar.zst android.tar.zst.0* --repo OWNER/REPO
```

poi `ANDARIUM_PREBUILT = gh-release:OWNER/REPO@prebuilt-1`.

## Risultato

- Artifact del workflow `Andarium-<versione>-<build>-Release` con `Andarium.ipa` e lo SHA-256.
- Con `release: true` (o un push di tag `v1.0`) anche una GitHub Release; se l'IPA supera 2 GiB viene
  pubblicata in parti: `cat Andarium.ipa.0* > Andarium.ipa`.

runtime App Store con tutti i controlli del bundle; un'immagine Android "unsigned proof" è accettata
solo con `Release`), `xcode` (versione precisa), `rebuild_dependencies` (ignora la cache).

Input utili: `configuration` (`Release` = la build distribuita, con l'opzione JIT; `Debug`), `xcode`
(versione precisa), `rebuild_dependencies` (ignora la cache). Upstream ha tolto le configurazioni
AppStore e TestFlight: un'immagine Android "unsigned proof" viene preparata in ogni configurazione
(solo un archive la rifiuterebbe).

## Fork di Kernarium: aggiornamento e IPA automatici

Con `.github` sul branch predefinito (`main`) di un fork di `imxieyi/Kernarium`:

- `sync-upstream.yml` ogni 6 ore (e da "Run workflow") fa "Sync fork" con l'upstream tramite l'API di GitHub
  (fast-forward, o un merge accanto a `.github`, che l'upstream non ha, quindi senza conflitti) e, se è arrivato
  qualcosa di nuovo, avvia `build.yml` con `release`: l'IPA viene pubblicata sulla release
  `andarium-<versione>-<build>` (sostituita se la stessa versione viene ricostruita da un commit più nuovo).
  "Run workflow" con `build` costruisce anche senza novità.
- Un push sul branch predefinito (anche un "Sync fork" fatto a mano dalla pagina del fork) costruisce e pubblica
  allo stesso modo.
- Una volta sola: nella scheda **Actions** del fork premi "I understand my workflows, go ahead and enable them"
  (GitHub disattiva le Actions e le pianificazioni nei fork finché non le abiliti), poi apri "Sync upstream" ed
  eventualmente "Enable workflow".
- GitHub sospende le pianificazioni di una repo pubblica dopo 60 giorni senza attività; i merge dall'upstream
  contano come attività.
- Variabile `ANDARIUM_UPSTREAM` per seguire un'altra repo (deve essere quella da cui il fork deriva).

