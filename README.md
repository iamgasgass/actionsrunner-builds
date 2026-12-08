# LiquidGPT iOS v12

Applicazione AI nativa per iOS progettata con interfaccia **Liquid Glass**, supporto completo al catalogo **FreeLLMAPI (436 modelli)**, **Smart Routing** con fallback automatico, **Coding Studio Mode** con live preview HTML/SVG/Markdown, dettatura vocale e **Voice Mode** conversazionale.

## Novità Principali v12
- **Streaming SSE ad Alta Efficienza (`32ms` Adaptive Batching):** riduce il carico CPU/GPU durante la generazione veloce di codice lungo mantenendo 60/120 Hz fluidi.
- **Catalogo Ibrido 436 Modelli + Sync Live `/v1/models`:** filtri istantanei per categoria (*Reasoning*, *Coding*, *Multimodale*, *Ultra-Rapidi*) e sincronizzazione automatica con il tuo server FreeLLMAPI.
- **Smart Routing v2:** instradamento intelligente (*Smart Auto*, *Latenza Minima*, *Coding Studio*, *Deep Reasoning*, *Modello Fisso*) con failover trasparente sui provider gratuiti.
- **Coding Studio Mode:** estrazione automatica di artifact (HTML5/CSS/JS, SVG, Swift, Python) con sandbox `WKWebView` live e iterazione AI rapida.
- **Swift 6 Strict Concurrency & CI/CD Ottimizzata:** codebase 100% `@MainActor` / `actor` / `Sendable` e workflow `.github/workflows/build.yml` con auto-rilevamento dell'ultimo Xcode installato e packaging automatico `LiquidGPT-v12.ipa`.

## Configurazione Server FreeLLMAPI
1. Avvia il tuo server `freellmapi` (porta predefinita `3000`).
2. Apri **Impostazioni** in LiquidGPT e inserisci l'endpoint (predefinito: `http://localhost:3000/v1`, oppure l'IP LAN del tuo Mac/PC come `http://192.168.1.x:3000/v1` o un dominio HTTPS).
3. Tocca **Verifica Connessione & Sincronizza Modelli** per aggiornare ping e lista modelli.

## Build Automatica `.ipa` con GitHub Actions
1. Carica il contenuto di questo repository su GitHub.
2. Vai nella tab **Actions** → seleziona **Build LiquidGPT v12 Unsigned IPA** → **Run workflow**.
3. Al termine scarica l'artifact `LiquidGPT-v12-IPA` contenente `LiquidGPT-v12.ipa` pronto per LiveContainer, SideStore o TrollStore.
