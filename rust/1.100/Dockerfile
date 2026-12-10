FROM --platform=$TARGETOS/$TARGETARCH cloudflare/cloudflared:latest AS cloudflared
FROM --platform=$TARGETOS/$TARGETARCH rust:1.100-slim-bookworm

LABEL author="Takamori Ren" maintainer="ren@takamori.xyz"

ARG DEBIAN_FRONTEND=noninteractive

RUN useradd -m -d /home/container container
STOPSIGNAL SIGINT

RUN apt-get update && apt-get -y install --no-install-recommends \
    build-essential pkg-config libssl-dev openssl \
    sqlite3 libsqlite3-dev \
    git curl wget ca-certificates gnupg \
    iproute2 iputils-ping dnsutils tzdata lsb-release procps \
    zip unzip tar aria2 ffmpeg tini jq \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

COPY --from=cloudflared /usr/local/bin/cloudflared /usr/local/bin/cloudflared

RUN mkdir -p /home/container/.cloudflared /home/container/.cargo && \
    chown -R container:container /home/container/.cloudflared /home/container/.cargo

USER container
ENV USER=container \
    HOME=/home/container \
    RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/home/container/.cargo \
    PATH="/home/container/.cargo/bin:/usr/local/cargo/bin:${PATH}"
WORKDIR /home/container

COPY --chown=container:container entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/entrypoint.sh"]
