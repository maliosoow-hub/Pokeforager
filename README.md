# PokéForager Online — cuentas, guardado en la nube y mundo multijugador

Paquete listo para publicar el frontend en GitHub Pages y desplegar el backend en Supabase. El juego conserva el guardado local existente y añade cuentas, perfiles, sincronización de partidas y presencia visual de otros entrenadores.

## Qué hace

- Registro e inicio de sesión con nombre de usuario (no distingue mayúsculas/minúsculas) y PIN de 4 números.
- Perfil asociado a la cuenta y avatar elegido entre los Pokémon atrapados.
- Migración inicial: al crear la cuenta se sube la partida local `pokeforager_save_v3` si todavía no existe una partida en la nube.
- Al entrar desde otro dispositivo, descarga la partida de la nube y continúa desde allí.
- Guardado automático tras las acciones que ya llaman a `saveGame`, con debounce, además de respaldo cada 15 segundos y al ocultar la pestaña.
- Si se pierde Internet, el juego conserva el guardado local y marca la sincronización pendiente. Al volver la conexión intenta sincronizar.
- Control de revisión en la base de datos para no sobrescribir silenciosamente una partida más nueva abierta en otro dispositivo. Si hay conflicto, el perfil permite elegir entre cargar la nube o conservar/subir la partida local.
- Mundo geográfico compartido: los jugadores conectados se ven cuando están en la misma isla; se filtran las presencias de otras islas y se dibujan semitransparentes con su nombre.
- Las posiciones son temporales mediante Supabase Realtime Presence: no se guardan como progreso permanente y desaparecen al desconectarse.
- Cada cuenta mantiene su propio guardado: Pokémon, dinero, inventario, edificios, misiones y desbloqueos no se comparten ni se modifican entre jugadores.
- PIN almacenado como hash PBKDF2-SHA256 (310.000 iteraciones), nunca en el navegador.
- Bloqueo temporal tras 5 intentos fallidos en 10 minutos.
- Migraciones SQL y despliegue automático del backend mediante GitHub Actions.

## Requisito importante

GitHub Pages solo publica archivos estáticos. No almacena cuentas ni partidas. Para que funcione desde cualquier lugar necesitás crear un proyecto gratuito/de pago en Supabase (según sus límites vigentes). No se puede activar la nube hasta que el proyecto esté creado y se completen los datos de configuración indicados abajo. No compartas nunca la clave `service_role` o una `sb_secret_` en `pf-config.js` ni en GitHub.

## 1. Crear el backend Supabase

1. Entrá en https://supabase.com/ y creá un proyecto.
2. Guardá la contraseña de base de datos del proyecto en un lugar seguro.
3. En **Project Settings → API** copiá:
   - Project URL.
   - Publishable key (o la antigua `anon` key).
4. Abrí `pf-config.js` y reemplazá los dos valores de ejemplo:

```js
window.PF_CONFIG = {
  url: "https://TU-PROJECT-REF.supabase.co",
  anonKey: "TU_CLAVE_PUBLICA_PUBLISHABLE_O_ANON"
};
```

La clave pública puede estar en el frontend: las tablas están protegidas con RLS. Nunca uses la secret/service_role.

## 2. Configurar el despliegue automático desde GitHub

En tu repositorio `Pokeforager`:

1. Subí el contenido de esta carpeta a la raíz del repositorio (no subas la carpeta contenedora como un nivel extra).
2. Entrá en **Settings → Secrets and variables → Actions → New repository secret**.
3. Creá estos tres secretos:

| Nombre | Valor |
|---|---|
| `SUPABASE_ACCESS_TOKEN` | Token personal creado en Supabase → Account → Access Tokens. |
| `SUPABASE_PROJECT_REF` | Identificador del proyecto, visible en la URL o Project Settings → General. |
| `SUPABASE_DB_PASSWORD` | Contraseña de base de datos que elegiste al crear el proyecto. |

