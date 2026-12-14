# Shortcut Signer per iOS

App iOS (SwiftUI, iOS 17+) che **firma i file `.shortcut`** dall'iPhone e li restituisce pronti da aggiungere
a Comandi o da inviare come allegato. Due metodi di firma:

- **Server** (predefinito, senza Mac): un server gratuito su Render che firma su Linux con
  [shortcut-sign](https://github.com/0xilis/shortcut-sign), usando la chiave del tuo Apple ID — vedi
  [`server/`](server/README.md).
- **Mac-runner**: `shortcuts sign` su un Mac collegato a iCloud, registrato come runner self-hosted di GitHub.

Include anche l'esecutore di workflow GitHub Actions su cui si basa (schede **Progetti** ed **Esecuzioni**):
importa uno zip con una repository e ne esegue i workflow sui runner di GitHub, con log e artifact.

Interfaccia **Liquid Glass**: vetro nativo `glassEffect` su iOS 26+, materiale come ripiego su iOS 17–25.
Aspetto **Sistema / Chiaro / Scuro** (Impostazioni → Aspetto). Nessuna libreria di terze parti.

Bundle ID: `com.iamgasgass.shortcutsigner`.

## Perché serve una chiave Apple ID

iOS importa solo Shortcut firmati, e la firma è legata a un Apple ID. Qualsiasi metodo ha bisogno delle
credenziali di firma di **un** Apple ID:

- il **server** le riceve una volta nelle variabili d'ambiente (vedi [`server/README.md`](server/README.md));
- il **Mac-runner** le prende dall'iCloud del Mac. `shortcuts sign` sui Mac ospitati da GitHub
  (`macos-latest`) fallisce perché quei Mac non hanno iCloud (verificato):

  ```
  Error: In order to do this, you must be signed into iCloud.
  Error: Shortcuts are shared using iCloud. To share this shortcut, sign in to iCloud first.
  ```

  perciò il Mac-runner deve essere **self-hosted**: un Mac con iCloud registrato sul repository
  (Settings → Actions → Runners → New self-hosted runner → macOS; `./config.sh` con etichette `self-hosted, macOS`,
  poi `./run.sh` dalla sessione utente). L'app ha una guida (Firma → Shortcut → *Come collegare il Mac come runner*).

Usa un repository **privato**.

## Uso

1. Apri un `.shortcut` non firmato da Mail, Messaggi, File… con **Apri in → Shortcut Signer** (l'app accetta gli
   Shortcut come allegato), oppure **Firma → +**. Va bene anche uno zip che contiene file `.shortcut`.
2. Scegli il metodo nella schermata dello Shortcut:
   - **Server**: configuralo una volta in **Impostazioni → Server di firma** (indirizzo e token del tuo servizio
     Render), poi tocca *Firma sul server*. È il percorso senza Mac.
   - **Mac-runner**: collega GitHub (**Impostazioni → Account GitHub**, token *classic* con scope `repo` e
     `workflow`), scegli repository, branch dedicato, etichette del runner e la modalità
     *Chiunque* (`--mode anyone`) o *Solo i miei contatti* (`--mode people-who-know-me`), poi *Firma*. L'app carica
     lo Shortcut con il workflow `.github/workflows/sign-shortcut.yml`, il push avvia la firma sul runner e l'app
     scarica l'artifact `shortcut-firmato`.
3. **Apri in Comandi / Condividi**: aggiungilo a Comandi, salvalo in File o invialo come allegato.

Il Mac-runner equivale a eseguire sul Mac:

```sh
shortcuts sign --mode anyone --input Nome.shortcut --output Nome-firmato.shortcut
```

Se la run resta in coda l'app avvisa che nessun runner con quelle etichette è online; se il log contiene
l'errore iCloud lo spiega.

## Come funziona il caricamento e il monitoraggio

- **Caricamento**: Git Data API, solo i file che GitHub non ha; commit con albero identico al contenuto
  preparato; la storia del branch non viene riscritta.
- **Avvio**: push del commit (oppure `workflow_dispatch` per i progetti che lo dichiarano).
- **Monitoraggio**: richieste condizionali con ETag, intervallo adattivo, ripresa dopo errori di rete e dopo
  il riavvio dell'app; notifica di fine in background.
- **Log, annotazioni e artifact** nella scheda Esecuzioni; annulla e riesegui.

## Costruire l'app (GitHub Actions)

Il workflow `.github/workflows/build.yml` usa l'immagine **`xcode-27`** di GitHub e seleziona la versione
stabile **più recente** di Xcode installata (oggi Xcode 27.2), genera il progetto con XcodeGen e produce
l'**IPA non firmato** (artifact `ShortcutSigner-unsigned-ipa`). Si avvia con un push su `main`, una pull
request o manualmente (workflow_dispatch).

- Installa l'IPA con AltStore, SideStore, Sideloadly o TrollStore.
- Opzionale: IPA firmato con i secrets `BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD`,
  `BUILD_PROVISION_PROFILE_BASE64` (profilo per `com.iamgasgass.shortcutsigner`); un tag `v*` pubblica una Release.

Gli unit test (`Tests/ShortcutSignerTests`) non fanno parte della CI; si eseguono da Xcode (⌘U).

In locale su un Mac con l'Xcode più recente:

```bash
brew install xcodegen
xcodegen generate
open ShortcutSigner.xcodeproj
```

## Struttura

```
project.yml                     XcodeGen (nessun pacchetto esterno)
.github/workflows/build.yml     CI: IPA non firmato (+ firmato e release opzionali)
Sources/ShortcutSigner/
  App/         avvio dell'app, schede, apertura dei file ricevuti, RunCenter
  Signer/      firma degli Shortcut: importazione, server di firma, workflow di firma, schermate
  GitHub/      API REST, caricamento (Git Data API), avvio e monitoraggio delle run, sealed box
  Core/        JSON ordinato, parser YAML, modelli di stato
  Workflow/    lettura e validazione dei workflow, matrix, filtri branch
  Expressions/ verifica delle espressioni ${{ }} prima dell'invio
  Storage/     progetti importati, impostazioni, portachiavi, ZIP
  Views/       interfaccia SwiftUI
  Resources/   icone e colori
server/                         server di firma per Render (Docker + app.py) e istruzioni
Tests/ShortcutSignerTests/      test (YAML, espressioni, matrix, ZIP, crittografia, API)
```
