# DevSpace

**Deixeu que ChatGPT, Claude o una altra aplicació d'IA treballi en els projectes del vostre propi ordinador amb Windows.**

DevSpace és un petit servidor MCP local per a Windows. La vostra aplicació d'IA hi connecta a través d'un túnel públic i després pot llegir, cercar, editar i executar codi a les vostres carpetes locals. Els fitxers es queden al vostre ordinador i no es puja res a cap servei addicional: DevSpace només obre el túnel i respon a les peticions de l'aplicació d'IA.

![Finestra de DevSpace en funcionament](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [altres idiomes](../README.md)

## Contingut

- [Inici ràpid](#inici-ràpid)
- [La finestra](#la-finestra)
- [Configuració](#configuració)
- [Túnels i el seu ordre](#túnels-i-el-seu-ordre)
- [Connectar ChatGPT, Claude i Gemini](#connectar-chatgpt-claude-i-gemini)
- [Què pot fer la IA](#què-pot-fer-la-ia)
- [Seguretat](#seguretat)
- [Actualitzacions](#actualitzacions)
- [Resolució de problemes](#resolució-de-problemes)
- [Compilar des del codi font](#compilar-des-del-codi-font)

## Inici ràpid

1. Descarregueu `devspace-gui.exe` des de [Releases](https://github.com/snakex21/devspace-go/releases) i poseu-lo a la seva pròpia carpeta, per exemple `C:\DevSpace`. `devspace.exe` és el mateix servidor sense finestra, per a una consola.
2. Per a una adreça pública estable, obteniu un compte gratuït de [ngrok](https://ngrok.com). Poseu `ngrok.exe` en una carpeta `tools` al costat de DevSpace, executeu `ngrok config add-authtoken <el vostre token>` una vegada i copieu el vostre domini estàtic gratuït (per exemple `name.ngrok-free.app`) des del tauler de ngrok.
3. Feu doble clic a `devspace-gui.exe`. En la primera execució escriu un `devspace.toml` comentat al seu costat i inicia el servidor i el túnel.
4. A la pestanya **Configuració**, afegiu les carpetes dels vostres projectes i enganxeu el domini de ngrok; després feu clic a **Desa** i **Reinicia**.
5. Feu clic a **Copia** al costat de «Adreça del servidor MCP» i afegiu aquesta adreça a la vostra aplicació d'IA (vegeu [Connexió](#connectar-chatgpt-claude-i-gemini)).

No cal cap instal·lador ni línia d'ordres. Tots els ajustos són a la finestra i a `devspace.toml`; tots dos estan sincronitzats.

## La finestra

**Resum** mostra:

- la **Adreça del servidor MCP**: l'adreça pública amb la ruta secreta. S'amaga fins que feu clic a **Mostra**; **Copia** la copia;
- el **Túnel** en ús i el seu estat;
- el **Adreça local** (`http://127.0.0.1:7676/mcp`) i el fitxer de configuració;
- **Inicia**, **Atura** i **Reinicia**, i **Com em connecto?**;
- el **Registre**: una línia per a cada crida d'eina que fa la IA (què, on, el resultat i l'hora), més els missatges de connexió i els errors. Filtreu-lo amb Tot / Eines / Connexió / Errors, o cerqueu-hi.

![Com connectar](../docs/img/en-help.png)

Si ja hi ha un altre DevSpace en marxa al mateix port (per exemple, la versió de consola), la finestra ho indica i ofereix **Assumeix el control** o **Només visualitza**.

DevSpace pot iniciar-se amb Windows (una drecera a la carpeta Inici) i pot quedar-se a l'àrea de notificacions. La icona de la safata mostra l'estat, i el seu menú té Mostra, Copia l’adreça, Reinicia i Surt.

## Configuració

![Configuració](../docs/img/en-settings-dark.png)

| Secció | Què configureu |
|---|---|
| Adreça local | Adreça d'escolta (`127.0.0.1` = només aquest ordinador, recomanat) i port (per defecte `7676`). |
| Carpetes | Carpetes de projectes que la IA pot obrir; la primera és la predeterminada. **Accés fora del projecte**: Tot l'ordinador (per defecte), Carpetes indicades o Només el projecte. |
| Aspecte i idioma | 48 idiomes (o l'idioma de Windows), tema Clar, Fosc o Del sistema, nivell de detall del registre. |
| Inicia | Inicia el servidor i el túnel en obrir la finestra (activat per defecte); inicia amb Windows; manté la icona a l'àrea de notificacions. |
| Túnel | L'ordre dels túnels, el domini de ngrok i la ruta de `ngrok.exe`, una adreça permanent de Cloudflare i el seu token, la ruta secreta. |
| Actualitzacions | Comprova si hi ha actualitzacions, i si es comprova en iniciar (com a màxim una vegada al dia). |
| Restaura | **Restaura la configuració predeterminada**: el fitxer actual es guarda com a `devspace.toml.bak-<data-hora>`; la ruta secreta es conserva, tret que en demaneu una de nova. Cada secció també té el seu enllaç **Restaura els valors predeterminats**. |

Els canvis es desen amb **Desa**. Alguns (port, túnel) s'apliquen després de **Reinicia**; la finestra us ho indica.

## Túnels i el seu ordre

L'aplicació d'IA funciona al núvol, per això necessita una adreça HTTPS pública que porti al vostre ordinador. DevSpace prova els túnels començant pel primer de la llista i utilitza el primer que funcioni:

![Ordre dels túnels](../docs/img/en-tunnels-dark.png)

| Túnel | Adreça | Què necessita |
|---|---|---|
| Adreça permanent de Cloudflare | El vostre propi nom d'amfitrió, no canvia mai | Un domini a Cloudflare i un token de túnel de Cloudflare Zero Trust; `cloudflared.exe` a `tools`. |
| **ngrok (recomanat)** | El vostre domini estàtic gratuït, no canvia mai | Un compte gratuït de ngrok, `ngrok.exe` a `tools`, l'authtoken desat amb `ngrok config add-authtoken`, i el domini a Configuració. |
| Túnel ràpid de Cloudflare | Aleatòria, nova a cada inici | `cloudflared.exe` a `tools`. Sense compte. |
| pinggy | Aleatòria, nova a cada inici | `ssh.exe` (integrat a Windows). Sense compte; les sessions gratuïtes tenen temps limitat. |

Una adreça estable és important: amb una d'aleatòria, cal enganxar la nova adreça a l'aplicació d'IA després de cada reinici. Per això ngrok amb un domini estàtic gratuït és l'opció recomanada. Desmarqueu un túnel per saltar-lo, utilitzeu les fletxes per canviar l'ordre, o definiu `provider = 'off'` a `devspace.toml` perquè DevSpace sigui només local.

Quan el túnel cau (suspensió, canvi de xarxa, límit del proveïdor), DevSpace ho detecta i es torna a connectar, passant al següent túnel si cal.

## Connectar ChatGPT, Claude i Gemini

Copieu la **Adreça del servidor MCP** des de la finestra. Té aquest aspecte: `https://name.ngrok-free.app/mcp/<secret>`. Afegiu-la a la vostra aplicació d'IA com a servidor MCP remot. DevSpace utilitza el transport Streamable HTTP i no necessita inici de sessió (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → activeu Developer mode, després Create → enganxeu l'adreça → Authentication: none.
- **Claude** (claude.ai o l'aplicació d'escriptori): Settings → Connectors → Add custom connector → enganxeu l'adreça.
- **Gemini**: la Gemini CLI es connecta a servidors MCP (`"httpUrl"` al seu `settings.json`). L'aplicació web de Gemini no tenia connectors personalitzats quan es va escriure això.

Els noms dels menús de les aplicacions d'IA poden variar segons la versió i l'idioma.

DevSpace s'ha provat amb ChatGPT. Claude i Gemini segueixen el mateix estàndard MCP, però encara no s'han provat amb DevSpace.

## Què pot fer la IA

La IA obre una de les vostres carpetes de projecte com a espai de treball i després utilitza aquestes eines:

| Eina | Què fa |
|---|---|
| `open_workspace`, `open_default_workspace` | Obrir una carpeta de projecte (i llegir-ne el `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Llegir fitxers, escriure'ls, canviar-ne parts. |
| `mkdir`, `move`, `ls` | Crear carpetes, moure o reanomenar, llistar. |
| `grep`, `glob` | Cercar continguts i noms de fitxers. |
| `bash`, `bash_jobs` | Executar ordres (PowerShell per defecte; cmd, pwsh o bash si ho trieu), també les llargues en segon pla, que podeu aturar des de la finestra. |

## Seguretat

- **La ruta secreta.** L'adreça pública acaba en `/mcp/<secret>`. Les peticions pel túnel sense ella reben `404`. Així es mantenen allunyats els desconeguts que trobin l'adreça del túnel. Tracteu l'adreça completa com una contrasenya. Si es filtra, feu clic a **Genera'n una de nova** a Configuració i enganxeu la nova adreça a l'aplicació d'IA.
- **L'accés complet al disc és el predeterminat.** Amb «Tot l'ordinador», la IA pot llegir i escriure a qualsevol carpeta de les vostres unitats, no només al projecte obert. Els magatzems de credencials (claus SSH, contrasenyes del navegador i similars) i la configuració pròpia de DevSpace sempre estan bloquejats. Per limitar l'accés, trieu **Carpetes indicades** o **Només el projecte**. Cada accés fora del projecte es registra a `.devspace-state\outside-access.log`.
- **Les ordres s'executen com a vosaltres.** L'eina `bash` executa ordres amb els drets del vostre compte de Windows. Connecteu només aplicacions d'IA de les quals us fieu, i vigileu el registre.
- **Només local.** Amb `provider = 'off'` no hi ha res accessible des de fora; el servidor escolta a `127.0.0.1`.

## Actualitzacions

**Configuració → Actualitzacions → Comprova si hi ha actualitzacions** consulta les [releases de GitHub](https://github.com/snakex21/devspace-go/releases) d'aquest repositori. Amb «Comprova en iniciar DevSpace (com a màxim un cop al dia)» activat (per defecte), comprova com a màxim una vegada al dia i només ho notifica; no s'instal·la res sense el vostre clic.

**Descarrega i instal·la** descarrega `devspace-gui.exe`, `devspace.exe` i `SHA256SUMS`, i verifica els dos fitxers amb les sumes. Si una suma no coincideix, no canvia res. Si no, DevSpace es tanca, substitueix els seus fitxers, guarda els anteriors com a `.old` i es torna a iniciar. **Novetats** mostra les notes de la versió. **Restaura la versió anterior** restaura els fitxers `.old`.

El vostre `devspace.toml` i la carpeta `.devspace-state` no es modifiquen en una actualització.

## Resolució de problemes

| Problema | Què fer |
|---|---|
| «Port 7676 is in use» | Un altre programa utilitza el port. La finestra n'indica el nom; trieu un altre port a Configuració, o tanqueu l'altre programa. Si és un altre DevSpace, utilitzeu Assumeix el control. |
| El túnel no s'inicia | Mireu el registre (filtre Connexió). Per a ngrok: hi ha `ngrok.exe` a `tools`, s'ha desat l'authtoken, és correcte el domini? DevSpace després prova el túnel següent. |
| L'aplicació d'IA no es pot connectar | Torneu a copiar l'adreça (ha d'acabar amb la vostra ruta secreta), comproveu que l'estat sigui «En marxa» i que el túnel mostri «ngrok — funcionant». Amb un túnel aleatori, l'adreça canvia a cada inici. |
| L'adreça ha canviat després d'un reinici | Utilitzeu un túnel estable: ngrok amb domini estàtic o una adreça permanent de Cloudflare. |
| La configuració s'ha espatllat | Configuració → Restaura → Restaura la configuració predeterminada. El fitxer antic es conserva com a `devspace.toml.bak-...`. |
| DevSpace s'ha bloquejat | Es torna a iniciar sol i la següent vegada mostra un informe breu. El registre complet és a `.devspace-state\logs`. |

## Compilar des del codi font

DevSpace 3 està escrit en [Zig](https://ziglang.org) 0.15.2 i no té altres dependències.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` executa el compilador fixat de `tools\` (vegeu [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Les proves de la interfície i de resiliència són a `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) i [docs/RESILIENCE.md](../docs/RESILIENCE.md) descriuen el disseny i els resultats de les proves.

Les versions anteriors a la 3.0 estaven escrites en Go. Aquest codi és a l'historial de git (una etiqueta o commit anterior al canvi); DevSpace 3 llegeix una vegada l'antic `.devspace\config.json` i en genera `devspace.toml`.

Vegeu [NOTICE.md](../NOTICE.md) per a les llicències de les parts incloses.
