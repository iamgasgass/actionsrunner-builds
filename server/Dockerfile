# Shortcut Signer server per Render (piano free): compila shortcut-sign e avvia server/app.py.
# Contesto di build: la cartella server/.
#
# Base: Debian trixie, che ha libplist >= 2.3 (serve a shortcut-sign: plist_from_memory a 4
# argomenti, PLIST_ERR_SUCCESS). Bookworm ha libplist 2.2 e la build fallisce.
#
# Stage unico: così le librerie usate per compilare sono esattamente quelle presenti a runtime
# (niente nomi di pacchetto da indovinare tra una versione di Debian e l'altra).

FROM debian:trixie-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      python3 git ca-certificates \
      build-essential pkg-config libssl-dev libplist-dev zlib1g-dev liblzma-dev \
 && rm -rf /var/lib/apt/lists/*

# commit fissato di https://github.com/0xilis/shortcut-sign (MIT) per build riproducibili
ARG SHORTCUT_SIGN_COMMIT=61d0ba049fd746e0612464a01c91766bfb942e23
RUN git clone https://github.com/0xilis/shortcut-sign.git /src \
 && cd /src \
 && git checkout "$SHORTCUT_SIGN_COMMIT" \
 && git submodule update --init --recursive \
 && make CC=gcc \
 && test -x build/usr/bin/shortcut-sign \
 && install -m0755 build/usr/bin/shortcut-sign /usr/local/bin/shortcut-sign \
 && rm -rf /src

COPY app.py /app/app.py
RUN useradd --system --no-create-home signer
USER signer
ENV PORT=10000 PYTHONUNBUFFERED=1
EXPOSE 10000
CMD ["python3", "/app/app.py"]
