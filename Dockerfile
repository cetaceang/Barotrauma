# syntax=docker/dockerfile:1
FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl lib32gcc-s1 lib32stdc++6 libcurl4 \
        libgssapi-krb5-2 libicu72 libssl3 libstdc++6 zlib1g \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 1000 steam \
    && useradd --uid 1000 --gid steam --home-dir /data/home \
        --no-create-home --shell /usr/sbin/nologin steam \
    && install -d -o steam -g steam /data \
    && install -d /opt/barotrauma \
    && curl --fail --show-error --silent --location --retry 3 \
        https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz \
        --output /opt/barotrauma/steamcmd_linux.tar.gz \
    && tar -tzf /opt/barotrauma/steamcmd_linux.tar.gz >/dev/null

COPY --chmod=755 docker/entrypoint.sh /opt/barotrauma/entrypoint.sh
COPY docker/serversettings.xml /opt/barotrauma/serversettings.xml

ENV HOME=/data/home LANG=C.UTF-8
USER steam
WORKDIR /data
EXPOSE 27015/udp 27016/udp
ENTRYPOINT ["/opt/barotrauma/entrypoint.sh"]
CMD ["-simpleio"]
