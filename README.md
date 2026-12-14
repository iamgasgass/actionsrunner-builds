# Shortcut Signer per iOS

App iOS (SwiftUI, iOS 17+) che **firma i file `.shortcut`** dall'iPhone eseguendo
`shortcuts sign` su un Mac tramite GitHub Actions, e li restituisce pronti da aggiungere a Comandi o da
inviare come allegato. Nessuna libreria di terze parti.

Include anche l'esecutore di workflow GitHub Actions su cui si basa (schede **Progetti** ed **Esecuzioni**):
importa uno zip con una repository e ne esegue i workflow sui runner di GitHub, con log e artifact.

Interfaccia **Liquid Glass**: vetro nativo `glassEffect` su iOS 26+, materiale come ripiego su iOS 17–25.
Aspetto **Sistema / Chiaro / Scuro** (Impostazioni → Aspetto).

Bundle ID: `com.iamgasgass.shortcutsigner`.

## Requisito: un Mac con iCloud (configurato una volta)

iOS importa solo Shortcut firmati, e `shortcuts sign` firma con l'account **iCloud** del Mac. Sui Mac ospitati
da GitHub (`macos-latest`) non c'è iCloud e la firma fallisce in entrambe le modalità (verificato):

```
Error: In order to do this, you must be signed into iCloud.
Error: Shortcuts are shared using iCloud. To share this shortcut, sign in to iCloud first.
```

Per questo la firma gira su un **runner self-hosted**: un Mac collegato a iCloud (tuo, di un amico o un Mac in
cloud) registrato una volta sul repository:

1. Sul Mac accedi a iCloud con l'Apple ID e apri una volta l'app Comandi.
2. Repository → **Settings → Actions → Runners → New self-hosted runner → macOS**; esegui nel Terminale i
   comandi mostrati (`./config.sh`) lasciando le etichette predefinite `self-hosted, macOS`.
3. Avvia `./run.sh` dalla sessione utente del Mac (non come servizio di sistema).

Da quel momento firmi dall'iPhone ogni volta che il Mac è acceso. L'app ha la stessa guida
(Firma → Shortcut → *Come collegare il Mac come runner*). Usa un repository **privato**.

## Uso

1. **Impostazioni → Account GitHub**: incolla un token *classic* con scope `repo` e `workflow`
   (oppure *fine-grained* con Contents, Actions e Workflows in lettura/scrittura; Administration per creare
   repository dall'app). Il token resta nel portachiavi e viene inviato solo a `api.github.com`.
2. Apri un `.shortcut` non firmato da Mail, Messaggi, File… con **Apri in → Shortcut Signer** (l'app accetta gli
   Shortcut come allegato), oppure **Firma → +**. Va bene anche uno zip che contiene file `.shortcut`.
3. Scegli o crea il repository (es. `shortcut-signer`), il branch dedicato (predefinito `shortcut-signer`: il suo
   contenuto viene sostituito a ogni firma), le etichette del runner e la modalità:
   *Chiunque* (`--mode anyone`) o *Solo i miei contatti* (`--mode people-who-know-me`).
4. **Firma**: l'app carica lo Shortcut con il workflow `.github/workflows/sign-shortcut.yml`; il push avvia la
   firma sul runner, poi l'app scarica l'artifact `shortcut-firmato` ed estrae `<nome>-firmato.shortcut`.
5. **Apri in Comandi / Condividi**: aggiungilo a Comandi, salvalo in File o invialo come allegato.

Equivale a eseguire sul Mac:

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
  Signer/      firma degli Shortcut: importazione, workflow di firma, recupero del file firmato, schermate
  GitHub/      API REST, caricamento (Git Data API), avvio e monitoraggio delle run, sealed box
  Core/        JSON ordinato, parser YAML, modelli di stato
  Workflow/    lettura e validazione dei workflow, matrix, filtri branch
  Expressions/ verifica delle espressioni ${{ }} prima dell'invio
  Storage/     progetti importati, impostazioni, portachiavi, ZIP
  Views/       interfaccia SwiftUI
  Resources/   icone e colori
Tests/ShortcutSignerTests/      test (YAML, espressioni, matrix, ZIP, crittografia, API)
```
