FROM        --platform=$TARGETOS/$TARGETARCH node:21-bookworm-slim

LABEL       author="Ren Takamori" maintainer="ren@takamori.xyz"

ARG         DEBIAN_FRONTEND=noninteractive

# add container user and set stop signal
RUN         useradd -m -d /home/container container
STOPSIGNAL  SIGINT

# Install dependencies (ffmpeg, puppeteer deps, imagemagick, aria2, etc.)
RUN         apt update && apt -y install \
                ffmpeg \
                iproute2 \
                git \
                sqlite3 \
                libsqlite3-dev \
                python3 \
                python3-dev \
                ca-certificates \
                chromium \
                dnsutils \
                tzdata \
                zip \
                unzip \
                tar \
                curl \
                aria2 \
                build-essential \
                libtool \
                iputils-ping \
                libnss3 \
                tini \
                imagemagick \
                wget \
                gnupg \
                jq \
                fonts-liberation \
                libappindicator3-1 \
                libasound2 \
                libatk-bridge2.0-0 \
                libatk1.0-0 \
                libgtk-3-0 \
                libnspr4 \
                libx11-xcb1 \
                libxcomposite1 \
                libxcursor1 \
                libxdamage1 \
                libxi6 \
                libxrandr2 \
                libxshmfence1 \
                libxss1 \
                libxtst6 \
                lsb-release \
                x11-utils \
                libgbm-dev \
                --no-install-recommends \
            && npm install pm2 -g \
            # Add Ookla Speedtest CLI installation
            && curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | bash \
            && apt-get install -y speedtest \
            # Install Cloudflared
            && wget -q https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$(dpkg --print-architecture) -O /usr/local/bin/cloudflared \
            && chmod +x /usr/local/bin/cloudflared \
            && apt-get clean \
            && rm -rf /var/lib/apt/lists/*

# Install Node.js global tools (install pnpm directly instead of corepack@latest which requires Node 22+)
RUN         npm install --global typescript ts-node @types/node pnpm

# Create directory for Cloudflare Tunnel and fix permissions (Run as root)
RUN         mkdir -p /home/container/.cloudflared \
            && chown -R container:container /home/container/.cloudflared

# Switch to non-root user
USER        container
ENV         USER=container HOME=/home/container
WORKDIR     /home/container

# Copy entrypoint script
COPY        --chown=container:container entrypoint.sh /entrypoint.sh
RUN         chmod +x /entrypoint.sh

ENTRYPOINT  ["/usr/bin/tini", "-g", "--"]
CMD         ["/entrypoint.sh"]
