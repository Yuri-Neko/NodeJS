FROM --platform=$TARGETOS/$TARGETARCH python:3.13-slim-bookworm

LABEL author="Michael Parker" maintainer="parker@pterodactyl.io"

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

ENV USER=container
ENV HOME=/home/container
ENV PYTHONUNBUFFERED=1
ENV PIP_NO_CACHE_DIR=1

WORKDIR /home/container

STOPSIGNAL SIGINT

COPY --chown=container:container ./../entrypoint.sh /entrypoint.sh

RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/usr/bin/tini", "-g", "--"]

CMD ["/entrypoint.sh"]
