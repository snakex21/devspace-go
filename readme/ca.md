# DevSpace

**Deixa que ChatGPT, Claude o una altra aplicació d'IA treballi en els projectes del teu propi ordinador.**

DevSpace és un petit servidor MCP local per a Windows (amb finestra), i per a Linux i macOS (un programa de consola, experimental). La teva aplicació d'IA s'hi connecta a través d'un túnel públic i després pot llegir, cercar, editar i executar codi a les teves carpetes locals. Els fitxers es queden al teu ordinador, i no es puja res a cap servei addicional: DevSpace només obre el túnel i respon les peticions de l'aplicació d'IA.

![Finestra de DevSpace en execució](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Altres idiomes](../README.md)

## Contingut

- [Inici ràpid](#inici-ràpid)
- [Linux i macOS (experimental)](#linux-i-macos-experimental)
- [Actualització des de DevSpace 2.x](#actualització-des-de-devspace-2x)
- [La finestra](#la-finestra)
- [Configuració](#configuració)
- [Túnels i el seu ordre](#túnels-i-el-seu-ordre)
- [Connexió de ChatGPT, Claude i Gemini](#connexió-de-chatgpt-claude-i-gemini)
- [Què pot fer la IA](#què-pot-fer-la-ia)
- [Seguretat](#seguretat)
- [Actualitzacions](#actualitzacions)
- [Resolució de problemes](#resolució-de-problemes)
- [Compilació des del codi font](#compilació-des-del-codi-font)

## Inici ràpid

1. Descarrega `devspace-gui.exe` des de [Releases](https://github.com/snakex21/devspace-go/releases) i posa'l en una carpeta pròpia, per exemple `C:\DevSpace`. `devspace.exe` és el mateix servidor sense finestra, per a una consola.
2. Per a una adreça pública estable, obtén un compte gratuït de [ngrok](https://ngrok.com). Posa `ngrok.exe` en una carpeta `tools` al costat de DevSpace, executa `ngrok config add-authtoken <your token>` una vegada i copia el teu domini estàtic gratuït (per exemple `name.ngrok-free.app`) des del tauler de ngrok.
3. Fes doble clic a `devspace-gui.exe`. En el primer inici escriu al seu costat un `devspace.toml` amb comentaris i inicia el servidor i el túnel.
4. A **Configuració**, afegeix les carpetes dels teus projectes i enganxa el domini de ngrok, després fes clic a **Desa** i **Reinicia**.
5. Fes clic a **Copia** al costat de "Adreça del servidor MCP" i afegeix aquesta adreça a la teva aplicació d'IA (vegeu [Connexió](#connexió-de-chatgpt-claude-i-gemini)).

No cal cap instal·lador ni cap línia d'ordres. Tota la configuració és a la finestra i a `devspace.toml`; els dos es mantenen sincronitzats.

## Linux i macOS (experimental)

Des de la 3.1, cada publicació també té paquets de consola: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) i `devspace-macos-x64.tar.gz` (Intel). És el mateix servidor amb les mateixes eines i túnels que `devspace.exe`, però sense finestra: la configuració és a `devspace.toml`. Aquests paquets es construeixen i es proven automàticament a GitHub, però encara s'han fet servir poc en ordinadors reals, així que informa dels problemes.

1. Descarrega el paquet per al teu sistema i `SHA256SUMS` des de [Releases](https://github.com/snakex21/devspace-go/releases), verifica'ls (`sha256sum -c SHA256SUMS --ignore-missing`, a macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) i descomprimeix-lo: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` i, si l'eina de descompressió ha perdut el mode, `chmod +x devspace`. A macOS el programa no està notaritzat; si macOS es nega a obrir-lo, executa `xattr -d com.apple.quarantine devspace` (només per a un fitxer la suma del qual has verificat).
3. Executa `./devspace`. En el primer inici escriu un `devspace.toml` amb comentaris a `~/.config/devspace/` a Linux (`$XDG_CONFIG_HOME/devspace` si està definit) o a `~/Library/Application Support/DevSpace/` a macOS, amb el seu estat a `.devspace-state` al costat, i inicia el servidor i el túnel. Per a una configuració portàtil, posa un `devspace.toml` al costat del programa: aleshores s'usa aquesta carpeta. `--config FILE` tria un altre fitxer.
4. Programes de túnel: instal·la `ngrok` o `cloudflared` (al teu `PATH`) o posa'ls en una carpeta `tools` al costat del programa o del `devspace.toml`; pinggy usa `ssh` (OpenSSH).
5. Edita `devspace.toml` (carpetes de projectes sota `[workspaces]`, el domini de ngrok sota `[tunnel.ngrok]`), després atura DevSpace amb Ctrl+C i torna'l a iniciar. Copia l'adreça del servidor MCP del quadre de la consola a la teva aplicació d'IA (vegeu [Connexió](#connexió-de-chatgpt-claude-i-gemini)).

Què és diferent de Windows:

- L'eina `bash` executa el teu intèrpret d'inici de sessió `bash -l` (o `sh` si no hi ha bash); PowerShell 7 (`pwsh`) amb `shell = 'powershell'`.
- L'accés complet també bloqueja els clauers i les claus (`~/Library/Keychains`, `~/.local/share/keyrings`), els perfils del navegador i la carpeta de configuració pròpia de DevSpace. `devspace.toml` i els fitxers d'estat només els pots llegir tu.
- Quan s'atura una ordre, s'atura també tot el que ha iniciat, excepte els programes que deixen la seva sessió intencionadament (dimonis, `setsid`).
- Sense actualitzacions automàtiques: descarrega el nou paquet i substitueix el programa.
- Iniciar-se amb el sistema no està integrat. Si ho vols, fes servir un servei d'usuari systemd a Linux (`~/.config/systemd/user/devspace.service` amb `ExecStart=/path/to/devspace` i `Restart=on-failure`, després `systemctl --user enable --now devspace`) o un LaunchAgent amb `KeepAlive` a macOS.

## Actualització des de DevSpace 2.x

**DevSpace 3.0.0 era només per a Windows.** Des de la 3.1, Linux i macOS tenen els paquets de consola descrits més amunt (experimental); també pots seguir usant DevSpace 2.x allà.

1. Tanca DevSpace 2.x.
2. Posa `devspace-gui.exe` (i `devspace.exe` si fas servir la consola) a la carpeta de l'antic DevSpace, o en una carpeta nova, i fes doble clic a `devspace-gui.exe`.
3. **Enganxa la nova adreça a la teva aplicació d'IA.** DevSpace 2.x no tenia ruta secreta, de manera que l'adreça de la teva aplicació d'IA acaba en `/mcp` i ja no funcionarà a través del túnel. Copia el nou **Adreça del servidor MCP** de la finestra (acaba en `/mcp/<secret>`) i substitueix l'adreça antiga a la teva aplicació d'IA: elimina el connector antic i afegeix-ne un de nou amb aquesta adreça.

La teva configuració es conserva: en el seu primer inici, DevSpace 3 llegeix una vegada l'antic `.devspace\config.json` (carpetes, port, mode d'accés, túnel, domini de ngrok) i escriu `devspace.toml`. La carpeta `tools` (`ngrok.exe`, `cloudflared.exe`) s'utilitza com abans. Si fas servir una adreça permanent de Cloudflare, apunta-la al nou port del túnel (vegeu [Túnels](#túnels-i-el-seu-ordre)).

## La finestra

**Resum** mostra:

- el **Adreça del servidor MCP**: l'adreça pública amb la ruta secreta. Està amagat fins que fas clic a **Mostra**; **Copia** el copia;
- el **Túnel** en ús i el seu estat;
- el **Adreça local** (`http://127.0.0.1:7676/mcp`) i el fitxer de configuració;
- **Inicia**, **Atura** i **Reinicia**, i **Com em connecto?**;
- el **Registre**: una línia per a cada crida d'eina que fa la IA (què, on, el resultat i l'hora), més els missatges de connexió i els errors. Filtra'l amb Tot / Eines / Connexió / Errors, o cerca-hi.

![Com connectar](../docs/img/en-help.png)

Si ja hi ha un altre DevSpace en marxa al mateix port (per exemple la versió de consola), la finestra ho indica i ofereix **Assumeix el control** o **Només visualitza**.

DevSpace pot iniciar-se amb Windows (una drecera a la teva carpeta Startup) i pot viure a l'àrea de notificacions. La icona de la safata mostra l'estat, i el seu menú té Mostra, Copia l’adreça, Reinicia i Surt.

## Configuració

![Configuració](../docs/img/en-settings-dark.png)

| Secció | Què configures |
|---|---|
| Adreça local | Adreça d'escolta (`127.0.0.1` = només aquest ordinador, recomanat) i port (per defecte `7676`). |
| Carpetes | Carpetes de projectes que la IA pot obrir; la primera és la predeterminada. **Accés fora del projecte**: Tot l'ordinador (per defecte), Carpetes indicades, o Només el projecte. |
| Aspecte i idioma | 47 idiomes (o l'idioma de Windows), tema Clar, Fosc o Del sistema, i el detall del registre. |
| Inicia | Inicia el servidor i el túnel en obrir la finestra (activat per defecte); inicia amb Windows; mantén la icona a l'àrea de notificacions. |
| Túnel | L'ordre dels túnels, el domini de ngrok i la ruta de `ngrok.exe`, una adreça permanent de Cloudflare i el seu token, la ruta secreta. |
| Actualitzacions | Comprova si hi ha actualitzacions, i si comprova en iniciar (com a màxim una vegada al dia). |
| Restaura | **Restaura la configuració predeterminada**: el fitxer actual es guarda com a `devspace.toml.bak-<date-time>`, i la ruta secreta es manté tret que demanis una de nova. Cada secció també té el seu propi enllaç **Restaura els valors predeterminats**. |

Els canvis es desen amb **Desa**. Alguns (port, túnel) s'apliquen després de **Reinicia**; la finestra t'ho indica.

## Túnels i el seu ordre

L'aplicació d'IA funciona al núvol, de manera que necessita una adreça HTTPS pública que porti al teu ordinador. DevSpace prova els túnels des de dalt de la llista i utilitza el primer que funcioni:

![Ordre dels túnels](../docs/img/en-tunnels-dark.png)

| Túnel | Adreça | Què necessita |
|---|---|---|
| Adreça permanent de Cloudflare | El teu propi nom d'amfitrió, no canvia mai | Un domini a Cloudflare i un token de túnel de Cloudflare Zero Trust; `cloudflared.exe` a `tools`. A Cloudflare, configura el servei del túnel a `http://127.0.0.1:7677` (el port local + 1). |
| **ngrok (recomanat)** | El teu domini estàtic gratuït, no canvia mai | Un compte gratuït de ngrok, `ngrok.exe` a `tools`, l'authtoken desat amb `ngrok config add-authtoken`, i el domini a **Configuració**. |
| Túnel ràpid de Cloudflare | Aleatori, nou a cada inici | `cloudflared.exe` a `tools`. Sense compte. |
| pinggy | Aleatori, nou a cada inici | `ssh.exe` (integrat a Windows). Sense compte; les sessions gratuïtes tenen temps limitat. |

Una adreça estable importa: amb una d'aleatòria has d'enganxar la nova adreça a la teva aplicació d'IA després de cada reinici. Per això ngrok amb un domini estàtic gratuït és l'opció recomanada. Desmarca un túnel per saltar-lo, fes servir les fletxes per canviar l'ordre, o estableix `provider = 'off'` a `devspace.toml` per mantenir DevSpace només local.

Quan el túnel cau (suspensió, canvi de xarxa, el límit del proveïdor), DevSpace se n'adona i es torna a connectar, passant al següent túnel si cal.

## Connexió de ChatGPT, Claude i Gemini

Copia el **Adreça del servidor MCP** de la finestra. Té aquest aspecte: `https://name.ngrok-free.app/mcp/<secret>`. Afegeix-lo a la teva aplicació d'IA com a servidor MCP remot. DevSpace utilitza el transport Streamable HTTP i no necessita inici de sessió (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → activa Developer mode, després Create → enganxa l'adreça → Authentication: none.
- **Claude** (claude.ai o l'aplicació d'escriptori): Settings → Connectors → Add custom connector → enganxa l'adreça.
- **Gemini**: el Gemini CLI es connecta a servidors MCP (`"httpUrl"` al seu `settings.json`). L'aplicació web de Gemini no tenia connectors personalitzats quan es va escriure això.

Els noms dels menús de les aplicacions d'IA poden variar segons la versió i l'idioma.

DevSpace s'ha provat amb ChatGPT. Claude i Gemini segueixen el mateix estàndard MCP, però encara no s'han provat amb DevSpace.

## Què pot fer la IA

La IA obre una de les carpetes de projecte com a espai de treball i després utilitza aquestes eines:

| Eina | Què fa |
|---|---|
| `open_workspace`, `open_default_workspace` | Obre una carpeta de projecte (i llegeix el seu `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Llegeix fitxers, els escriu, en canvia parts. |
| `mkdir`, `move`, `ls` | Crea carpetes, mou o reanomena, llista. |
| `grep`, `glob` | Cerca en continguts i noms de fitxers. |
| `bash`, `bash_jobs` | Executa ordres (PowerShell per defecte; cmd, pwsh o bash si ho tries), també les llargues en segon pla, que pots aturar des de la finestra. |

## Seguretat

- **La ruta secreta.** L'adreça pública acaba en `/mcp/<secret>`. Les peticions a través del túnel sense ella reben un `404`. Això manté fora els desconeguts que trobin la teva adreça de túnel. Tracta l'adreça completa com una contrasenya. Si es filtra, fes clic a **Genera'n una de nova** a Configuració i enganxa la nova adreça a la teva aplicació d'IA.
- **L'accés complet al disc és el predeterminat.** Amb "Tot l'ordinador", la IA pot llegir i escriure qualsevol carpeta de les teves unitats, no només el projecte obert. Els magatzems de credencials (claus SSH, contrasenyes del navegador i similars) i la configuració pròpia de DevSpace sempre estan bloquejats. Per limitar l'accés, tria **Carpetes indicades** o **Només el projecte**. Cada accés fora del projecte queda registrat a `.devspace-state\outside-access.log`. També vol dir que la IA pot canviar els programes que inicia DevSpace (per exemple `tools\ngrok.exe`) i executar ordres amb els drets del teu usuari, així que usa-ho només amb aplicacions i xats d'IA en què confiïs.
- **El trànsit del túnel té el seu propi port.** Els túnels reenvien a un port separat a `127.0.0.1` (el port local + 1, `7677` per defecte). Tot el que arriba allà es considera que ve d'Internet i necessita la ruta secreta, independentment de les seves capçaleres. El port local només respon a programes d'aquest ordinador; les peticions de programes de túnel, amb capçaleres de reenviament o amb una capçalera `Host` repetida, es rebutgen o es tracten com a remotes. Aquest port mai no es mou sol: si està ocupat, DevSpace no s'inicia i indica quin programa l'utilitza. La finestra i la consola mostren el port del túnel.
- **Els secrets propis de DevSpace estan bloquejats.** `devspace.toml` i qualsevol còpia (per exemple `devspace.toml.bak-...`), la carpeta `.devspace-state` i `cloudflare-tunnel.json` no es poden llegir ni canviar amb les eines de fitxers, en cap carpeta i en cap mode d'accés.
- **Desactivar la ruta secreta** amb un túnel configurat demana confirmació, i la finestra mostra un avís vermell mentre continuï desactivada.
- **Les ordres s'executen com a tu.** L'eina `bash` executa ordres amb els drets del teu compte de Windows. Connecta només aplicacions d'IA en les quals confiïs, i vigila el registre.
- **Només local.** Amb `provider = 'off'`, no hi ha res accessible des de fora; el servidor escolta a `127.0.0.1`.

## Actualitzacions

**Configuració → Actualitzacions → Comprova si hi ha actualitzacions** mira les [versions de GitHub](https://github.com/snakex21/devspace-go/releases) d'aquest repositori. Amb "Comprova en iniciar DevSpace (com a màxim un cop al dia)" activat (per defecte), comprova com a màxim una vegada al dia i només t'ho diu; no s'instal·la res sense el teu clic.

**Descarrega i instal·la** descarrega `devspace-gui.exe`, `devspace.exe` i `SHA256SUMS`, i verifica els dos fitxers contra les sumes. Si alguna suma no coincideix, no canvia res. Després DevSpace es tanca, substitueix els seus fitxers, conserva els anteriors com a `.old` i es torna a iniciar. **Novetats** mostra les notes de la versió. **Restaura la versió anterior** restaura els fitxers `.old`.

El teu `devspace.toml` i la carpeta `.devspace-state` no es toquen en una actualització. A Linux i macOS no hi ha actualització automàtica: descarrega el paquet nou des de Releases.

## Resolució de problemes

| Problema | Què fer |
|---|---|
| "Port 7676 is in use" | Un altre programa fa servir el port. La finestra el nomena; tria un altre port a Configuració, o tanca l'altre programa. Si és un altre DevSpace, fes servir Assumeix el control. |
| El túnel no s'inicia | Revisa el registre (filtre Connexió). Per a ngrok: hi ha `ngrok.exe` a `tools`, està desat l'authtoken, és correcte el domini? DevSpace aleshores prova el següent túnel. |
| L'aplicació d'IA no es pot connectar | Torna a copiar l'adreça (ha d'acabar amb la teva ruta secreta), comprova que l'estat sigui "En marxa" i que el túnel mostri "ngrok — funcionant". Amb un túnel aleatori l'adreça canvia a cada inici. |
| L'adreça ha canviat després d'un reinici | Fes servir un túnel estable: ngrok amb un domini estàtic, o una adreça permanent de Cloudflare. |
| La configuració s'ha espatllat | Configuració → Restaura → Restaura la configuració predeterminada. El fitxer antic es queda com a `devspace.toml.bak-...`. |
| DevSpace ha fallat | Es torna a iniciar sol i mostra un informe breu la propera vegada. El registre complet és a `.devspace-state\logs`. |

## Compilació des del codi font

DevSpace 3 està escrit en [Zig](https://ziglang.org) 0.15.2 i no té cap altra dependència.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` executa el compilador fixat des de `tools\` (vegeu [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Les proves de la GUI i de resiliència són a `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) i [docs/RESILIENCE.md](../docs/RESILIENCE.md) descriuen el disseny i els resultats de les proves.

Les versions anteriors a la 3.0 estaven escrites en Go. Aquest codi és a l'historial de git (una etiqueta o un commit anterior al canvi); DevSpace 3 llegeix una vegada l'antic `.devspace\config.json` i n'escriu el `devspace.toml`.

Consulta [NOTICE.md](../NOTICE.md) per veure les llicències de les parts incloses.
