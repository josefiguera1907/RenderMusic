# Jam relay

Servidor WebSocket que permite hostear y unirse a Jams desde cualquier red, incluida la versión web de RenderMusic servida por HTTPS.

El anfitrión conserva toda la lógica de la sala (miembros, permisos, sincronización). El relay solo reparte mensajes entre el anfitrión y sus invitados. Las salas viven en memoria; el token de la sala es el único secreto, igual que en un Jam directo por LAN.

## Protocolo

```
GET /jam?room=ROOM&host=1&max=8   el anfitrión reclama ROOM
GET /jam?room=ROOM                un invitado entra en ROOM
GET /healthz                      200 ok
```

Los frames son texto JSON. Los campos que empiezan por `_` son del relay y nunca llegan a un invitado:

| Dirección | Frame | Significado |
|---|---|---|
| relay → host | `{"t":"_open","_id":ID}` | Un invitado se conectó |
| relay → host | `{"t":"_close","_id":ID}` | Un invitado se fue |
| relay → host | `{...frame invitado, "_from":ID}` | Mensaje de un invitado |
| host → relay | `{"t":"_close","_id":ID}` | Expulsar a un invitado |
| host → relay | `{"t":"_end"}` | Cerrar la sala |
| host → relay | `{...frame, "_to":ID}` | Solo a ese invitado |
| host → relay | `{...frame, "_except":ID}` | A todos salvo a ese |
| relay → invitado | frames del host sin campos `_`, o `{"t":"error","message":"no-host" \| "room-full" \| "bad-room" \| "busy"}` |

El primer frame de cada invitado (`hello`) se guarda para repetirlo si el anfitrión se reconecta: los invitados permanecen en la sala durante una caída de red del anfitrión (periodo de gracia de 30 s).

## Ejecutar

```bash
cd jam_relay && dart run bin/jam_relay.dart        # local, puerto 8787
```

Variables de entorno: `JAM_RELAY_PORT` (8787), `JAM_RELAY_ADDRESS` (0.0.0.0), `JAM_RELAY_MAX_GUESTS` (16), `JAM_RELAY_GRACE_SECONDS` (30).

## Desplegar

```bash
docker build -t rendermusic-jam-relay jam_relay
docker network create rendermusic_internal
docker run -d --name rendermusic-relay --restart unless-stopped \
  --network rendermusic_internal rendermusic-jam-relay
```

El relay no publica puertos: nginx (`rendermusic-web`) le pasa las conexiones WebSocket de `/jam` a través de la red `rendermusic_internal`:

```nginx
location /jam {
    proxy_pass http://rendermusic-relay:8787;
    proxy_http_version 1.1;
    proxy_set_header Upgrade    $http_upgrade;
    proxy_set_header Connection $connection_upgrade;
    proxy_set_header Host       $host;
    proxy_read_timeout 3600s;
}
```

Los tests viven en la app (`test/jam_relay_test.dart`) porque ejercitan el relay junto con el `JamServer` y el `JamClient` reales.

## Comprobar un despliegue

Desde la raíz de la app, contra el relay publicado (usa la dirección por defecto de la app, o pasa otra):

```bash
dart run --packages=.dart_tool/package_config.json jam_relay/tool/e2e.dart
```

Hostea una sala con el código real de la app, une un invitado, comprueba mensajes en ambos sentidos, la expulsión y el rechazo `no-host`, y termina con `E2E: TODO OK`.
