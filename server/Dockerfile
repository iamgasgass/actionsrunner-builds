# Shortcut Signer server per Render (piano free): compila shortcut-sign e avvia server/app.py.
# Contesto di build: la cartella server/.

FROM debian:bookworm-slim AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      build-essential git ca-certificates pkg-config \
      libssl-dev libplist-dev zlib1g-dev liblzma-dev \
 && rm -rf /var/lib/apt/lists/*
# commit fissato di https://github.com/0xilis/shortcut-sign (MIT) per build riproducibili
ARG SHORTCUT_SIGN_COMMIT=61d0ba049fd746e0612464a01c91766bfb942e23
RUN git clone https://github.com/0xilis/shortcut-sign.git /src \
 && cd /src \
 && git checkout "$SHORTCUT_SIGN_COMMIT" \
 && git submodule update --init --recursive \
 && make CC=gcc \
 && test -x build/usr/bin/shortcut-sign

FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 libssl3 libplist3 zlib1g liblzma5 \
 && rm -rf /var/lib/apt/lists/*
COPY --from=build /src/build/usr/bin/shortcut-sign /usr/local/bin/shortcut-sign
COPY app.py /app/app.py
RUN useradd --system --no-create-home signer
USER signer
ENV PORT=10000 PYTHONUNBUFFERED=1
EXPOSE 10000
CMD ["python3", "/app/app.py"]
