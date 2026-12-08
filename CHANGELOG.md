# Changelog

## [12.0.0] - 2026
### Ottimizzazioni e Nuove Funzionalità
- **Streaming Engine:** introdotto coalescing adattivo dei token SSE (`32ms`) per eliminare micro-lag UI su risposte lunghe.
- **Smart Routing v2:** aggiunto failover automatico tra nodi FreeLLMAPI e filtro multimodale automatico quando vengono allegate immagini.
- **Coding Studio Mode:** migliorato `ArtifactWebView` con supporto isolato HTML5/SVG e barra di iterazione rapida contestuale.
- **Voice Mode & Dictation:** isolamento Swift 6 rigoroso su `AVAudioEngine` e `AVSpeechSynthesizer` con riduzione automatica del codice nella sintesi vocale.
- **Build Pipeline:** aggiornato `.github/workflows/build.yml` e `project.yml` con `wholemodule` Release optimization e `AppIcon` nativa inclusa.
