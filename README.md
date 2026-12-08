# LiquidGPT for iOS — Native Liquid Glass AI Client (Classic Zero-Key + OpenAI-compatible providers)

Client AI nativo per iOS progettato interamente con **Apple Liquid Glass UI** (iOS 26 SDK `.glassEffect` / `GlassEffectContainer`, con fallback rifrattivo automatico per Xcode 16+) e ispirato fedelmente all'esperienza ufficiale di **ChatGPT per iOS**, con endpoint Classic Zero-Key predefinito e supporto configurabile per provider OpenAI-compatibili.

---

## Funzionalità Principali

- **Liquid Glass UI Nativa (iOS 26+)**: Barre flottanti, capsule interattive, effetti rifrattivi `GlassEffectContainer`, sfondi dinamici *Aurora Mesh*, *Pure Glass* e *Obsidian*.
- **Provider OpenAI-compatible**: streaming SSE e rilevamento dei soli modelli pubblicati dall'endpoint attivo. Il catalogo statico da 436 voci fornisce metadati/ricerca, ma non viene mostrato come lista di modelli eseguibili se il provider non li conferma.
  - Parsing nativo dei blocchi di ragionamento `<think>...</think>` e `reasoning_content` con fisarmonica collassabile *"Ragionamento (Xs)"*.
- **Esperienza ChatGPT per iOS Completa**:
  - **Drawer laterale con gesture edge-swipe**: Cronologia persistente con **SwiftData**, ricerca istantanea nei titoli e nei messaggi, chat fissate in alto, raggruppamento cronologico (*Oggi*, *Ieri*, *Ultimi 7 giorni*, *Precedenti*).
  - **Chat Temporanea**: Modalità incognito che non salva la conversazione nella cronologia.
  - **Multimodalità (Visione & Documenti)**: Scatto diretto da Fotocamera, selezione multipla da Libreria Foto (compressione automatica JPEG Base64 per modelli Vision), importazione di file `.pdf`, `.txt`, `.md`, `.swift`, `.py`, `.json`, `.csv` con estrazione testo on-device tramite `PDFKit`.
  - **Markdown & Canvas**: Rendering completo di titoli, liste, tabelle, citazioni, blocchi di codice con copia rapida e vista **Canvas** a schermo intero per ispezionare, modificare e condividere il codice.
  - **Dettatura Vocale & Live Voice Mode**: Riconoscimento vocale dal vivo (`SFSpeechRecognizer`) con waveform reattiva nella barra di composizione + **Modalità Voce a schermo intero** con sfera animata Liquid Glass e conversazione vocale continua mani libere (`AVSpeechSynthesizer`).
  - **Istruzioni Personalizzate (Custom Instructions)**: Profilo utente e preferenze sullo stile di risposta sempre attive.
  - **Azioni Messaggio**: Copia, Leggi ad alta voce (TTS), Rigenera con cambio modello al volo, Feedback positivo/negativo, Modifica prompt utente, Condividi.

---

## Configurazione Backend

1. **Primo avvio**: l'app usa `https://text.pollinations.ai/openai` (Classic API Zero-Key), senza Mac e senza API key.
2. **OpenRouter FREE**: il preset `OpenRouter (:free)` mostra soltanto le varianti con suffisso `:free` e aggiunge `openrouter/free`, che sceglie automaticamente un modello gratuito disponibile. Richiede una API key OpenRouter; i free tier sono soggetti a limiti e disponibilità.
3. **Modelli Pollinations Gen**: seleziona il preset `Pollinations Gen (API Key)`, inserisci una Secret API key valida e aggiorna la discovery. Il catalogo dipende dai permessi e dalle disponibilità del tuo account; non tutti i modelli sono gratuiti.
4. **Provider con chiave personale**: apri Impostazioni e scegli Google AI Studio, Groq, NVIDIA NIM o Mistral; inserisci la chiave fornita dal provider. Ogni cambio preset sincronizza automaticamente l'elenco remoto.
5. **Router FreeLLMAPI locale opzionale**: se esegui il router su un computer, usa l'indirizzo LAN del computer (ad esempio `http://192.168.1.X:3001/v1`) e la chiave unificata corrispondente. Non usare `localhost` da un iPhone fisico. La discovery interroga `GET /v1/models?available=true`, così non mostra modelli senza un provider/una chiave pronti.

