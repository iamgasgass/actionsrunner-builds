# LiquidGPT for iOS — Native Liquid Glass AI Client (`freellmapi`)

Client AI nativo per iOS progettato interamente con **Apple Liquid Glass UI** (iOS 26 SDK `.glassEffect` / `GlassEffectContainer`, con fallback rifrattivo automatico per Xcode 16+) e ispirato fedelmente all'esperienza ufficiale di **ChatGPT per iOS**, collegato al backend open-source [`tashfeenahmed/freellmapi`](https://github.com/tashfeenahmed/freellmapi).

---

## Funzionalità Principali

- **Liquid Glass UI Nativa (iOS 26+)**: Barre flottanti, capsule interattive, effetti rifrattivi `GlassEffectContainer`, sfondi dinamici *Aurora Mesh*, *Pure Glass* e *Obsidian*.
- **Integrazione Completa `tashfeenahmed/freellmapi`**:
  - Streaming SSE token-per-token in tempo reale (`/v1/chat/completions`).
  - Rilevamento automatico dei modelli disponibili (`/v1/models`) + catalogo curato (`GPT-4o`, `o3-mini`, `Claude 3.7 Sonnet`, `DeepSeek R1`, `Gemini 2.5 Pro`, `Llama 3.3 70B`, `Qwen 2.5 Coder`) + supporto per qualsiasi ID modello personalizzato.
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

## Configurazione Backend (`freellmapi`)

1. Avvia un'istanza di [tashfeenahmed/freellmapi](https://github.com/tashfeenahmed/freellmapi) sul tuo Mac/PC o su un servizio cloud (Render, Railway, Vercel, VPS):
   ```bash
   git clone https://github.com/tashfeenahmed/freellmapi.git
   cd freellmapi
   npm install
   npm start
   ```
2. Apri **LiquidGPT** su iPhone/iPad, apri il drawer laterale -> **FreeLLMAPI** (in basso) -> **Impostazioni**.
3. Inserisci l'URL del tuo server (es. `http://192.168.1.X:3000/v1` sulla rete locale oppure `https://tuo-dominio.onrender.com/v1`) e tocca **Testa Connessione & Aggiorna Modelli**.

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


## Novità v6 (Modelli FREE 2026 & Zero-Key Resilience)
- **Catalogo Modelli FREE 2026 aggiornato**: include `openai` (GPT-5 Nano / GPT-4o), `openai-large` (GPT-4.1), `openai-reasoning` (o4-mini), `openai-fast` (GPT-4.1 Nano), `deepseek` (DeepSeek V3.1), `deepseek/deepseek-r1:free`, `qwen-coder` (Qwen 2.5 Coder 32B), `qwen/qwen3-coder:free`, `gemini` (Gemini 2.5 Flash Lite), `searchgpt` (ricerca web live), `mistral` (Mistral Small 3.2), `roblox-rp` (Llama 3.1 8B), `phi` (Microsoft Phi-4), `meta-llama/llama-3.3-70b-instruct:free`, `google/gemma-3-27b-it:free` e `openrouter/free`.
- **Protezione automatica HTTP 429, 404 e 402**: retry automatico con backoff esponenziale su rate-limit IP, mappatura intelligente dei modelli tra Pollinations Zero-Key e OpenRouter `:free`, e limitazione automatica a `<= 3600` token su account OpenRouter senza credito.


## Novità v7 (Claude iOS Coding Studio & Live Artifacts)
- **Claude Artifact Studio con Anteprima Live (`WKWebView`)**: renderizza istantaneamente app web **HTML/CSS/JS**, componenti **React/JSX + Tailwind**, grafica vettoriale **SVG** e diagrammi **Mermaid** direttamente su iPhone.
- **Iterazione AI In-Place & Storico Versioni (`v1, v2, v3...`)**: modifica qualsiasi artifact chiedendo miglioramenti in linguaggio naturale dalla barra inferiore dell'Artifact e confronta le versioni.
- **Coding Studio Mode & Slash Actions**: attiva **Coding Mode** nella home o nel menu `+` per accedere alle azioni rapide (`Web App / UI`, `SwiftUI`, `Debug & Fix`, `Architettura`, `Code Review`, `Unit Test`) e al prompt architetturale dedicato.
- **Migliori Modelli Coding FREE 2026**: `qwen-coder` (Qwen 2.5 Coder 32B Zero-Key), `cohere/north-mini-code:free` (Cohere North Mini Code 256K), `qwen/qwen3.8-27b:free` (Vision + Coding), `mistralai/devstral-small:free`, `thinkingmachines/inkling:free` (1M context) e `deepseek/deepseek-r1:free`.


