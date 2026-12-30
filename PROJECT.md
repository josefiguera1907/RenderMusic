# Subsonic - Cliente de Escritorio para Servidores Subsonic/Navidrome

## Tecnologias

| Tecnologia | Uso |
|---|---|
| **Flutter 3.47.1** | Framework UI multiplataforma |
| **Dart 3.13.1** | Lenguaje de programacion |
| **media_kit 1.2.6** | Reproduccion de audio (basado en libmpv/FFmpeg) |
| **media_kit_libs_audio 1.0.7** | Dependencias nativas de audio para Windows/Linux/macOS |
| **provider 6.1.5** | State management |
| **http 1.6.0** | Consumo de API REST |
| **crypto 3.0.7** | Autenticacion MD5 (protocolo Subsonic) |
| **shared_preferences 2.5.5** | Persistencia local de configuracion |

## Plataformas Soportadas

- **Windows** (compilado y probado)
- **Linux**
- **macOS**
- **Web** (Chrome, Edge)

## Estructura del Proyecto

```
subsonic/
├── lib/
│   ├── main.dart                          # Entry point, inicializa providers y MediaKit
│   ├── app.dart                           # MaterialApp, routing, shell principal
│   │
│   ├── theme/
│   │   └── app_theme.dart                 # Tema oscuro estilo Spotify (#121212, #1DB954)
│   │
│   ├── models/
│   │   ├── server_config.dart             # Configuracion del servidor (URL, usuario, password)
│   │   ├── song.dart                      # Modelo de cancion (id, titulo, artista, duracion, coverArt)
│   │   ├── album.dart                     # Modelo de album
│   │   ├── artist.dart                    # Modelo de artista
│   │   └── playlist.dart                  # Modelo de playlist
│   │
│   ├── services/
│   │   ├── subsonic_api.dart              # API REST de Subsonic/Navidrome (auth MD5, endpoints)
│   │   └── audio_player_service.dart      # Servicio de audio con media_kit
│   │
│   ├── providers/
│   │   ├── auth_provider.dart             # Estado de conexion, auto-login, guardado de sesion
│   │   ├── player_provider.dart           # Estado del reproductor (play, pause, queue, shuffle)
│   │   └── library_provider.dart          # Estado de la biblioteca (albums, artistas, playlists)
│   │
│   ├── screens/
│   │   ├── login_screen.dart              # Pantalla de conexion al servidor
│   │   ├── home_screen.dart               # Inicio: albums recientes, random, starred
│   │   ├── library_screen.dart            # Biblioteca con tabs (All/Starred/Random)
│   │   ├── albums_screen.dart             # Grid de todos los albums
│   │   ├── artists_screen.dart            # Grid de artistas
│   │   ├── playlists_screen.dart          # Lista lateral + detalle de playlist
│   │   ├── search_screen.dart             # Busqueda con debounce (500ms)
│   │   └── settings_screen.dart           # Info del servidor + acciones
│   │
│   └── widgets/
│       ├── sidebar.dart                   # Navegacion lateral estilo Spotify
│       ├── player_bar.dart                # Barra inferior con controles y barra de progreso
│       ├── song_tile.dart                 # Fila de cancion con play, cover y agregar a cola
│       ├── album_card.dart                # Card de album con hover play
│       └── artist_card.dart               # Card circular de artista
│
├── build/windows/x64/runner/
│   └── Release/
│       ├── subsonic.exe                   # Ejecutable portable (~91 KB)
│       ├── flutter_windows.dll            # Runtime Flutter
│       ├── libmpv-2.dll                   # Motor de audio/video
│       └── data/                          # Assets y datos compilados
│
├── pubspec.yaml                           # Dependencias del proyecto
└── README.md
```

## Arquitectura

### Patron de diseño: Provider + Service Layer

```
┌─────────────┐    ┌──────────────┐    ┌────────────────┐
│   Screens   │───>│   Providers  │───>│    Services    │
│  (UI/Widget)│    │  (State Mgmt)│    │ (API/Audio)    │
└─────────────┘    └──────────────┘    └────────────────┘
       │                  │                     │
       ▼                  ▼                     ▼
  Material UI       ChangeNotifier       SubsonicApi (HTTP)
  Theme Spotify     notifyListeners      AudioPlayerService
                                         (media_kit/libmpv)
```

### Flujo de datos

1. **Conexion**: `AuthProvider` -> `SubsonicApi.ping()` -> guarda config en `SharedPreferences`
2. **Carga de biblioteca**: `LibraryProvider` -> llama endpoints en paralelo con `try/catch` individual
3. **Reproduccion**: `PlayerProvider` -> `AudioPlayerService` -> `media_kit` (libmpv)
4. **UI**: `Consumer` widgets reconstruyen solo cuando el provider notifica cambios

### Protocolo de autenticacion (Subsonic API)

```
Token = MD5(password + salt)
URL: /rest/<endpoint>?u=<user>&t=<token>&s=<salt>&v=1.16.1&c=SubsonicClient&f=json
```

## Endpoints de Navidrome Utilizados

| Endpoint | Funcion |
|---|---|
| `ping` | Verificar conexion con el servidor |
| `getAlbumList2` | Albums recientes, nuevos, frecuentes |
| `getAlbum` | Canciones de un album |
| `getArtists` | Lista de artistas |
| `getArtist` | Albums de un artista |
| `getPlaylists` | Lista de playlists |
| `getPlaylist` | Canciones de una playlist |
| `getRandomSongs` | Canciones aleatorias (Quick Play) |
| `getStarred2` | Canciones marcadas con estrella |
| `search3` | Busqueda de canciones |
| `getCoverArt` | Portadas de album/artista |
| `stream` | Stream de audio para reproduccion |
| `scrobble` | Registrar reproduccion |

## Colores del Tema (Estilo Spotify)

| Color | Hex | Uso |
|---|---|---|
| Negro | `#121212` | Fondo principal (scaffold) |
| Dark | `#181818` | Fondo de sidebar y player bar |
| Card | `#282828` | Tarjetas de album/artista |
| Hover | `#333333` | Estado hover y seleccion |
| Green | `#1DB954` | Acento principal (botones, activo) |
| Light | `#B3B3B3` | Texto secundario |
| White | `#FFFFFF` | Texto principal |
| Subtext | `#A7A7A7` | Texto terciario |

## Compilacion

```bash
# Desarrollo (debug)
flutter run -d windows

# Release (portable)
flutter build windows --release
# Salida: build/windows/x64/runner/Release/

# Web
flutter run -d chrome
```

## Tamano del Build

| Modo | Tamano |
|---|---|
| ZIP portable | ~18 MB |
| Release descomprimido | ~37 MB |
| subsonic.exe | 91 KB |
| flutter_windows.dll | 21 MB |
| libmpv-2.dll | 15 MB |
