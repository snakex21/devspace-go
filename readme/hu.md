# DevSpace

**Hagyd, hogy a ChatGPT, a Claude vagy egy másik AI-alkalmazás a saját számítógépeden lévő projektekben dolgozzon.**

A DevSpace egy kis helyi MCP-kiszolgáló Windowsra (ablakkal), valamint Linuxra és macOS-re (konzolprogram, kísérleti). Az AI-alkalmazás nyilvános alagúton keresztül csatlakozik hozzá, és ezután olvashat, kereshet, szerkeszthet és futtathat kódot a helyi mappáidban. A fájlok a számítógépeden maradnak, és semmi nem kerül fel egy további szolgáltatásra: a DevSpace csak megnyitja az alagutat, és válaszol az AI-alkalmazás kéréseire.

![DevSpace ablak, futó állapotban](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [más nyelvek](../README.md)

## Tartalom

- [Gyors kezdés](#gyors-kezdés)
- [Linux és macOS (kísérleti)](#linux-és-macos-kísérleti)
- [Frissítés a DevSpace 2.x verzióról](#frissítés-a-devspace-2x-verzióról)
- [Az ablak](#az-ablak)
- [Beállítások](#beállítások)
- [Alagutak és sorrendjük](#alagutak-és-sorrendjük)
- [Csatlakozás a ChatGPT-hez, a Claude-hoz és a Gemini-hez](#csatlakozás-a-chatgpt-hez-a-claude-hoz-és-a-gemini-hez)
- [Mire képes az AI](#mire-képes-az-ai)
- [Biztonság](#biztonság)
- [Frissítések](#frissítések)
- [Hibaelhárítás](#hibaelhárítás)
- [Építés forráskódból](#építés-forráskódból)

## Gyors kezdés

1. Töltsd le a `devspace-gui.exe` fájlt a [Releases](https://github.com/snakex21/devspace-go/releases) oldalról, és tedd külön mappába, például `C:\DevSpace`. A `devspace.exe` ugyanaz a kiszolgáló ablak nélkül, konzolhoz.
2. Egy állandó nyilvános címhez szerezz ingyenes fiókot a [ngrok](https://ngrok.com) oldalon. Tedd az `ngrok.exe` fájlt a DevSpace melletti `tools` mappába, egyszer futtasd az `ngrok config add-authtoken <your token>` parancsot, és másold ki az ingyenes statikus domainedet (például `name.ngrok-free.app`) az ngrok irányítópultjáról.
3. Kattints duplán a `devspace-gui.exe` fájlra. Az első indításkor mellé ír egy kommentekkel ellátott `devspace.toml` fájlt, és elindítja a kiszolgálót és az alagutat.
4. A **Beállítások** részben add hozzá a projektmappáidat és illeszd be az ngrok domaint, majd kattints a **Mentés** és a **Újraindítás** gombra.
5. Kattints a **Másolás** gombra a "MCP-szerver címe" mellett, és add ezt a címet az AI-alkalmazásodhoz (lásd [Csatlakozás](#csatlakozás-a-chatgpt-hez-a-claude-hoz-és-a-gemini-hez)).

Nincs szükség telepítőre és parancssorra. Minden beállítás az ablakban és a `devspace.toml` fájlban van; a kettő szinkronban marad.

## Linux és macOS (kísérleti)

A 3.1-es verziótól kezdve minden kiadás tartalmaz konzolos csomagokat is: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) és `devspace-macos-x64.tar.gz` (Intel). Ugyanaz a kiszolgáló ugyanazokkal az eszközökkel és alagutakkal, mint a `devspace.exe`, ablak nélkül: a beállítások a `devspace.toml` fájlban vannak. Ezeket a csomagokat a GitHubon automatikusan építik és tesztelik, de valódi gépeken még keveset használták, ezért kérjük, jelezd a problémákat.

1. Töltsd le a rendszerednek megfelelő csomagot és a `SHA256SUMS` fájlt a [Releases](https://github.com/snakex21/devspace-go/releases) oldalról, ellenőrizd (`sha256sum -c SHA256SUMS --ignore-missing`, macOS-en `shasum -a 256 -c SHA256SUMS --ignore-missing`), és csomagold ki: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64`, és ha a kicsomagoló eszköz elvesztette a jogosultságot, `chmod +x devspace`. macOS-en a program nincs notarizálva; ha a macOS nem nyitja meg, futtasd: `xattr -d com.apple.quarantine devspace` (csak olyan fájlra, amelynek az összegét ellenőrizted).
3. Futtasd: `./devspace`. Az első indításkor kommentekkel ellátott `devspace.toml` fájlt ír Linuxon a `~/.config/devspace/` mappába (vagy a `$XDG_CONFIG_HOME/devspace` mappába, ha be van állítva), macOS-en a `~/Library/Application Support/DevSpace/` mappába, az állapota pedig a mellette lévő `.devspace-state` mappában van; majd elindítja a kiszolgálót és az alagutat. Hordozható beállításhoz tegyél `devspace.toml` fájlt a program mellé: akkor azt a mappát használja. A `--config FILE` másik fájlt választ.
4. Alagútprogramok: telepítsd az `ngrok`-ot vagy a `cloudflared`-ot (a `PATH`-ban), vagy tedd őket a program vagy a `devspace.toml` melletti `tools` mappába; a pinggy az `ssh`-t (OpenSSH) használja.
5. Szerkeszd a `devspace.toml` fájlt (a projektmappák a `[workspaces]` alatt, az ngrok domain a `[tunnel.ngrok]` alatt), majd állítsd le a DevSpace-t a Ctrl+C billentyűkkel, és indítsd újra. A konzolban látható keretből másold az MCP-szerver címét az AI-alkalmazásodba (lásd [Csatlakozás](#csatlakozás-a-chatgpt-hez-a-claude-hoz-és-a-gemini-hez)).

Ami eltér a Windowstól:

- A `bash` eszköz a bejelentkező shelledet futtatja: `bash -l` (vagy `sh`, ha nincs bash); PowerShell 7 (`pwsh`) a `shell = 'powershell'` beállítással.
- A teljes hozzáférés a kulcstárolókat és kulcskarikákat is letiltja (`~/Library/Keychains`, `~/.local/share/keyrings`), a böngészőprofilokat és a DevSpace saját beállítási mappáját. A `devspace.toml` és az állapotfájlok csak a te felhasználód számára olvashatók.
- Ha egy parancsot leállítanak, az általa indított összes folyamat is leáll, kivéve azokat a programokat, amelyek szándékosan kilépnek a munkamenetéből (démonok, `setsid`).
- Nincs automatikus frissítés: töltsd le az új csomagot, és cseréld ki a programot.
- A rendszerrel együtt indítás nincs beépítve. Ha szeretnéd, Linuxon használj systemd felhasználói szolgáltatást (`~/.config/systemd/user/devspace.service`, benne `ExecStart=/path/to/devspace` és `Restart=on-failure`, majd `systemctl --user enable --now devspace`), macOS-en pedig `KeepAlive` kulccsal ellátott LaunchAgentet.

## Frissítés a DevSpace 2.x verzióról

**A DevSpace 3.0.0 csak Windowsra készült.** A 3.1-es verziótól Linuxra és macOS-re is vannak a fent említett konzolcsomagok (kísérleti jelleggel); ott a DevSpace 2.x-et is tovább használhatod.

1. Zárd be a DevSpace 2.x-et.
2. Tedd a `devspace-gui.exe` fájlt (és a `devspace.exe` fájlt, ha konzolt használsz) a régi DevSpace mappájába vagy egy új mappába, és kattints duplán a `devspace-gui.exe` fájlra.
3. **Illeszd be az új címet az AI-alkalmazásba.** A DevSpace 2.x nem használt titkos útvonalat, ezért az AI-alkalmazásban lévő cím `/mcp` végződésű, és az alagúton keresztül már nem fog működni. Másold ki az új **MCP-szerver címe** címet az ablakból (ez `/mcp/<secret>` végződésű), és cseréld le a régit az AI-alkalmazásban: távolítsd el a régi csatlakozót, és adj hozzá egy újat ezzel a címmel.

A beállításaid átkerülnek: az első indításkor a DevSpace 3 egyszer beolvassa a régi `.devspace\config.json` fájlt (mappák, port, hozzáférési mód, alagút, ngrok domain), és megírja a `devspace.toml` fájlt. A `tools` mappa (`ngrok.exe`, `cloudflared.exe`) változatlanul használatban marad. Ha állandó Cloudflare-címet használsz, irányítsd az új alagút portjára (lásd [Alagutak](#alagutak-és-sorrendjük)).

## Az ablak

A **Áttekintés** részen látható:

- a **MCP-szerver címe**: a nyilvános cím a titkos útvonallal. Addig rejtett, amíg a **Megjelenítés** gombra nem kattintasz; a **Másolás** gomb másolja;
- a használt **Alagút** és annak állapota;
- a **Helyi cím** (`http://127.0.0.1:7676/mcp`) és a beállítófájl;
- a **Indítás**, **Leállítás** és **Újraindítás** gombok, valamint a **Hogyan csatlakozhatok?**;
- a **Napló**: minden AI-eszközhívásról egy sor (mit, hol, az eredmény és az idő), valamint kapcsolati üzenetek és hibák. Szűrd Mind / Eszközök / Kapcsolat / Hibák szerint, vagy keress benne.

![Hogyan csatlakozz](../docs/img/en-help.png)

Ha egy másik DevSpace már fut ugyanazon a porton (például a konzolos verzió), az ablak ezt jelzi, és felajánlja a **Átvétel** vagy a **Csak megtekintés** lehetőséget.

A DevSpace el tud indulni a Windows-szal együtt (parancsikon a Startup mappában), és az értesítési területen is futhat. A tálcaikon mutatja az állapotot, a menüjében pedig Megjelenítés, Cím másolása, Újraindítás és Kilépés található.

## Beállítások

![Beállítások](../docs/img/en-settings-dark.png)

| Szakasz | Mit állítasz be |
|---|---|
| Helyi cím | A figyelési cím (`127.0.0.1` = csak ez a számítógép, ajánlott) és a port (alapértelmezés `7676`). |
| Mappák | Az AI által megnyitható projektmappák; az első az alapértelmezett. **Hozzáférés a projekten kívül**: Egész számítógép (alapértelmezés), Felsorolt mappák vagy Csak a projekt. |
| Megjelenés és nyelv | 47 nyelv (vagy a Windows nyelve), Világos, Sötét vagy Rendszer téma, a napló részletessége. |
| Indítás | A kiszolgáló és az alagút indítása az ablak megnyitásakor (alapból bekapcsolva); indítás a Windows-szal; az ikon megtartása az értesítési területen. |
| Alagút | Az alagutak sorrendje, az ngrok domain és az `ngrok.exe` útvonala, egy állandó Cloudflare-cím és a tokenje, a titkos útvonal. |
| Frissítések | Frissítések keresése, és hogy induláskor ellenőrizze-e (legfeljebb naponta egyszer). |
| Visszaállítás | **Alapértelmezett beállítások visszaállítása**: a jelenlegi fájl `devspace.toml.bak-<dátum-idő>` néven megmarad, a titkos útvonal pedig megmarad, hacsak nem kérsz újat. Minden szakasznak van saját **Alapértelmezések visszaállítása** hivatkozása is. |

A módosítások a **Mentés** gombbal mentődnek. Egyes beállítások (port, alagút) a **Újraindítás** után lépnek érvénybe; az ablak jelzi, ha ez szükséges.

## Alagutak és sorrendjük

Az AI-alkalmazás a felhőben fut, ezért szüksége van egy nyilvános HTTPS-címre, amely a számítógépedhez vezet. A DevSpace a lista tetejétől kezdve próbálja az alagutakat, és az első működőt használja:

![Az alagutak sorrendje](../docs/img/en-tunnels-dark.png)

| Alagút | Cím | Mire van szükség |
|---|---|---|
| Állandó Cloudflare-cím | Saját domain, soha nem változik | Egy Cloudflare-domain és alagúttoken a Cloudflare Zero Trust-ból; `cloudflared.exe` a `tools` mappában. A Cloudflare-ben állítsd be az alagút szolgáltatását `http://127.0.0.1:7677` címre (a helyi port + 1). |
| **ngrok (ajánlott)** | Ingyenes statikus domained, soha nem változik | Egy ingyenes ngrok-fiók, `ngrok.exe` a `tools` mappában, az authtoken az `ngrok config add-authtoken` paranccsal mentve, és a domain a Beállítások részben. |
| Gyors Cloudflare-alagút | Véletlenszerű, minden indításkor új | `cloudflared.exe` a `tools` mappában. Nincs szükség fiókra. |
| pinggy | Véletlenszerű, minden indításkor új | `ssh.exe` (a Windows-ba beépítve). Nincs szükség fiókra; az ingyenes munkamenetek időre korlátozottak. |

A stabil cím fontos: véletlenszerű címnél minden újraindítás után be kell illesztened az új címet az AI-alkalmazásba. Ezért ajánlott az ngrok ingyenes statikus domainnel. Egy alagút átugrásához vedd ki a jelölést, a nyilakkal változtasd a sorrendet, vagy a `devspace.toml` fájlban állítsd be a `provider = 'off'` értéket, hogy a DevSpace csak helyben fusson.

Ha az alagút megszakad (alvás, hálózatváltás, a szolgáltató korlátja), a DevSpace észreveszi, újra csatlakozik, és szükség esetén a következő alagútra vált.

## Csatlakozás a ChatGPT-hez, a Claude-hoz és a Gemini-hez

Másold ki a **MCP-szerver címe** címet az ablakból. Ilyen alakú: `https://name.ngrok-free.app/mcp/<secret>`. Add hozzá távoli MCP-kiszolgálóként az AI-alkalmazásodhoz. A DevSpace Streamable HTTP átvitelt használ, és nincs szükség bejelentkezésre (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → kapcsold be a Developer mode-ot, majd Create → illeszd be a címet → Authentication: none.
- **Claude** (claude.ai vagy asztali alkalmazás): Settings → Connectors → Add custom connector → illeszd be a címet.
- **Gemini**: a Gemini CLI MCP-kiszolgálókhoz kapcsolódik (a `settings.json` fájljában a `"httpUrl"` kulccsal). A Gemini webalkalmazásban ennek megírásakor nem voltak egyéni csatlakozók.

Az AI-alkalmazások menüneveinek a verziótól és a nyelvtől függően eltérhetnek.

A DevSpace-t a ChatGPT-vel teszteltük. A Claude és a Gemini ugyanazt az MCP-szabványt követi, de a DevSpace-szel még nem lettek tesztelve.

## Mire képes az AI

Az AI az egyik projektmappádat munkaterületként nyitja meg, majd ezeket az eszközöket használja:

| Eszköz | Mit csinál |
|---|---|
| `open_workspace`, `open_default_workspace` | Megnyit egy projektmappát (és beolvassa annak `AGENTS.md` / `CLAUDE.md` fájlját). |
| `read`, `write`, `edit` | Fájlokat olvas, ír, és azok részeit módosítja. |
| `mkdir`, `move`, `ls` | Mappákat hoz létre, áthelyez vagy átnevez, listáz. |
| `grep`, `glob` | Tartalmat és fájlneveket keres. |
| `bash`, `bash_jobs` | Parancsokat futtat (alapból PowerShell; cmd, pwsh vagy bash, ha úgy választod), a hosszúakat a háttérben is, amelyeket az ablakból leállíthatsz. |

## Biztonság

- **A titkos útvonal.** A nyilvános cím `/mcp/<secret>` végződésű. Az e nélküli alagútkérések `404` választ kapnak. Megakadályozza, hogy idegenek, akik megtalálják az alagút címedet, elérjék a szolgáltatást. A teljes címet kezeld jelszóként. Ha kiszivárog, kattints a **Új létrehozása** gombra a Beállítások részben, és illeszd be az új címet az AI-alkalmazásba.
- **Teljes lemezhozzáférés az alapértelmezés.** A "Egész számítógép" módban az AI a meghajtóid bármely mappájába olvashat és írhat, nem csak a megnyitott projektbe. A hitelesítő adatok tárolói (SSH-kulcsok, böngészőjelszavak és hasonlók) és a DevSpace saját beállításai mindig le vannak tiltva. A hozzáférés korlátozásához válaszd a **Felsorolt mappák** vagy a **Csak a projekt** lehetőséget. A projekten kívüli minden hozzáférés be van jegyezve a `.devspace-state\outside-access.log` fájlba. Ez azt is jelenti, hogy az AI módosíthatja a DevSpace által indított programokat (például `tools\ngrok.exe`), és a te felhasználói jogaiddal futtathat parancsokat, ezért csak megbízható AI-alkalmazásokkal és csevegésekkel használd.
- **Az alagútforgalomnak saját portja van.** Az alagutak a `127.0.0.1` egy külön portjára irányítanak (helyi port + 1, alapból `7677`). Minden, ami ide érkezik, internetről érkezettnek számít, és a titkos útvonalat igényli, bármit is mondanak a fejlécei. A helyi port csak a számítógépen futó programoknak válaszol; az alagútprogramok kéréseit, a továbbító fejlécekkel vagy ismétlődő `Host` fejléccel érkezőket elutasítja vagy távolinak kezeli. Ez a port soha nem mozdul el magától: ha foglalt, a DevSpace nem indul el, és megnevezi a programot, amely használja. Az ablak és a konzol a tunnel portját mutatja.
- **A DevSpace saját titkai le vannak tiltva.** A `devspace.toml` és minden másolata (például `devspace.toml.bak-...`), a `.devspace-state` mappa és a `cloudflare-tunnel.json` nem olvasható és nem módosítható a fájleszközökkel, bármely mappában és bármely hozzáférési módban.
- **A titkos útvonal kikapcsolása** beállított alagút mellett megerősítést kér, és az ablak piros figyelmeztetést mutat, amíg ki van kapcsolva.
- **A parancsok a te nevedben futnak.** A `bash` eszköz a Windows-fiókod jogaival futtat parancsokat. Csak megbízható AI-alkalmazásokat csatlakoztass, és figyeld a naplót.
- **Csak helyi.** A `provider = 'off'` beállítással kívülről semmi sem érhető el; a kiszolgáló a `127.0.0.1` címen figyel.

## Frissítések

A **Beállítások → Frissítések → Frissítések keresése** ellenőrzi ennek a tárolónak a [GitHub-kiadásait](https://github.com/snakex21/devspace-go/releases). A "Keresés a DevSpace indulásakor (legfeljebb naponta egyszer)" bekapcsolt állapotában (alapértelmezés) legfeljebb naponta egyszer néz rá, és csak tájékoztat; semmi nem települ a kattintásod nélkül.

A **Letöltés és telepítés** letölti a `devspace-gui.exe`, a `devspace.exe` és a `SHA256SUMS` fájlokat, és ellenőrzi mindkét fájlt az összegek alapján. Ha egy összeg nem egyezik, semmi nem változik. Különben a DevSpace bezáródik, lecseréli a fájljait, a korábbiakat `.old` néven megőrzi, és újraindul. A **Újdonságok** megmutatja a kiadási megjegyzéseket. A **Az előző verzió visszaállítása** visszaállítja a `.old` fájlokat.

A `devspace.toml` és a `.devspace-state` mappa frissítéskor nem változik. Linuxon és macOS-en nincs automatikus frissítés: az új csomagot a Releases oldalról töltsd le.

## Hibaelhárítás

| Probléma | Teendő |
|---|---|
| "Port 7676 is in use" | Másik program használja a portot. Az ablak megnevezi; válassz másik portot a Beállítások részben, vagy zárd be a másik programot. Ha másik DevSpace az, használd a Átvétel lehetőséget. |
| Az alagút nem indul el | Nézd meg a naplót (a Kapcsolat szűrő). ngrok esetén: benne van-e az `ngrok.exe` a `tools` mappában, mentve van-e az authtoken, helyes-e a domain? A DevSpace ekkor a következő alagutat próbálja. |
| Az AI-alkalmazás nem tud csatlakozni | Másold ki újra a címet (a titkos útvonaladdal kell végződnie), ellenőrizd, hogy az állapot "Fut", és az alagút a "ngrok — működik" állapotot mutatja. Véletlenszerű alagútnál a cím minden indításkor változik. |
| A cím újraindítás után megváltozott | Használj stabil alagutat: ngrok statikus domainnel vagy állandó Cloudflare-címmel. |
| A beállítások elromlottak | Beállítások → Visszaállítás → Alapértelmezett beállítások visszaállítása. A régi fájl `devspace.toml.bak-...` néven megmarad. |
| A DevSpace összeomlott | Magától újraindul, és legközelebb egy rövid jelentést mutat. A teljes napló a `.devspace-state\logs` mappában van. |

## Építés forráskódból

A DevSpace 3 [Zig](https://ziglang.org) 0.15.2 nyelven készült, és nincsenek más függőségei.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

A `zig.cmd` a `tools\` mappából futtatja a rögzített fordítót (lásd [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). A GUI- és ellenállóképességi tesztek a `tests\` mappában vannak; a [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) és [docs/RESILIENCE.md](../docs/RESILIENCE.md) a tervezést és a tesztek eredményeit írja le.

A 3.0 előtti verziók Go nyelven készültek. Ez a kód a git-előzményekben található (az átállás előtti címke vagy commit); a DevSpace 3 egyszer beolvassa a régi `.devspace\config.json` fájlt, és ebből írja meg a `devspace.toml` fájlt.

A csomagolt részek licencéit lásd a [NOTICE.md](../NOTICE.md) fájlban.