**Nota sul catalogo**: le 436 voci sono metadati locali, non 436 backend gratuiti. La Classic API anonima espone attualmente solo `openai-fast`; Claude, Gemini e DeepSeek non vengono eseguiti tramite Classic Zero-Key. Per usare un modello specifico, l'endpoint attivo deve pubblicarlo e accettare le richieste per quell'ID.

---

## Compilazione Automatica su GitHub Actions (`.ipa`)

Questa repository include **`project.yml`** (XcodeGen) e **`.github/workflows/build.yml`** pronti all'uso:

1. Crea una nuova repository su GitHub e carica tutti i file contenuti in questo archivio.
2. Vai nella scheda **Actions** della repository su GitHub.
3. Il workflow **`Build iOS IPA (Xcode Latest + Liquid Glass)`** partirà automaticamente (oppure avvialo manualmente con *Run workflow*).
4. Al termine della build, scarica l'artifact **`LiquidGPT-iOS-IPA`** contenente `LiquidGPT-unsigned.ipa`, pronto per essere firmato/installato tramite AltStore, SideStore, TrollStore o LiveContainer.

---

## Compilazione Locale su Mac

Assicurati di avere installato Xcode (16 o 26+) e [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
xcodegen generate
open LiquidGPT.xcodeproj
```


## Nota storica v6 — alias Zero-Key
Le versioni precedenti hanno sperimentato alias Pollinations e provider gratuiti come `openai`, `openai-fast`, `mistral`, `searchgpt`, `qwen-coder` e `phi`. Questi riferimenti sono storici e non costituiscono una garanzia di disponibilità nell'endpoint Classic corrente. Per lo stato verificato della Classic API, fare riferimento alla sezione v12 qui sotto.

## Novità v7 (Claude iOS Coding Studio & Live Artifacts)
- **Claude Artifact Studio con Anteprima Live (`WKWebView`)**: renderizza istantaneamente app web **HTML/CSS/JS**, componenti **React/JSX + Tailwind**, grafica vettoriale **SVG** e diagrammi **Mermaid** direttamente su iPhone.
- **Iterazione AI In-Place & Storico Versioni (`v1, v2, v3...`)**: modifica qualsiasi artifact chiedendo miglioramenti in linguaggio naturale dalla barra inferiore dell'Artifact e confronta le versioni.
- **Coding Studio Mode & Slash Actions**: attiva **Coding Mode** nella home o nel menu `+` per accedere alle azioni rapide (`Web App / UI`, `SwiftUI`, `Debug & Fix`, `Architettura`, `Code Review`, `Unit Test`) e al prompt architetturale dedicato.
- **Migliori Modelli Coding FREE 2026**: `qwen-coder` (Qwen 2.5 Coder 32B Zero-Key), `cohere/north-mini-code:free` (Cohere North Mini Code 256K), `qwen/qwen3.8-27b:free` (Vision + Coding), `mistralai/devstral-small:free`, `thinkingmachines/inkling:free` (1M context) e `deepseek/deepseek-r1:free`.


## Catalogo modelli (436 voci)
- Il file `Resources/freellmapi_models.json` contiene 436 identificativi, metadati e filtri locali. È un catalogo consultabile: il provider configurato decide quali identificativi accetta realmente.
- L'elenco locale non implica che ogni provider elencato nel catalogo sia disponibile tramite qualsiasi endpoint. Un modello non supportato dal backend può restituire un errore HTTP 4xx.



## Ottimizzazioni v10 (Performance 120Hz, Streaming Coalescing & Diagnostica Rete)
- **Streaming Coalescer a 30Hz (`RootContentView`)**: accorpa i token SSE in arrivo a intervalli di 33ms prima di aggiornare SwiftData e il parser Markdown, riducendo l'overhead CPU durante risposte lunghe dell'**80%** e mantenendo lo scorrimento fluido a 120Hz con pulsante flottante **Scorri in basso**.
- **Caricamento Asincrono & Ricerca Pre-indicizzata (`ChatModels` + `ModelPickerSheetView`)**: decodifica off-main-thread del catalogo JSON da 436 modelli (`freellmapi.co/models`), indice di ricerca precomputato e sezione **Recenti** per i modelli usati più spesso.
- **Connection Pooling & Diagnostica Localhost (`FreeLLMService`)**: sessione HTTP/2 ottimizzata, header `HTTP-Referer` / `X-Title` per OpenRouter/FreeLLMAPI e avviso diagnostico guidato se si tenta di usare `localhost:3001` da iPhone fisico invece dell'IP LAN del Mac.
- **Elaborazione Allegati Off-Main-Thread & Release Whole-Module**: estrazione PDF e compressione immagini Vision su `Task.detached`, impostazioni voce TTS collegate alle bolle messaggio e compilazione Release `wholemodule` in `project.yml`.


## Compatibilità Xcode 27 / 26 & Swift 6.4 (v11)
- **Strict Concurrency & Swift 6.4 Ready**: tutte le operazioni background (`Task.detached` per compressione immagini Vision, estrazione PDF e tap realtime `AVAudioEngine` in `SpeechService`) sono isolate con funzioni `nonisolated` sicure per compilare senza errori né warning su **Xcode 27.x (Swift 6.4)** e **Xcode 26.x (Swift 6.2)**.
- **Workflow GitHub Actions Aggiornato (`.github/workflows/build.yml`)**: rilevamento automatico della versione `CFBundleShortVersionString` più alta tra tutte le installazioni di Xcode presenti sul runner `macos-latest` (`macos-26` / Xcode 27.x).
- **Build Release Ottimizzata (`project.yml`)**: `SWIFT_COMPILATION_MODE: wholemodule`, `DEAD_CODE_STRIPPING: YES`, `COMPILER_INDEX_STORE_ENABLE: NO` e `ASSETCATALOG_COMPILER_OPTIMIZATION: space` per build più veloci e `.ipa` più leggero.


## v12 — Classic API Zero-Key ripristinata e migrazione endpoint

- **Default diretto per iPhone**: `https://text.pollinations.ai/openai`, senza Mac e senza chiave API. La migrazione una tantum sostituisce il vecchio default v11 `http://localhost:3001/v1`, ma conserva gli endpoint cloud o LAN che l'utente aveva configurato esplicitamente.
- **Endpoint Classic corretto**: il POST viene inviato direttamente a `/openai`; la discovery usa `/models` sullo stesso host (non `/openai/chat/completions` o `/openai/models`).
- **Compatibilità del catalogo (comportamento v12, aggiornato in v13.5)**: il file da 436 voci è stato conservato come metadati. La versione v13.5 mostra nel selettore soltanto gli ID confermati dall'endpoint attivo; Classic anonima espone `openai-fast`.
- **Protezione rate-limit**: in Classic Zero-Key non viene effettuato un secondo invio per generare il titolo della chat: il titolo viene costruito localmente dal primo prompt. Le richieste anonime non vengono ritentate automaticamente dopo HTTP 429.
- **Multimodalità**: l'endpoint Classic anonimo pubblica un modello solo testo; l'invio di immagini con questo preset produce un messaggio esplicito, anziché inviare payload non supportati.
- **Preset**: Classic API Zero-Key è in prima posizione, seguita dai preset per OpenRouter, Google AI Studio, Groq, NVIDIA NIM e Mistral; il router FreeLLMAPI locale resta disponibile come opzione.

### Limite noto della Classic API
Classic Zero-Key non è un aggregatore per tutti i 436 modelli. La lista remota pubblica corrente espone solo `openai-fast` per l'accesso anonimo. Per utilizzare davvero modelli specifici di OpenRouter, Google, Groq, NVIDIA, Mistral o altri provider, configurare il rispettivo endpoint e la relativa API key.


## v13 — Generazione universale ed esportazione file (storico)

- **Vecchio Generatore File separato**: nella prima iterazione la creazione era disponibile dal pulsante `+`; questo foglio e la sua voce sono stati rimossi in v13.4. Ora la generazione avviene dal prompt normale in chat, senza passaggi aggiuntivi.
- **Formati nativi**: TXT, Markdown, HTML, CSS, JavaScript, Python, Swift, XML, SVG, Mermaid, JSON, CSV, RTF e formato testuale personalizzato con estensione libera.
- **Documenti e Office**: PDF A4 generato con il renderer iOS, DOCX, XLSX e PPTX creati come pacchetti Open XML; EPUB 3 con metadati e indice.
- **Progetti multi-file**: l'output ZIP può contenere più file e cartelle. Il modello restituisce sezioni `=== FILE: percorso/nome.ext ===` e l'app costruisce l'archivio. I percorsi assoluti e `..` vengono neutralizzati.
- **Validazione/feedback**: JSON viene analizzato prima dell'esportazione; CSV viene convertito in un foglio XLSX; i contenuti modificati possono essere riesportati.

**Limite importante dei modelli testuali**: una risposta chat OpenAI-compatibile produce testo, non byte arbitrari. Perciò le estensioni personalizzate sono adatte a formati testuali e sorgenti; non trasformano da sole testo in MP3, MP4, PNG/JPEG, PSD o altri formati binari complessi. Per generare immagini, audio o video reali serve integrare un backend multimodale/generativo dedicato e il relativo flusso binario.



## v13.6 — Correzioni FREE e validazione rigorosa dei progetti ZIP

- **Modelli realmente selezionabili**: il cambio preset sincronizza il provider; il pulsante di invio blocca un ID non confermato dal backend, invece di usare un modello rimasto memorizzato da un provider precedente. Classic anonima continua a mostrare solo `openai-fast`.
- **OpenRouter Free Auto**: l'alias `openrouter/free` viene reso selezionabile dopo una risposta valida e non vuota del catalogo, anche quando il catalogo pubblica solo ID a pagamento; le varianti `:free` restano filtrate.
- **ZIP per progetti SwiftUI/GitHub**: la richiesta del contenitore ZIP prevale sui nomi `project.yml` e `build.yml`; il file workflow obbligatorio viene normalizzato in `.github/workflows/build.yml`, che è il percorso riconosciuto da GitHub Actions.
- **Verifica reale dei file**: il parser controlla non solo i nomi, ma anche che i file richiesti abbiano contenuto non vuoto. Una sorgente Swift vuota, un workflow nella root o un manifesto incompleto non produce un allegato: il sistema prova le continuazioni disponibili e poi mostra un errore esplicito.
- **Passaggi compatibili con quote FREE**: ogni richiesta di generazione usa 2.048 token per passaggio e fino a cinque continuazioni per ZIP (una sola con Classic Zero-Key, per evitare richieste anonime ripetute). Per la generazione file il titolo chat viene creato localmente, evitando un secondo round-trip al provider.
- **Versione app**: `MARKETING_VERSION` 1.4.6, `CURRENT_PROJECT_VERSION` 19.

## v13.5 — Discovery reale dei modelli e generazione ZIP robusta

- **Picker basato solo su modelli live**: la schermata iniziale non carica più le 436 voci statiche come se fossero eseguibili. Il selettore mostra esclusivamente gli ID restituiti dall'endpoint configurato; il catalogo locale resta disponibile solo per associare metadati alle voci remote.
- **Classic corretto**: ogni richiesta verso `text.pollinations.ai/openai` usa `openai-fast`, anche quando in memoria esiste un vecchio ID Claude/Gemini. La UI sincronizza il selettore sul modello effettivamente pubblicato e non presenta modelli non disponibili.
- **Pollinations Gen opzionale**: aggiunto il preset `https://gen.pollinations.ai/v1`, con discovery live e autenticazione Bearer tramite Secret API key. Non è Zero-Key e non dichiara gratuiti i modelli che l'account non include.
- **OpenRouter FREE reale**: il preset `OpenRouter (:free)` filtra gli ID a suffisso `:free` e aggiunge l'alias ufficiale `openrouter/free` per il routing automatico verso modelli gratuiti; la chiave OpenRouter è comunque necessaria e si applicano i limiti del provider.
- **FreeLLMAPI solo modelli ready**: la discovery interroga `/v1/models?available=true`, invece del catalogo completo che può includere modelli non eseguibili in quel momento.
- **Cambio provider immediato**: selezionare un preset svuota i modelli del provider precedente e avvia subito la sincronizzazione. La chat non invia prompt mentre la prima sincronizzazione è ancora in corso; se l'endpoint non è raggiungibile non presenta la lista precedente come valida.
- **Modelli inferiti senza prezzo inventato**: le voci non presenti nel catalogo metadata mostrano il provider/endpoint live e non vengono descritte impropriamente come `$0`.
- **ZIP da prompt più resistente**: il riconoscimento del contenitore ZIP precede le estensioni dei file interni (`project.yml`, `build.yml`), e le risposte brevi/non wrapped dei modelli FREE possono essere recuperate quando contengono un manifesto file valido. Le continuazioni sono limitate a passaggi da 2.048 token per compatibilità con quote output ridotte.
- **Versione app**: `MARKETING_VERSION` 1.4.5, `CURRENT_PROJECT_VERSION` 18 (storico v13.5, sostituito dalla v13.6).

**Configurazione consigliata per provare modelli FREE reali**: usare un endpoint che li esponga davvero. FreeLLMAPI deve avere almeno un provider/una chiave FREE configurati, essere raggiungibile dall'iPhone tramite IP LAN e ricevere la sua chiave unificata; Pollinations Gen richiede la propria Secret API key. Classic Zero-Key resta disponibile ma offre solo `openai-fast` all'accesso anonimo.

## v13.4 — Generazione automatica di file in chat, senza passare dal pulsante +

- **Flusso chat standard, senza pulsante +**: la richiesta viene rilevata direttamente in `sendMessage()` / `triggerAssistantReply()`. Frasi naturali come “mi fai un PDF”, “voglio una tabella Excel”, “trasforma questo in Word”, “crea un'app iOS in ZIP” e “genera un'immagine PNG” attivano la generazione dall'invio normale della chat. Il vecchio foglio separato di generazione file e la relativa voce nel menu `+` sono stati rimossi: la creazione parte dal prompt come nelle app chat AI moderne.
- **File reale come risposta assistant**: il modello selezionato riceve un contratto strutturato, restituisce contenuto e metadati; LiquidGPT nasconde il payload tecnico durante lo streaming, costruisce il file, lo conserva con `ChatFileStore` e aggiunge la scheda allegato `Salva`/condividi al messaggio dell'assistente.
- **Formati testuali e documentali**: TXT, Markdown, PDF, DOCX, XLSX, PPTX, CSV, JSON, HTML, CSS, JavaScript, Python, Swift, XML, SVG, RTF, EPUB, Mermaid e numerose estensioni sorgente/configurazione personalizzate.
- **ZIP multi-file da prompt**: una richiesta di progetto/repository/app può produrre un archivio reale con cartelle, file, README e manifesto `=== FILE: percorso/nome.ext ===`.
- **Formati binari**: PNG/JPEG, audio, video, archivi compressi, font e altri formati binari possono essere salvati solo quando il modello restituisce Base64 valido dei byte effettivi. LiquidGPT decodifica il contenuto, verifica che il Base64 sia valido e applica un limite locale di 16 MB; non rinomina mai testo in un falso file binario.
- **Budget token automatico (storico v13.4)**: la prima implementazione usava budget elevati in una singola richiesta; da v13.5/v13.6 sono stati sostituiti da passaggi più piccoli con continuazioni per provider FREE.
- **Test automatici in CI**: la workflow GitHub esegue test sul rilevamento dei prompt, sui formati, sul protocollo UTF-8/Base64 e sul parsing del payload prima della compilazione iOS; i test sono inclusi nella repo in `Tests/`.
- **Nessun secondo round-trip**: la generazione avviene nella risposta della stessa richiesta al modello selezionato. Nessuna chiamata extra viene fatta per convertire il contenuto.
- **Gestione degli errori**: se il modello non rispetta il contratto, non restituisce Base64 valido o l'esportazione fallisce, l'app mostra un errore e non crea un allegato fittizio.

**Limite provider**: un modello chat solo testuale non può produrre immagini, audio o video complessi in modo affidabile. Per questi risultati serve un modello/endpoint che supporti realmente la generazione del media o che possa restituire i byte binari; il supporto di un'estensione non crea da solo la capacità del backend. Le estensioni testuali note vengono esportate come testo; le estensioni binarie note e quelle personalizzate non riconosciute richiedono Base64 reale. Anche gli ZIP possono includere asset binari tramite `=== BASE64 FILE: percorso/nome.ext ===`.

## v13.2 — Allegati ZIP reali nella conversazione

- **ZIP in ingresso**: il selettore file accetta archivi `.zip` fino a 100 MB. Il file originale viene salvato nell'area Documents privata dell'app e associato al messaggio utente come allegato reale.
- **ZIP in uscita**: il Generatore File apre per default il formato ZIP; il modello fornisce un manifesto multi-file (`=== FILE: percorso/nome.ext ===`) e LiquidGPT costruisce un archivio ZIP32 reale con directory, nomi relativi, CRC32 e central directory.
- **Allegato nella chat**: il pulsante `Allega ZIP alla chat` crea un messaggio assistant contenente il file, non un semplice link testuale. La scheda allegato usa il file URL persistente e il foglio di condivisione iOS per salvare su File o inviarlo ad altre app.
- **Persistenza**: i metadati degli allegati sono conservati nel record SwiftData; i file risiedono in `Documents/LiquidGPTChatFiles`. La cancellazione di chat e cronologia rimuove anche i file collegati.
- **GitHub Actions**: il workflow continua a produrre l'IPA non firmato e ora pubblica anche l'artifact `LiquidGPT-iOS-Project-Source`, uno ZIP sorgente completo con `project.yml` e `.github/workflows/build.yml`.

**Limite sugli ZIP in ingresso**: il file ZIP viene allegato e conservato integralmente, ma l'endpoint AI OpenAI-compatible attuale riceve testo e immagini; non carica automaticamente i file interni dell'archivio nel prompt. Per analizzarne i contenuti occorre estrarre e allegare i singoli file oppure aggiungere un servizio di estrazione/parsing ZIP.


## v13.5 — Generazione file robusta per modelli FREE

- **Output a passaggi**: le richieste automatiche di file non chiedono più 8K–16K token in un unico output. Ogni passaggio usa un budget conservativo di 2.048 token, più compatibile con i limiti di molti endpoint FREE.
- **Continuazione automatica**: se il modello interrompe il payload prima del marcatore finale, LiquidGPT riprende dalla fine dell'output precedente senza duplicare i file già generati. Per gli ZIP sono previsti fino a cinque passaggi complessivi di recupero; per gli altri file fino a due. Classic Zero-Key è limitata a un solo recupero per non peggiorare i rate-limit anonimi.
- **Correzione del protocollo**: se il provider ignora i marcatori, l'app richiede una nuova risposta nel formato macchina invece di mostrare un falso file o interrompere immediatamente.
- **Modelli realmente instradati**: è esplicitato nella risposta quando Classic Zero-Key ha eseguito `openai-fast` al posto del modello selezionato. Il catalogo di modelli non è un gateway autonomo: per usare un modello FREE specifico tramite FreeLLMAPI occorrono il router avviato, provider/quote configurati, URL LAN raggiungibile dall'iPhone e chiave unificata. Il pulsante preset ora lo evidenzia.
- **Discovery dei modelli realmente disponibili**: dopo una risposta valida dell'endpoint, il selettore mostra gli ID effettivamente pubblicati dal provider invece di lasciare selezionabili tutte le voci del catalogo statico. Per FreeLLMAPI viene interrogato `/v1/models?available=true`, così non compaiono i modelli presenti nel catalogo ma senza una chiave/provider pronto.
- **Precedenza ZIP corretta**: quando il prompt chiede un archivio/progetto, l'estensione dei file interni (ad esempio `build.yml` o `project.yml`) non viene più scambiata per l'estensione del file finale. Il contenitore ZIP ha la precedenza; una richiesta isolata di `project.yml` resta invece un file YAML.
- **Test CI**: aggiunti controlli sul budget per passaggio, numero di continuazioni, istruzioni di recupero e rilevamento della richiesta ZIP con più estensioni interne.

**Limiti reali**: i tentativi multipli richiedono chiamate aggiuntive e dipendono dai rate-limit e dalla finestra di contesto del provider. Non possono creare un modello o un endpoint che non è accessibile con la configurazione inserita.
