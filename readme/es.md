# DevSpace

**Deje que ChatGPT, Claude u otra aplicación de IA trabajen en los proyectos de su propio ordenador.**

DevSpace es un pequeño servidor MCP local para Windows (con ventana) y para Linux y macOS (programa de consola, experimental). Su aplicación de IA se conecta a él a través de un túnel público y, después, puede leer, buscar, editar y ejecutar código en sus carpetas locales. Los archivos se quedan en su ordenador y nada se sube a un servicio adicional: DevSpace solo abre el túnel y responde a las peticiones de la aplicación de IA.

![Ventana de DevSpace en ejecución](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Otros idiomas](../README.md)

## Contenido

- [Inicio rápido](#inicio-rápido)
- [Linux y macOS (experimental)](#linux-y-macos-experimental)
- [Actualización desde DevSpace 2.x](#actualización-desde-devspace-2x)
- [La ventana](#la-ventana)
- [Ajustes](#ajustes)
- [Túneles y su orden](#túneles-y-su-orden)
- [Conexión de ChatGPT, Claude y Gemini](#conexión-de-chatgpt-claude-y-gemini)
- [Lo que puede hacer la IA](#lo-que-puede-hacer-la-ia)
- [Seguridad](#seguridad)
- [Actualizaciones](#actualizaciones)
- [Solución de problemas](#solución-de-problemas)
- [Compilar desde el código fuente](#compilar-desde-el-código-fuente)

## Inicio rápido

1. Descargue `devspace-gui.exe` desde [Releases](https://github.com/snakex21/devspace-go/releases) y colóquelo en su propia carpeta, por ejemplo `C:\DevSpace`. `devspace.exe` es el mismo servidor sin ventana, para una consola.
2. Para una dirección pública estable, obtenga una cuenta gratuita en [ngrok](https://ngrok.com). Coloque `ngrok.exe` en una carpeta `tools` junto a DevSpace, ejecute `ngrok config add-authtoken <your token>` una vez y copie su dominio estático gratuito (por ejemplo `name.ngrok-free.app`) desde el panel de ngrok.
3. Haga doble clic en `devspace-gui.exe`. En el primer inicio escribe junto a sí mismo un `devspace.toml` comentado e inicia el servidor y el túnel.
4. En **Ajustes**, añada las carpetas de sus proyectos y pegue el dominio de ngrok; después haga clic en **Guardar** y en **Reiniciar**.
5. Haga clic en **Copiar** junto a "Dirección del servidor MCP" y añada esa dirección en su aplicación de IA (consulte [Conexión](#conexión-de-chatgpt-claude-y-gemini)).

No se necesita ningún instalador ni línea de comandos. Todos los ajustes están en la ventana y en `devspace.toml`; ambos se mantienen sincronizados.

## Linux y macOS (experimental)

Desde la 3.1, cada publicación incluye también paquetes de consola: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) y `devspace-macos-x64.tar.gz` (Intel). Es el mismo servidor, con las mismas herramientas y túneles que `devspace.exe`, pero sin ventana: los ajustes están en `devspace.toml`. Estos paquetes se compilan y prueban automáticamente en GitHub, pero todavía se han usado poco en equipos reales, así que informe de los problemas.

1. Descargue el paquete para su sistema y `SHA256SUMS` desde [Releases](https://github.com/snakex21/devspace-go/releases), compruebe la suma (`sha256sum -c SHA256SUMS --ignore-missing`, en macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) y descomprímalo: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` y, si su herramienta de descompresión perdió el modo, `chmod +x devspace`. En macOS el programa no está notarizado; si macOS se niega a abrirlo, ejecute `xattr -d com.apple.quarantine devspace` (solo para un archivo cuya suma haya comprobado).
3. Ejecute `./devspace`. En el primer inicio escribe un `devspace.toml` comentado en `~/.config/devspace/` en Linux (`$XDG_CONFIG_HOME/devspace` si está definido) o en `~/Library/Application Support/DevSpace/` en macOS, con su estado en `.devspace-state` junto a él, e inicia el servidor y el túnel. Para una instalación portátil, coloque un `devspace.toml` junto al programa: entonces se usa esa carpeta. `--config FILE` elige otro archivo.
4. Programas de túnel: instale `ngrok` o `cloudflared` (en su `PATH`) o colóquelos en una carpeta `tools` junto al programa o junto a `devspace.toml`; pinggy usa `ssh` (OpenSSH).
5. Edite `devspace.toml` (carpetas de proyectos en `[workspaces]`, el dominio de ngrok en `[tunnel.ngrok]`), después detenga DevSpace con Ctrl+C y vuelva a iniciarlo. Copie la dirección del servidor MCP del recuadro de la consola en su aplicación de IA (consulte [Conexión](#conexión-de-chatgpt-claude-y-gemini)).

Qué es diferente de Windows:

- La herramienta `bash` ejecuta su shell de inicio de sesión `bash -l` (o `sh` si no hay bash); PowerShell 7 (`pwsh`) con `shell = 'powershell'`.
- El acceso completo también bloquea los llaveros (`~/Library/Keychains`, `~/.local/share/keyrings`), los perfiles de los navegadores y la carpeta de ajustes de DevSpace. `devspace.toml` y los archivos de estado solo puede leerlos su cuenta.
- Cuando se detiene un comando, se detiene con él todo lo que haya iniciado, salvo los programas que abandonan su sesión a propósito (demonios, `setsid`).
- Sin actualizaciones automáticas: descargue el paquete nuevo y reemplace el programa.
- Iniciar con el sistema no está integrado. Si lo quiere, use un servicio de usuario de systemd en Linux (`~/.config/systemd/user/devspace.service` con `ExecStart=/ruta/a/devspace` y `Restart=on-failure`, y luego `systemctl --user enable --now devspace`) o un LaunchAgent con `KeepAlive` en macOS.

## Actualización desde DevSpace 2.x

**DevSpace 3.0.0 era solo para Windows.** Desde la 3.1, Linux y macOS tienen los paquetes de consola de arriba (experimentales); también puede seguir usando DevSpace 2.x allí.

1. Cierre DevSpace 2.x.
2. Coloque `devspace-gui.exe` (y `devspace.exe` si usa la consola) en la carpeta de su antiguo DevSpace, o en una carpeta nueva, y haga doble clic en `devspace-gui.exe`.
3. **Pegue la nueva dirección en su aplicación de IA.** DevSpace 2.x no tenía ruta secreta, así que la dirección de su aplicación de IA termina en `/mcp` y ya no funcionará a través del túnel. Copie el nuevo **Dirección del servidor MCP** de la ventana (termina en `/mcp/<secret>`) y reemplace la dirección antigua en su aplicación de IA: elimine el conector antiguo y añada uno nuevo con esta dirección.

Sus ajustes se conservan: en su primer inicio, DevSpace 3 lee una vez el antiguo `.devspace\config.json` (carpetas, puerto, modo de acceso, túnel, dominio de ngrok) y escribe `devspace.toml`. La carpeta `tools` (`ngrok.exe`, `cloudflared.exe`) se usa como antes. Si usa una dirección permanente de Cloudflare, apúntela al nuevo puerto del túnel (consulte [Túneles](#túneles-y-su-orden)).

## La ventana

**Resumen** muestra:

- el **Dirección del servidor MCP**: la dirección pública con la ruta secreta. Está oculta hasta que haga clic en **Mostrar**; **Copiar** la copia;
- el **Túnel** en uso y su estado;
- el **Dirección local** (`http://127.0.0.1:7676/mcp`) y el archivo de ajustes;
- **Iniciar**, **Detener** y **Reiniciar**, y **¿Cómo conectar?**;
- el **Registro**: una línea por cada llamada a herramienta que hace la IA (qué, dónde, el resultado y la hora), además de mensajes de conexión y errores. Fíltrelo con Todo / Herramientas / Conexión / Errores, o búsquelo.

![Cómo conectar](../docs/img/en-help.png)

Si otro DevSpace ya se está ejecutando en el mismo puerto (por ejemplo, la versión de consola), la ventana lo indica y ofrece **Tomar el control** o **Solo ver**.

DevSpace puede iniciarse con Windows (un acceso directo en su carpeta Inicio) y puede quedarse en el área de notificaciones. El icono de la bandeja muestra el estado, y su menú tiene Mostrar, Copiar dirección, Reiniciar y Salir.

## Ajustes

![Ajustes](../docs/img/en-settings-dark.png)

| Sección | Qué configura |
|---|---|
| Dirección local | Dirección de escucha (`127.0.0.1` = solo este ordenador, recomendado) y puerto (por defecto `7676`). |
| Carpetas | Carpetas de proyectos que la IA puede abrir; la primera es la predeterminada. **Acceso fuera del proyecto**: Todo el ordenador (por defecto), Carpetas indicadas o Solo el proyecto. |
| Apariencia e idioma | 47 idiomas (o el de Windows), tema Claro, Oscuro o Sistema, y el nivel de detalle del registro. |
| Iniciar | Iniciar el servidor y el túnel al abrir la ventana (activado por defecto); iniciar con Windows; mantener el icono en el área de notificaciones. |
| Túnel | El orden de los túneles, el dominio de ngrok y la ruta de `ngrok.exe`, una dirección permanente de Cloudflare y su token, la ruta secreta. |
| Actualizaciones | Buscar actualizaciones, y si se comprueba al iniciar (como máximo una vez al día). |
| Restaurar | **Restaurar la configuración predeterminada**: el archivo actual se guarda como `devspace.toml.bak-<date-time>`, y la ruta secreta se mantiene salvo que pida una nueva. Cada sección también tiene su propio enlace **Restaurar valores predeterminados**. |

Los cambios se guardan con **Guardar**. Algunos (puerto, túnel) se aplican después de **Reiniciar**; la ventana le indica cuándo.

## Túneles y su orden

La aplicación de IA se ejecuta en la nube, por lo que necesita una dirección HTTPS pública que conduzca a su ordenador. DevSpace prueba los túneles desde el principio de la lista y usa el primero que funcione:

![Orden de los túneles](../docs/img/en-tunnels-dark.png)

| Túnel | Dirección | Qué necesita |
|---|---|---|
| Dirección permanente de Cloudflare | Su propio nombre de host, nunca cambia | Un dominio en Cloudflare y un token de túnel de Cloudflare Zero Trust; `cloudflared.exe` en `tools`. En Cloudflare, configure el servicio del túnel como `http://127.0.0.1:7677` (el puerto local + 1). |
| **ngrok (recomendado)** | Su dominio estático gratuito, nunca cambia | Una cuenta gratuita de ngrok, `ngrok.exe` en `tools`, el authtoken guardado con `ngrok config add-authtoken` y el dominio en **Ajustes**. |
| Túnel rápido de Cloudflare | Aleatoria, nueva en cada inicio | `cloudflared.exe` en `tools`. Sin cuenta. |
| pinggy | Aleatoria, nueva en cada inicio | `ssh.exe` (integrado en Windows). Sin cuenta; las sesiones gratuitas tienen tiempo limitado. |

Una dirección estable es importante: con una aleatoria tendrá que pegar la nueva dirección en su aplicación de IA después de cada reinicio. Por eso ngrok con un dominio estático gratuito es la opción recomendada. Desmarque un túnel para omitirlo, use las flechas para cambiar el orden, o establezca `provider = 'off'` en `devspace.toml` para mantener DevSpace solo en local.

Cuando el túnel se cae (suspensión, cambio de red, límite del proveedor), DevSpace lo detecta y vuelve a conectarse, pasando al siguiente túnel si es necesario.

## Conexión de ChatGPT, Claude y Gemini

Copie el **Dirección del servidor MCP** de la ventana. Tiene este aspecto: `https://name.ngrok-free.app/mcp/<secret>`. Añádalo a su aplicación de IA como servidor MCP remoto. DevSpace usa el transporte Streamable HTTP y no necesita inicio de sesión (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → active Developer mode y después Create → pegue la dirección → Authentication: none.
- **Claude** (claude.ai o la aplicación de escritorio): Settings → Connectors → Add custom connector → pegue la dirección.
- **Gemini**: Gemini CLI se conecta a servidores MCP (`"httpUrl"` en su `settings.json`). La aplicación web de Gemini no tenía conectores personalizados cuando se escribió esto.

Los nombres de los menús de las aplicaciones de IA pueden variar según la versión y el idioma.

DevSpace se ha probado con ChatGPT. Claude y Gemini siguen el mismo estándar MCP, pero aún no se han probado con DevSpace.

## Lo que puede hacer la IA

La IA abre una de sus carpetas de proyecto como espacio de trabajo y después usa estas herramientas:

| Herramienta | Qué hace |
|---|---|
| `open_workspace`, `open_default_workspace` | Abre una carpeta de proyecto (y lee su `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lee archivos, los escribe y cambia partes de ellos. |
| `mkdir`, `move`, `ls` | Crea carpetas, mueve o renombra, y lista contenidos. |
| `grep`, `glob` | Busca en contenidos y nombres de archivo. |
| `bash`, `bash_jobs` | Ejecuta comandos (PowerShell por defecto; cmd, pwsh o bash si lo elige), también los largos en segundo plano, que puede detener desde la ventana. |

## Seguridad

- **La ruta secreta.** La dirección pública termina en `/mcp/<secret>`. Las peticiones a través del túnel sin ella reciben un `404`. Así se mantienen alejados los desconocidos que encuentren la dirección de su túnel. Trate la dirección completa como una contraseña. Si se filtra, haga clic en **Generar nueva** en Ajustes y pegue la nueva dirección en su aplicación de IA.
- **El acceso completo al disco es el predeterminado.** Con "Todo el ordenador", la IA puede leer y escribir cualquier carpeta de sus unidades, no solo el proyecto abierto. Los almacenes de credenciales (claves SSH, contraseñas del navegador y similares) y los propios ajustes de DevSpace siempre están bloqueados. Para limitar el acceso, elija **Carpetas indicadas** o **Solo el proyecto**. Cada acceso fuera del proyecto queda registrado en `.devspace-state\outside-access.log`. También significa que la IA puede cambiar los programas que inicia DevSpace (por ejemplo `tools\ngrok.exe`) y ejecutar comandos con los derechos de su usuario, así que úselo solo con aplicaciones y chats de IA en los que confíe.
- **El tráfico del túnel tiene su propio puerto.** Los túneles reenvían a un puerto separado en `127.0.0.1` (el puerto local + 1, `7677` por defecto). Todo lo que llega allí se considera procedente de Internet y requiere la ruta secreta, independientemente de sus cabeceras. El puerto local solo responde a programas de este ordenador; las peticiones de programas de túnel, con cabeceras de reenvío o con una cabecera `Host` repetida, se rechazan o se tratan como remotas. Este puerto nunca cambia por sí solo: si está ocupado, DevSpace no se inicia y menciona el programa que lo usa. La ventana y la consola muestran el puerto del túnel.
- **Los secretos propios de DevSpace están bloqueados.** `devspace.toml` y cualquier copia (por ejemplo `devspace.toml.bak-...`), la carpeta `.devspace-state` y `cloudflare-tunnel.json` no se pueden leer ni cambiar con las herramientas de archivos, en ninguna carpeta y en ningún modo de acceso.
- **Desactivar la ruta secreta** con un túnel configurado pide confirmación, y la ventana muestra una advertencia roja mientras siga desactivada.
- **Los comandos se ejecutan como usted.** La herramienta `bash` ejecuta comandos con los derechos de su cuenta de Windows. Conecte solo aplicaciones de IA en las que confíe, y vigile el registro.
- **Solo local.** Con `provider = 'off'`, nada es accesible desde fuera; el servidor escucha en `127.0.0.1`.

## Actualizaciones

**Ajustes → Actualizaciones → Buscar actualizaciones** busca en las [versiones de GitHub](https://github.com/snakex21/devspace-go/releases) de este repositorio. Con "Buscar al iniciar DevSpace (como máximo una vez al día)" activado (por defecto), comprueba como máximo una vez al día y solo le avisa; nada se instala sin su clic.

**Descargar e instalar** descarga `devspace-gui.exe`, `devspace.exe` y `SHA256SUMS`, y comprueba ambos archivos contra las sumas. Si alguna suma no coincide, no cambia nada. Después DevSpace se cierra, reemplaza sus archivos, conserva los anteriores como `.old` y vuelve a arrancar. **Novedades** muestra las notas de la versión. **Restaurar la versión anterior** restaura los archivos `.old`.

Su `devspace.toml` y la carpeta `.devspace-state` no se tocan con una actualización. En Linux y macOS no hay actualización automática: descargue el paquete nuevo desde Releases.

## Solución de problemas

| Problema | Qué hacer |
|---|---|
| "Port 7676 is in use" | Otro programa usa el puerto. La ventana lo indica; elija otro puerto en Ajustes, o cierre el otro programa. Si es otro DevSpace, use Tomar el control. |
| El túnel no se inicia | Revise el registro (filtro Conexión). En el caso de ngrok: ¿está `ngrok.exe` en `tools`, está guardado el authtoken, es correcto el dominio? DevSpace entonces prueba el siguiente túnel. |
| La aplicación de IA no puede conectarse | Copie la dirección de nuevo (debe terminar en su ruta secreta), compruebe que el estado es "En marcha" y que el túnel muestra "ngrok — funcionando". Con un túnel aleatorio, la dirección cambia en cada inicio. |
| La dirección cambió tras un reinicio | Use un túnel estable: ngrok con un dominio estático, o una dirección permanente de Cloudflare. |
| Los ajustes se estropearon | Ajustes → Restaurar → Restaurar la configuración predeterminada. El archivo antiguo queda como `devspace.toml.bak-...`. |
| DevSpace se bloqueó | Vuelve a iniciarse solo y, la próxima vez, muestra un breve informe. El registro completo está en `.devspace-state\logs`. |

## Compilar desde el código fuente

DevSpace 3 está escrito en [Zig](https://ziglang.org) 0.15.2 y no tiene otras dependencias.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` ejecuta el compilador fijado desde `tools\` (consulte [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Las pruebas de la GUI y de resistencia están en `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) y [docs/RESILIENCE.md](../docs/RESILIENCE.md) describen el diseño y los resultados de las pruebas.

Las versiones anteriores a la 3.0 se escribieron en Go. Ese código está en el historial de git (una etiqueta o un commit anterior al cambio); DevSpace 3 lee una vez el antiguo `.devspace\config.json` y escribe a partir de él el `devspace.toml`.

Consulte [NOTICE.md](../NOTICE.md) para ver las licencias de las partes incluidas.