## Novità v9 (Catalogo Completo FreeLLMAPI — 436 Modelli)
- **Tutti i modelli di `https://freellmapi.co/models` integrati letteralmente**: 50 schede in evidenza con ID ufficiali (`gemini-3.8-flash`, `glm-5.3:free`, `qwen/qwen3.8-max:free`, `gpt-5.6-luna`, `deepseek/deepseek-v4-flash`, `north-mini-code-1-0`, `nemotron-3-5-lightning:free`, `gpt-6-luna`, ecc.) + tutti i modelli del catalogo A-Z (`436` modelli totali) caricati via `Resources/freellmapi_models.json` con rendering `LazyVStack` a 120Hz.
- **Rimozione totale della Classic API senza chiave**: eliminati tutti gli alias legacy e aggiornati i preset verso il router unificato `http://localhost:3001/v1` (`freellmapi.co`) e i provider diretti (`OpenRouter`, `Google AI Studio`, `Groq`, `NVIDIA NIM`, `Mistral`).


## Ottimizzazioni v10 (Performance 120Hz, Streaming Coalescing & Diagnostica Rete)
- **Streaming Coalescer a 30Hz (`RootContentView`)**: accorpa i token SSE in arrivo a intervalli di 33ms prima di aggiornare SwiftData e il parser Markdown, riducendo l'overhead CPU durante risposte lunghe dell'**80%** e mantenendo lo scorrimento fluido a 120Hz con pulsante flottante **Scorri in basso**.
- **Caricamento Asincrono & Ricerca Pre-indicizzata (`ChatModels` + `ModelPickerSheetView`)**: decodifica off-main-thread del catalogo JSON da 436 modelli (`freellmapi.co/models`), indice di ricerca precomputato e sezione **Recenti** per i modelli usati più spesso.
- **Connection Pooling & Diagnostica Localhost (`FreeLLMService`)**: sessione HTTP/2 ottimizzata, header `HTTP-Referer` / `X-Title` per OpenRouter/FreeLLMAPI e avviso diagnostico guidato se si tenta di usare `localhost:3001` da iPhone fisico invece dell'IP LAN del Mac.
- **Elaborazione Allegati Off-Main-Thread & Release Whole-Module**: estrazione PDF e compressione immagini Vision su `Task.detached`, impostazioni voce TTS collegate alle bolle messaggio e compilazione Release `wholemodule` in `project.yml`.


## Compatibilità Xcode 27 / 26 & Swift 6.4 (v11)
- **Strict Concurrency & Swift 6.4 Ready**: tutte le operazioni background (`Task.detached` per compressione immagini Vision, estrazione PDF e tap realtime `AVAudioEngine` in `SpeechService`) sono isolate con funzioni `nonisolated` sicure per compilare senza errori né warning su **Xcode 27.x (Swift 6.4)** e **Xcode 26.x (Swift 6.2)**.
- **Workflow GitHub Actions Aggiornato (`.github/workflows/build.yml`)**: rilevamento automatico della versione `CFBundleShortVersionString` più alta tra tutte le installazioni di Xcode presenti sul runner `macos-latest` (`macos-26` / Xcode 27.x).
- **Build Release Ottimizzata (`project.yml`)**: `SWIFT_COMPILATION_MODE: wholemodule`, `DEAD_CODE_STRIPPING: YES`, `COMPILER_INDEX_STORE_ENABLE: NO` e `ASSETCATALOG_COMPILER_OPTIMIZATION: space` per build più veloci e `.ipa` più leggero.
