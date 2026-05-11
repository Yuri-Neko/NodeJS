FROM --platform=$TARGETOS/$TARGETARCH node:22-bookworm-slim

LABEL author="Takamori Ren" maintainer="ren@takamori.xyz"

ARG DEBIAN_FRONTEND=noninteractive

RUN useradd -m -d /home/container container
STOPSIGNAL SIGINT

RUN apt update && apt -y install \
    ffmpeg iproute2 git sqlite3 libsqlite3-dev python3 python3-dev \
    ca-certificates dnsutils tzdata zip tar curl build-essential libtool \
    iputils-ping chromium libnss3 tini imagemagick wget gnupg fonts-liberation \
    libappindicator3-1 libasound2 libatk-bridge2.0-0 libatk1.0-0 libgtk-3-0 \
    libnspr4 libx11-xcb1 libxcomposite1 libxcursor1 libxdamage1 libxi6 \
    libxrandr2 libxshmfence1 libxss1 libxtst6 lsb-release x11-utils libgbm-dev \
    jq \
    --no-install-recommends && \
    curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | bash && \
    apt-get install -y speedtest && \
    curl -L https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$(dpkg --print-architecture) \
    -o /usr/local/bin/cloudflared && \
    chmod +x /usr/local/bin/cloudflared && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

RUN npm install -g pm2 typescript ts-node @types/node && \
    corepack enable && \
    corepack prepare pnpm@latest --activate

RUN mkdir -p /home/container/.cloudflared && \
    chown container:container /home/container/.cloudflared

USER container
ENV USER=container HOME=/home/container
WORKDIR /home/container

COPY --chown=container:container entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD cloudflared tunnel list || exit 1

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/entrypoint.sh"]
