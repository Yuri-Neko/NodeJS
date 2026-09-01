FROM --platform=$TARGETOS/$TARGETARCH python:3.13-slim-bookworm

LABEL author="Michael Parker" maintainer="parker@pterodactyl.io"

ENV DEBIAN_FRONTEND=noninteractive
ENV USER=container
ENV HOME=/home/container
ENV PYTHONUNBUFFERED=1
ENV PIP_NO_CACHE_DIR=1

RUN apt-get update \
    && apt-get install -y \
        git \
        gcc \
        g++ \
        ca-certificates \
        dnsutils \
        curl \
        iproute2 \
        ffmpeg \
        procps \
        tini \
    && rm -rf /var/lib/apt/lists/* \
    && useradd -m -d /home/container container

USER container
WORKDIR /home/container

# Install Python dependencies
RUN python -m pip install --user \
    colorama==0.4.6 \
    patchright==1.61.2 \
    playwright==1.62.0 \
    python-dotenv==1.2.2 \
    Requests==2.34.2 \
    scrapling==0.4.11 \
    tldextract==5.3.1 \
    curl_cffi==0.13.0 \
    msgspec \
    browserforge

# Install Chromium during image build
RUN python -m patchright install chromium

STOPSIGNAL SIGINT

COPY --chown=container:container ./../entrypoint.sh /entrypoint.sh

RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]

CMD ["/entrypoint.sh"]
