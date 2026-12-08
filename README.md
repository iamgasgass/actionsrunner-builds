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
