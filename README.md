# Onda

Reproductor de música para Android, hecho en Flutter. Funciona sin internet, con Bluetooth y con Android Auto.

## Qué hace (v1.0)

- Lee la música del teléfono (MediaStore) y la muestra por canciones, álbumes y artistas, con búsqueda.
- Reproduce en segundo plano, con controles en la notificación y en la pantalla de bloqueo.
- Controles desde audífonos, parlantes y carros Bluetooth; pausa sola al desconectarlos y en llamadas.
- Android Auto: biblioteca, favoritas, recientes y listas en la pantalla del carro.
- Aleatorio, repetir (todo o una), cola de reproducción, recordar la última canción y el segundo.
- Favoritas, recientes y listas propias (SQLite local).
- Ecualizador con 6 perfiles y temporizador para dormir.
- Dos temas: Lima y Formal.

## Arquitectura

Capas limpias por funcionalidad (`features/library`, `features/player`, `features/playlists`).

| Patrón | Dónde |
|---|---|
| Repository | `TrackRepository`, `PlaylistRepository` |
| Adapter | `AudioEngine` → `JustAudioEngine` |
| Facade | `PlayerController` |
| Command | `OndaAudioHandler` (audio_service) |
| Observer | Streams + Riverpod |
| State | `PlayerPhase` |
| Strategy | `RepeatStrategy` |
| Inyección de dependencias | Providers de Riverpod |

## Cómo se compila

GitHub Actions (`.github/workflows/build.yml`) genera el proyecto Android con `flutter create`,
copia `app/lib`, `app/test` y `app/android_overlay`, analiza, prueba, compila y firma el APK.
El APK queda en **Releases**.

La firma usa los secretos `ONDA_KEYSTORE_B64` y `ONDA_KEYSTORE_PASS`. Guarda una copia de la llave:
si se pierde, los teléfonos no aceptarán actualizaciones.

## Android Auto con APK

Si la app se instala por APK (no desde Play Store), en cada teléfono: abre Android Auto ›
toca varias veces la versión para activar el modo desarrollador › menú ⋮ › Configuración para
desarrolladores › activa **Fuentes desconocidas**.
