FROM --platform=$TARGETOS/$TARGETARCH node:23-bookworm-slim

LABEL author="Takamori Ren" maintainer="ren@takamori.xyz"

ARG DEBIAN_FRONTEND=noninteractive

# Add container user and set stop signal
RUN useradd -m -d /home/container container
STOPSIGNAL SIGINT

# Install dependencies and clean up
RUN apt update && apt -y install \
    ffmpeg iproute2 git sqlite3 libsqlite3-dev python3 python3-dev \
    ca-certificates dnsutils tzdata zip tar curl build-essential libtool \
    iputils-ping chromium libnss3 tini imagemagick wget gnupg fonts-liberation \
    libappindicator3-1 libasound2 libatk-bridge2.0-0 libatk1.0-0 libgtk-3-0 \
    libnspr4 libx11-xcb1 libxcomposite1 libxcursor1 libxdamage1 libxi6 \
    libxrandr2 libxshmfence1 libxss1 libxtst6 lsb-release x11-utils libgbm-dev \
    unzip cmake ninja-build pkg-config \
    --no-install-recommends && \
    npm install pm2 -g && \
    curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | bash && \
    apt-get install -y speedtest && \
    # Install Cloudflared
    curl -L https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$(dpkg --print-architecture) -o /usr/local/bin/cloudflared && \
    chmod +x /usr/local/bin/cloudflared && \
    # Install Bun
    curl -fsSL https://bun.sh/install | bash && \
    mv /root/.bun/bin/bun /usr/local/bin/bun && \
    # Clean up
    apt-get clean && rm -rf /var/lib/apt/lists/*

# Install Node.js global tools dan Playwright
RUN npm install --global npm@latest typescript ts-node @types/node playwright && \
    npx playwright install chromium && \
    corepack enable && corepack prepare pnpm@latest --activate

# Install additional build tools for native modules
RUN npm install -g node-gyp cmake-js

# Create directory for Cloudflare Tunnel
RUN mkdir -p /home/container/.cloudflared && \
    chown container:container /home/container/.cloudflared

# Switch to non-root user
USER container
ENV USER=container HOME=/home/container
WORKDIR /home/container

# Set environment variables for native module compilation
ENV npm_config_build_from_source=true
ENV npm_config_yes=true

# Copy entrypoint script
COPY --chown=container:container entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Health check for Cloudflare Tunnel (optional)
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD cloudflared tunnel list || exit 1

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/entrypoint.sh"]
