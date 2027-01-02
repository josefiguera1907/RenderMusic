# Relay de Jam: se compila con el SDK de Dart y corre como binario nativo
# sobre una imagen minima. nginx (rendermusic-web) le pasa los WebSockets.
#
#   docker build -t rendermusic-jam-relay jam_relay

FROM dart:stable AS build
WORKDIR /src
COPY pubspec.yaml ./
RUN dart pub get
COPY bin ./bin
COPY lib ./lib
RUN mkdir -p /out && dart compile exe bin/jam_relay.dart -o /out/jam_relay

FROM debian:stable-slim
COPY --from=build /out/jam_relay /usr/local/bin/jam_relay
USER 10000:10000
ENV JAM_RELAY_PORT=8787
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD ["jam_relay", "--healthcheck"]
ENTRYPOINT ["jam_relay"]