4. En GitHub abrí **Actions → Deploy PokéForager backend → Run workflow**.
5. Esperá a que termine en verde. El workflow aplica las migraciones SQL y despliega la función `account`.
6. En **Settings → Pages**, mantené GitHub Pages apuntando a la rama y carpeta donde publicaste `index.html` (normalmente `main` / root).

El workflow también se ejecuta cuando cambian archivos dentro de `supabase/` y se suben a `main`.

## 3. Estructura que debe quedar en la raíz de GitHub

```text
index.html
pf-config.js
README.md
backup/
  PokeForager_Sprites_Animados_Frente_Atras_original.html
supabase/
  config.toml
  migrations/
    0001_pokeforager.sql
    0002_safe_cloud_saves.sql
  functions/
    account/
      index.ts
.github/
  workflows/
    deploy-supabase.yml
```

## 4. Primera migración sin perder el progreso

1. Antes de publicar, no borres los datos del navegador que actualmente tiene tu partida.
2. Publicá los archivos y configurá Supabase.
3. Abrí https://maliosoow-hub.github.io/Pokeforager/ en el mismo navegador/dispositivo que contiene tu partida.
4. Abrí **👤 Cuenta** y creá el usuario con PIN de cuatro números.
5. Si esa cuenta no tenía partida en la nube, el juego copia automáticamente la partida local a Supabase.
6. Para comprobarlo, abrí el enlace en otro dispositivo o navegador, iniciá sesión con el mismo usuario y PIN y verificá que cargue el mismo progreso.
7. Creá otra cuenta en un segundo dispositivo para comprobar la presencia multijugador.

No borres el guardado local hasta verificar que la partida aparece correctamente en la nube y en otro dispositivo.

## 5. Cómo se guarda

- La partida se sigue guardando localmente como antes.
- Cuando hay sesión, los cambios se sincronizan a la nube después de las acciones de guardado y hay un respaldo automático cada 15 segundos.
- Al volver a tener conexión, se intenta subir la copia local pendiente.
- Si la misma cuenta se usa en dos dispositivos y ambos avanzan por separado, el sistema detecta la revisión distinta y no pisa silenciosamente los datos: muestra opciones para cargar la nube o subir la copia de este dispositivo.
- Para evitar conflictos, lo recomendable es jugar con una cuenta en un solo dispositivo a la vez.

## 6. Seguridad y límites

- El PIN de cuatro cifras solo tiene 10.000 combinaciones. El hash lento y el bloqueo de intentos dificultan ataques, pero no convierten un PIN corto en una contraseña fuerte. No reutilices una clave importante.
- El usuario se normaliza a minúsculas y admite letras ASCII, números y guion bajo, entre 3 y 18 caracteres.
- No hay recuperación automática de PIN olvidado porque el registro no pide correo. La recuperación deberá hacerla el administrador del proyecto; no existe un botón de recuperación inseguro.
- Los jugadores que se ven en el mapa son una presencia visual en tiempo real y solo aparecen si están en la misma isla. El mapa usa las coordenadas locales de cada partida; los datos de progreso siguen siendo individuales. Todavía no comparten combates, capturas, inventario, economía ni construcciones. Para intercambios, PvP, recursos compartidos o recompensas competitivas hace falta lógica autoritativa de servidor.
- GitHub Pages y Supabase deben estar disponibles; si el backend está caído, el guardado local del juego sigue funcionando y la nube se sincroniza cuando vuelve la conexión.

## 7. Archivos principales

- `index.html`: juego y panel de cuentas/perfil.
- `pf-config.js`: URL y clave pública del proyecto Supabase.
- `supabase/migrations/0001_pokeforager.sql`: perfiles, credenciales privadas, partidas y RLS.
- `supabase/migrations/0002_safe_cloud_saves.sql`: guardado atómico con control de revisiones.
- `supabase/functions/account/index.ts`: registro, inicio de sesión, hash del PIN y límite de intentos.
- `.github/workflows/deploy-supabase.yml`: despliegue de migraciones y función.
- `backup/`: HTML original sin modificar.
