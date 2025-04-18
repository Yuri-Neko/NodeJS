FROM --platform=$TARGETOS/$TARGETARCH node:23-bookworm-slim

LABEL author="Takamori Ren" maintainer="ren@takamori.xyz"

ARG DEBIAN_FRONTEND=noninteractive

# Add container user and set stop signal
RUN useradd -m -d /home/container container
STOPSIGNAL SIGINT

# Enable non-free repositories and install dependencies
RUN sed -i 's/main$/main contrib non-free/g' /etc/apt/sources.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        ffmpeg \
        iproute2 \
        git \
        sqlite3 \
        libsqlite3-dev \
        python3 \
        python3-dev \
        ca-certificates \
        dnsutils \
        tzdata \
        zip \
        tar \
        curl \
        build-essential \
        libtool \
        iputils-ping \
        chromium \
        libnss3 \
        tini \
        imagemagick \
        wget \
        gnupg \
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
    && npm install pm2 -g \
    && curl -s https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | bash \
    && apt-get install -y speedtest \
    && apt-get clean \
    && apt-get install -y unrar 2>&1 \
    && rm -rf /var/lib/apt/lists/*

# Install Node.js global tools
RUN npm install --global npm@latest typescript ts-node @types/node && \
    corepack enable && \
    corepack prepare pnpm@latest --activate

# Switch to non-root user
USER container
ENV USER=container HOME=/home/container
WORKDIR /home/container

# Copy entrypoint script
COPY --chown=container:container entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/entrypoint.sh"]
