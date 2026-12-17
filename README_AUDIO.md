# PokéForager — Administrador de audio independiente

Este ZIP conserva el HTML original y agrega al final un módulo separado llamado **Administrador de audio**.

## Qué incluye
- Control de volumen general, música, efectos y onomatopeyas.
- Playlists por isla, batalla salvaje, Pokémon raro/legendario, entrenadores, gimnasios, Rocket, pesca, eventos y menús.
- Controles de reproducir, pausar, siguiente y detener.
- Prueba independiente de efectos y onomatopeyas.
- Directorios separados para efectos, música y sonidos de Pokémon.
- Carpetas individuales para los 151 Pokémon de Kanto.

## Cómo agregar música
1. Copiá los MP3/OGG dentro de la carpeta correspondiente. Ejemplo: `audio/music/battles/wild/`.
2. Abrí el `playlist.json` de esa carpeta.
3. Agregá los nombres exactos de archivo dentro de `tracks`, por ejemplo:
   ```json
   {
     "name": "wild",
     "tracks": ["ruta-bosque.mp3", "batalla-01.ogg"]
   }
   ```
4. Guardá y subí todo respetando las rutas.

La playlist reproduce en orden, avanza al terminar y vuelve al principio. Si una pista falla, intenta la siguiente.

## Cómo agregar efectos u onomatopeyas
1. Copiá el archivo en la carpeta elegida.
2. Editá el `sounds.json` de esa carpeta y agregá el nombre dentro de `sounds`:
   ```json
   {
     "name": "ui",
     "sounds": ["click.ogg", "confirmacion.wav"]
   }
   ```

## Conexión desde el código del juego
El administrador expone `window.PokeForagerAudio`:
- `PokeForagerAudio.setContext('music/battles/wild')`
- `PokeForagerAudio.playEffect('effects/capture')`
- `PokeForagerAudio.playOnomatopoeia('onomatopoeias/attacks')`
- `PokeForagerAudio.stop()`

El panel permite probar audio sin conectar todavía cada evento del juego. Para que cambie automáticamente al entrar en cada batalla/isla/pesca, el código del juego debe llamar `setContext(...)` en los eventos correspondientes. Este ZIP no modifica la lógica de combate ni los movimientos Pokémon.

## Importante
- Los directorios incluyen manifiestos vacíos y estructura lista, no canciones ni efectos con copyright.
- Los navegadores web no permiten listar libremente los archivos de una carpeta publicada. Por eso cada carpeta tiene un JSON que enumera sus audios.
- Para probar en GitHub Pages, subí `index.html` y la carpeta `audio` manteniendo la misma estructura.
- Conviene probar desde un servidor web/GitHub Pages; abrir el HTML directamente como `file://` puede bloquear `fetch()` de los JSON.
