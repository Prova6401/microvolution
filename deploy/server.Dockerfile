# Richiede l'esportazione "Linux Server" in builds/server (vedi docs/DEPLOYMENT.md).
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl && rm -rf /var/lib/apt/lists/* && useradd -r -m game
WORKDIR /srv/game
COPY builds/server/ ./
RUN chmod +x microvolution_server.x86_64
USER game
ENV MV_PORT=24560 MV_WS_PORT=24561 MV_HEALTH_PORT=24562
EXPOSE 24560/udp 24561/tcp 24562/tcp
HEALTHCHECK --interval=15s --timeout=3s CMD curl -fsS http://127.0.0.1:24562/health || exit 1
CMD ["./microvolution_server.x86_64", "--headless", "res://server/server_main.tscn"]
