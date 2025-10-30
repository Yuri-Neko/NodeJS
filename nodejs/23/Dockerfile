FROM --platform=$TARGETOS/$TARGETARCH node:23-bookworm-slim

LABEL author="Takamori Ren" maintainer="ren@takamori.xyz"

ARG DEBIAN_FRONTEND=noninteractive

# Add container user and set stop signal
RUN useradd -m -d /home/container container
STOPSIGNAL SIGINT

# Install dependencies - optimized version
RUN apt update && apt -y install \
    ffmpeg iproute2 git sqlite3 libsqlite3-dev python3 python3-dev \
    ca-certificates dnsutils tzdata curl build-essential libtool \
    iputils-ping chromium libnss3 tini wget \
    --no-install-recommends && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Switch to non-root user early
USER container
ENV USER=container HOME=/home/container
WORKDIR /home/container

# Set environment variables for optimization
ENV NPM_CONFIG_CACHE=/home/container/.npm
ENV PLAYWRIGHT_BROWSERS_PATH=/home/container/.playwright
ENV NODE_ENV=production

# CRITICAL: Prevent building from source to save space
ENV npm_config_build_from_source=false
ENV npm_config_yes=true

# Increase memory limit for Node.js
ENV NODE_OPTIONS="--max-old-space-size=4096"

# Copy package files first for better caching
COPY --chown=container:container package*.json ./

# Install dependencies with specific flags
RUN npm install --build-from-source=false --fallback-to-build=false

# Copy the rest of the application
COPY --chown=container:container . .

# Copy entrypoint script
COPY --chown=container:container entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/entrypoint.sh"]
