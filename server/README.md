# Server di firma (Render, piano free)

Server HTTP che firma i file `.shortcut` **su Linux**, senza Mac: usa
[shortcut-sign](https://github.com/0xilis/shortcut-sign) (MIT, compilato a un commit fissato nel `Dockerfile`),
che produce la stessa firma "contatto" di `shortcuts sign --mode people-who-know-me` usando la chiave del
**tuo** Apple ID. L'app Shortcut Signer lo usa con il metodo **Server**.

Solo libreria standard di Python (`app.py`), nessuna dipendenza.

## Cosa serve (una volta): chiave e auth data del tuo Apple ID

La firma degli Shortcut è legata a un Apple ID: il server ha bisogno di

| Variabile | Contenuto |
|---|---|
| `SIGNING_KEY_B64` | la chiave privata ECDSA-P256 del tuo Apple ID, formato raw X9.63 (97 byte, inizia con `0x04`), in base64 |
| `SIGNING_AUTH_B64` | gli auth data (plist con la catena di certificati) in base64 |
| oppure `SIGNING_TEMPLATE_B64` | uno Shortcut **già firmato con il tuo Apple ID**, in base64: il server ne estrae gli auth data |

In alternativa al base64 puoi fornire ciascun valore come **file** (i "Secret Files" di Render) e indicarne
il percorso con `SIGNING_KEY_FILE`, `SIGNING_AUTH_FILE`, `SIGNING_TEMPLATE_FILE`. Conviene per lo Shortcut
modello, che spesso supera il limite di dimensione delle variabili d'ambiente.

Chiave e auth data si estraggono con [appleid-key-dumper](https://github.com/0xilis/appleid-key-dumper)
(stesso autore di shortcut-sign) da un **iPhone/iPad con jailbreak rootful** (salva in
`/var/mobile/Documents/appleid-key-dumper`) oppure da un Mac con AMFI disattivato. Apple non offre un modo
ufficiale: senza questa estrazione nessun server Linux può produrre firme che iOS accetta.

Converti in base64 su una riga, ad esempio:

```sh
base64 -i chiave.dat | tr -d '\n'      # SIGNING_KEY_B64
base64 -i authdata.plist | tr -d '\n'  # SIGNING_AUTH_B64
```

**Sono credenziali del tuo Apple ID**: mettile solo nelle variabili segrete di Render, mai nel repository.

## Deploy su Render

1. Render → **New → Blueprint** → scegli questo repository: `render.yaml` crea il servizio web
   `shortcut-signer` (Docker, piano free, cartella `server/`).
2. Imposta `SIGNING_KEY_B64` e `SIGNING_AUTH_B64` (o `SIGNING_TEMPLATE_B64`). `SIGN_API_TOKEN` viene generato
   da Render: copialo.
3. Apri `https://<nome>.onrender.com/health`: deve rispondere con `"signing_ready": true`.
4. Nell'app: **Impostazioni → Server di firma** → indirizzo + token → *Salva e prova*.

Il piano free addormenta il servizio dopo 15 minuti senza richieste: la prima firma dopo una pausa attende
circa un minuto (l'app lo prevede).

## API

Tutte le richieste `POST` vogliono `Authorization: Bearer <SIGN_API_TOKEN>`.

| Metodo | Percorso | Corpo | Risposta |
|---|---|---|---|
| `GET` | `/health` | — | JSON: `signing_ready`, `signing_error`, `token_configured`, versione |
| `POST` | `/sign?name=Nome` | il file `.shortcut` (plist XML/binaria; uno già firmato viene estratto e firmato di nuovo) | lo Shortcut firmato (`Nome-firmato.shortcut`), header `X-Signature-Verified` |
| `POST` | `/verify` | uno Shortcut firmato | JSON: `verified`, output di verify e info |

```sh
curl -H "Authorization: Bearer $TOKEN" --data-binary @ClassicLS.shortcut \
  "https://<nome>.onrender.com/sign?name=ClassicLS" -o ClassicLS-firmato.shortcut
```

Limiti: file fino a 25 MB, 4 firme in parallelo, 60 s per operazione. I file restano solo in una cartella
temporanea durante la richiesta; i log non contengono né file né token.

## Prova automatica

`.github/workflows/server.yml` compila l'immagine Docker su Ubuntu e prova il server con la chiave e i dati di test di shortcut-sign (firma, nuova firma di uno Shortcut iCloud, verify, autenticazione, input non valido).
