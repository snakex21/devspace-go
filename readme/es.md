# DevSpace

**Deja que ChatGPT, Claude u otra aplicación de IA trabajen en los proyectos de tu propio ordenador con Windows.**

DevSpace es un pequeño servidor MCP local para Windows. Tu aplicación de IA se conecta a él a través de un túnel público y luego puede leer, buscar, editar y ejecutar código en tus carpetas locales. Los archivos permanecen en tu ordenador y nada se sube a un servicio adicional: DevSpace solo abre el túnel y responde a las solicitudes de la aplicación de IA.

![Ventana de DevSpace en ejecución](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [otros idiomas](../README.md)

## Contenido

- [Inicio rápido](#inicio-rápido)
- [La ventana](#la-ventana)
- [Ajustes](#ajustes)
- [Túneles y su orden](#túneles-y-su-orden)
- [Conectar ChatGPT, Claude y Gemini](#conectar-chatgpt-claude-y-gemini)
- [Lo que puede hacer la IA](#lo-que-puede-hacer-la-ia)
- [Seguridad](#seguridad)
- [Actualizaciones](#actualizaciones)
- [Solución de problemas](#solución-de-problemas)
- [Compilar desde el código fuente](#compilar-desde-el-código-fuente)

## Inicio rápido

1. Descarga `devspace-gui.exe` desde [Releases](https://github.com/snakex21/devspace-go/releases) y colócalo en su propia carpeta, por ejemplo `C:\DevSpace`. `devspace.exe` es el mismo servidor sin ventana, para una consola.
2. Para una dirección pública estable, obtén una cuenta gratuita de [ngrok](https://ngrok.com). Coloca `ngrok.exe` en una carpeta `tools` junto a DevSpace, ejecuta `ngrok config add-authtoken <tu token>` una vez y copia tu dominio estático gratuito (por ejemplo `name.ngrok-free.app`) desde el panel de ngrok.
3. Haz doble clic en `devspace-gui.exe`. En el primer inicio escribe un archivo `devspace.toml` comentado junto a sí mismo e inicia el servidor y el túnel.
4. En la pestaña **Ajustes**, añade tus carpetas de proyectos y pega el dominio de ngrok; después haz clic en **Guardar** y **Reiniciar**.
5. Haz clic en **Copiar** junto a «Dirección del servidor MCP» y añade esa dirección en tu aplicación de IA (consulta [Conexión](#conectar-chatgpt-claude-y-gemini)).

No se necesita instalador ni línea de comandos. Todos los ajustes están en la ventana y en `devspace.toml`; ambos se mantienen sincronizados.

## La ventana

**Resumen** muestra:

- la **Dirección del servidor MCP**: la dirección pública con la ruta secreta. Permanece oculta hasta que haces clic en **Mostrar**; **Copiar** la copia;
- el **Túnel** en uso y su estado;
- el **Dirección local** (`http://127.0.0.1:7676/mcp`) y el archivo de ajustes;
- **Iniciar**, **Detener** y **Reiniciar**, y **¿Cómo conectar?**;
- el **Registro**: una línea por cada llamada a herramienta que hace la IA (qué, dónde, el resultado y la hora), además de mensajes de conexión y errores. Fíltralo con Todo / Herramientas / Conexión / Errores, o búscalo.

![Cómo conectar](../docs/img/en-help.png)

Si ya hay otra instancia de DevSpace en el mismo puerto (por ejemplo, la versión de consola), la ventana lo indica y ofrece **Tomar el control** o **Solo ver**.

DevSpace puede iniciarse con Windows (un acceso directo en tu carpeta de Inicio) y puede quedarse en el área de notificación. El icono de la bandeja muestra el estado, y su menú tiene Mostrar, Copiar dirección, Reiniciar y Salir.

## Ajustes

![Ajustes](../docs/img/en-settings-dark.png)

| Sección | Lo que configuras |
|---|---|
| Dirección local | Dirección de escucha (`127.0.0.1` = solo este ordenador, recomendado) y puerto (por defecto `7676`). |
| Carpetas | Carpetas de proyectos que la IA puede abrir; la primera es la predeterminada. **Acceso fuera del proyecto**: Todo el ordenador (por defecto), Carpetas indicadas o Solo el proyecto. |
| Apariencia e idioma | 48 idiomas (o el idioma de Windows), tema Claro, Oscuro o Sistema, nivel de detalle del registro. |
| Iniciar | Iniciar el servidor y el túnel al abrir la ventana (activado por defecto); iniciar con Windows; mantener el icono en el área de notificación. |
| Túnel | El orden de los túneles, el dominio de ngrok y la ruta de `ngrok.exe`, una dirección permanente de Cloudflare y su token, la ruta secreta. |
| Actualizaciones | Buscar actualizaciones, y si se comprueba al iniciar (como máximo una vez al día). |
| Restaurar | **Restaurar la configuración predeterminada**: el archivo actual se guarda como `devspace.toml.bak-<fecha-hora>`; la ruta secreta se conserva salvo que pidas una nueva. Cada sección también tiene su propio enlace **Restaurar valores predeterminados**. |

Los cambios se guardan con **Guardar**. Algunos (puerto, túnel) se aplican después de **Reiniciar**; la ventana te avisa.

## Túneles y su orden

La aplicación de IA funciona en la nube, así que necesita una dirección HTTPS pública que lleve a tu ordenador. DevSpace prueba los túneles desde la parte superior de la lista y usa el primero que funcione:

![Orden de los túneles](../docs/img/en-tunnels-dark.png)

| Túnel | Dirección | Qué necesita |
|---|---|---|
| Dirección permanente de Cloudflare | Tu propio nombre de host, nunca cambia | Un dominio en Cloudflare y un token de túnel de Cloudflare Zero Trust; `cloudflared.exe` en `tools`. |
| **ngrok (recomendado)** | Tu dominio estático gratuito, nunca cambia | Una cuenta gratuita de ngrok, `ngrok.exe` en `tools`, el authtoken guardado con `ngrok config add-authtoken` y el dominio en Ajustes. |
| Túnel rápido de Cloudflare | Aleatoria, nueva en cada inicio | `cloudflared.exe` en `tools`. Sin cuenta. |
| pinggy | Aleatoria, nueva en cada inicio | `ssh.exe` (incluido en Windows). Sin cuenta; las sesiones gratuitas tienen tiempo limitado. |

Una dirección estable es importante: con una aleatoria tienes que pegar la nueva dirección en tu aplicación de IA después de cada reinicio. Por eso ngrok con un dominio estático gratuito es la opción recomendada. Desmarca un túnel para omitirlo, usa las flechas para cambiar el orden o establece `provider = 'off'` en `devspace.toml` para que DevSpace funcione solo en local.

Cuando el túnel se cae (suspensión, cambio de red, límite del proveedor), DevSpace lo detecta y vuelve a conectarse, cambiando al siguiente túnel si es necesario.

## Conectar ChatGPT, Claude y Gemini

Copia la **Dirección del servidor MCP** desde la ventana. Tiene este aspecto: `https://name.ngrok-free.app/mcp/<secret>`. Añádela en tu aplicación de IA como servidor MCP remoto. DevSpace usa el transporte Streamable HTTP y no necesita inicio de sesión (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → activa Developer mode, luego Create → pega la dirección → Authentication: none.
- **Claude** (claude.ai o la aplicación de escritorio): Settings → Connectors → Add custom connector → pega la dirección.
- **Gemini**: Gemini CLI se conecta a servidores MCP (`"httpUrl"` en su `settings.json`). La aplicación web de Gemini no tenía conectores personalizados cuando se escribió esto.

Los nombres de los menús de las aplicaciones de IA pueden variar según la versión y el idioma.

DevSpace se ha probado con ChatGPT. Claude y Gemini siguen el mismo estándar MCP, pero aún no se han probado con DevSpace.

## Lo que puede hacer la IA

La IA abre una de tus carpetas de proyecto como espacio de trabajo y luego usa estas herramientas:

| Herramienta | Qué hace |
|---|---|
| `open_workspace`, `open_default_workspace` | Abrir una carpeta de proyecto (y leer su `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Leer archivos, escribirlos, cambiar partes de ellos. |
| `mkdir`, `move`, `ls` | Crear carpetas, mover o renombrar, listar. |
| `grep`, `glob` | Buscar contenidos y nombres de archivos. |
| `bash`, `bash_jobs` | Ejecutar comandos (PowerShell por defecto; cmd, pwsh o bash si lo eliges), también los largos en segundo plano, que puedes detener desde la ventana. |

## Seguridad

- **La ruta secreta.** La dirección pública termina en `/mcp/<secret>`. Las solicitudes que llegan por el túnel sin ella reciben `404`. Así se mantienen alejados los extraños que encuentren tu dirección de túnel. Trata la dirección completa como una contraseña. Si se filtra, haz clic en **Generar nueva** en Ajustes y pega la nueva dirección en tu aplicación de IA.
- **El acceso completo al disco es el predeterminado.** Con «Todo el ordenador», la IA puede leer y escribir en cualquier carpeta de tus unidades, no solo en el proyecto abierto. Los almacenes de credenciales (claves SSH, contraseñas del navegador y similares) y los ajustes propios de DevSpace siempre están bloqueados. Para limitar el acceso, elige **Carpetas indicadas** o **Solo el proyecto**. Cada acceso fuera del proyecto se registra en `.devspace-state\outside-access.log`.
- **Los comandos se ejecutan con tu usuario.** La herramienta `bash` ejecuta comandos con los permisos de tu cuenta de Windows. Conecta solo aplicaciones de IA en las que confíes y revisa el registro.
- **Solo local.** Con `provider = 'off'`, nada es accesible desde fuera; el servidor escucha en `127.0.0.1`.

## Actualizaciones

**Ajustes → Actualizaciones → Buscar actualizaciones** consulta las [releases de GitHub](https://github.com/snakex21/devspace-go/releases) de este repositorio. Con «Buscar al iniciar DevSpace (como máximo una vez al día)» activado (por defecto), comprueba como máximo una vez al día y solo informa; nada se instala sin tu clic.

**Descargar e instalar** descarga `devspace-gui.exe`, `devspace.exe` y `SHA256SUMS`, y verifica ambos archivos con las sumas. Si una suma no coincide, no cambia nada. Si coincide, DevSpace se cierra, reemplaza sus archivos, conserva los anteriores como `.old` y se vuelve a iniciar. **Novedades** muestra las notas de la versión. **Restaurar la versión anterior** restaura los archivos `.old`.

Tu `devspace.toml` y la carpeta `.devspace-state` no se modifican con una actualización.

## Solución de problemas

| Problema | Qué hacer |
|---|---|
| «Port 7676 is in use» | Otro programa usa el puerto. La ventana indica cuál; elige otro puerto en Ajustes o cierra el otro programa. Si es otra instancia de DevSpace, usa Tomar el control. |
| El túnel no se inicia | Revisa el registro (filtro Conexión). Para ngrok: ¿está `ngrok.exe` en `tools`, está guardado el authtoken, es correcto el dominio? DevSpace probará entonces el siguiente túnel. |
| La aplicación de IA no puede conectarse | Copia de nuevo la dirección (debe terminar en tu ruta secreta), comprueba que el estado sea «En marcha» y que el túnel muestre «ngrok — funcionando». Con un túnel aleatorio, la dirección cambia en cada inicio. |
| La dirección cambió tras un reinicio | Usa un túnel estable: ngrok con dominio estático o una dirección permanente de Cloudflare. |
| Los ajustes se estropearon | Ajustes → Restaurar → Restaurar la configuración predeterminada. El archivo anterior queda como `devspace.toml.bak-...`. |
| DevSpace se bloqueó | Se reinicia por sí mismo y, la siguiente vez, muestra un informe breve. El registro completo está en `.devspace-state\logs`. |

## Compilar desde el código fuente

DevSpace 3 está escrito en [Zig](https://ziglang.org) 0.15.2 y no tiene otras dependencias.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` ejecuta el compilador fijado desde `tools\` (consulta [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Las pruebas de la interfaz y de resiliencia están en `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) y [docs/RESILIENCE.md](../docs/RESILIENCE.md) describen el diseño y los resultados de las pruebas.

Las versiones anteriores a la 3.0 estaban escritas en Go. Ese código está en el historial de git (una etiqueta o commit anterior al cambio); DevSpace 3 lee una vez el antiguo `.devspace\config.json` y a partir de él escribe `devspace.toml`.

Consulta [NOTICE.md](../NOTICE.md) para ver las licencias de las partes incluidas.
