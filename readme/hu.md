# DevSpace

[English](../README.md) · [Polski](pl.md) · [más nyelvek](../README.md)

**Hagyja, hogy a ChatGPT, a Claude vagy egy másik AI-alkalmazás a saját Windows-számítógépén lévő projekteken dolgozzon.**

A DevSpace egy kis helyi MCP-szerver Windowsra. Az AI-alkalmazás nyilvános alagúton keresztül csatlakozik hozzá, és ezután képes olvasni, keresni, szerkeszteni és futtatni kódot a helyi mappáiban. A fájlok a számítógépén maradnak, és semmi sem kerül fel egy további szolgáltatásra: a DevSpace csak megnyitja az alagutat és válaszol az AI-alkalmazás kéréseire.

![DevSpace ablak, futás közben](../docs/img/en-overview-dark.png)

## Tartalom

- [Gyors kezdés](#gyors-kezdés)
- [Az ablak](#az-ablak)
- [Beállítások](#beállítások)
- [Alagutak és sorrendjük](#alagutak-és-sorrendjük)
- [ChatGPT, Claude és Gemini csatlakoztatása](#chatgpt-claude-és-gemini-csatlakoztatása)
- [Mit tud az AI](#mit-tud-az-ai)
- [Biztonság](#biztonság)
- [Frissítések](#frissítések)
- [Hibaelhárítás](#hibaelhárítás)
- [Építés forráskódból](#építés-forráskódból)

## Gyors kezdés

1. Töltse le a `devspace-gui.exe` fájlt a [Releases](https://github.com/snakex21/devspace-go/releases) oldalról, és tegye saját mappába, például `C:\DevSpace`. A `devspace.exe` ugyanaz a szerver ablak nélkül, konzolhoz.
2. Egy stabil nyilvános címhez szerezzen ingyenes [ngrok](https://ngrok.com) fiókot. Tegye az `ngrok.exe` fájlt a DevSpace melletti `tools` mappába, egyszer futtassa az `ngrok config add-authtoken <your token>` parancsot, és másolja ki az ngrok irányítópultjáról az ingyenes statikus domainjét (például `name.ngrok-free.app`).
3. Kattintson duplán a `devspace-gui.exe` fájlra. Az első indításkor mellé kiír egy kommentezett `devspace.toml` fájlt, és elindítja a szervert és az alagutat.
4. A **Beállítások** részben adja hozzá a projektmappáit, illesszen be az ngrok domaint, majd kattintson a **Mentés** és a **Újraindítás** gombra.
5. Kattintson a **Másolás** gombra a "MCP-szerver címe" mellett, és adja hozzá ezt a címet az AI-alkalmazásához (lásd: [Csatlakoztatás](#chatgpt-claude-és-gemini-csatlakoztatása)).

Nincs szükség telepítőre és parancssorra. Minden beállítás az ablakban és a `devspace.toml` fájlban van; a kettő szinkronban marad.

## Az ablak

A **Áttekintés** a következőket mutatja:

- a **MCP-szerver címe**: a nyilvános címet a titkos útvonallal. Addig rejtett, amíg a **Megjelenítés** gombra nem kattint; a **Másolás** átmásolja;
- a használatban lévő **Alagút** és annak állapota;
- a **Helyi cím** (`http://127.0.0.1:7676/mcp`) és a beállítási fájl;
- a **Indítás**, **Leállítás** és **Újraindítás** gombok, valamint a **Hogyan csatlakozhatok?**;
- a **Napló**: egy sor minden olyan eszközhívásról, amit az AI végez (mit, hol, az eredmény és az idő), plusz kapcsolati üzenetek és hibák. Szűrheti a Mind / Eszközök / Kapcsolat / Hibák gombokkal, vagy kereshet benne.

![Hogyan csatlakozzon](../docs/img/en-help.png)

Ha ugyanazon a porton már fut másik DevSpace (például a konzolos változat), az ablak jelzi ezt, és felajánlja a **Átvétel** vagy a **Csak megtekintés** lehetőséget.

A DevSpace indulhat a Windows-szal együtt (parancsikon az Indítás mappában), és lakhat az értesítési területen. A tálcaikon mutatja az állapotot, a menüjében pedig Megjelenítés, Cím másolása, Újraindítás és Kilépés található.

## Beállítások

![Beállítások](../docs/img/en-settings-dark.png)

| Szakasz | Mit állít be |
|---|---|
| Helyi cím | A figyelési cím (`127.0.0.1` = csak ez a számítógép, ajánlott) és a port (alapértelmezés `7676`). |
| Mappák | Azok a projektmappák, amelyeket az AI megnyithat; az első az alapértelmezett. **Hozzáférés a projekten kívül**: Egész számítógép (alapértelmezés), Felsorolt mappák vagy Csak a projekt. |
| Megjelenés és nyelv | 48 nyelv (vagy a Windows nyelve), Világos, Sötét vagy Rendszer téma, a napló részletessége. |
| Indítás | A szerver és az alagút indítása az ablak megnyitásakor (alapértelmezésben be); indítás a Windows-szal; az ikon megtartása az értesítési területen. |
| Alagút | Az alagutak sorrendje, az ngrok domain és az `ngrok.exe` útvonala, egy állandó Cloudflare-cím és a tokenje, a titkos útvonal. |
| Frissítések | Frissítések keresése, és hogy induláskor ellenőrizzen-e (legfeljebb naponta egyszer). |
| Visszaállítás | **Alapértelmezett beállítások visszaállítása**: a jelenlegi fájl `devspace.toml.bak-<date-time>` néven megmarad, a titkos útvonal pedig megmarad, hacsak nem kér újat. Minden szakasznak van saját **Alapértelmezések visszaállítása** hivatkozása is. |

A változtatásokat a **Mentés** gombbal menti. Ezek közül néhány (port, alagút) a **Újraindítás** után lép érvénybe; az ablak jelzi, mikor.

## Alagutak és sorrendjük

Az AI-alkalmazás a felhőben fut, ezért szüksége van egy nyilvános HTTPS-címre, amely a számítógépéhez vezet. A DevSpace a lista tetejétől kezdve próbálja az alagutakat, és az első működőt használja:

![Alagutak sorrendje](../docs/img/en-tunnels-dark.png)

| Alagút | Cím | Mire van szüksége |
|---|---|---|
| Állandó Cloudflare-cím | Saját hosztneve, soha nem változik | Cloudflare-domain és alagút-token a Cloudflare Zero Trust-ból; `cloudflared.exe` a `tools` mappában. |
| **ngrok (ajánlott)** | Az Ön ingyenes statikus domainje, soha nem változik | Ingyenes ngrok-fiók, `ngrok.exe` a `tools` mappában, az `ngrok config add-authtoken` paranccsal mentett authtoken, és a domain a Beállítások részben. |
| Gyors Cloudflare-alagút | Véletlenszerű, minden indításkor új | `cloudflared.exe` a `tools` mappában. Nincs szükség fiókra. |
| pinggy | Véletlenszerű, minden indításkor új | `ssh.exe` (a Windows része). Nincs szükség fiókra; az ingyenes munkamenetek időben korlátosak. |

A stabil cím fontos: véletlenszerű címnél minden újraindítás után be kell illesztenie az új címet az AI-alkalmazásba. Ezért ajánlott az ngrok ingyenes statikus domainnel. Egy alagút kihagyásához törölje a jelölést, a nyilakkal változtathatja a sorrendet, vagy a `devspace.toml` fájlban állítsa a `provider = 'off'` értéket, ha a DevSpace-t csak helyben szeretné tartani.

Ha az alagút megszakad (alvás, hálózatváltás, a szolgáltató korlátja), a DevSpace ezt észreveszi, újracsatlakozik, és szükség esetén a következő alagútra vált.

## ChatGPT, Claude és Gemini csatlakoztatása

Másolja ki a **MCP-szerver címe** címet az ablakból. Ilyesmi: `https://name.ngrok-free.app/mcp/<secret>`. Adja hozzá az AI-alkalmazásához távoli MCP-szerverként. A DevSpace Streamable HTTP átvitelt használ, és nem igényel bejelentkezést (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → kapcsolja be a Developer mode-ot, majd Create → illessze be a címet → Authentication: none.
- **Claude** (claude.ai vagy az asztali alkalmazás): Settings → Connectors → Add custom connector → illessze be a címet.
- **Gemini**: a Gemini CLI MCP-szerverekhez csatlakozik (`"httpUrl"` a `settings.json` fájljában). A Gemini webalkalmazásban az írás idején nem voltak egyéni csatlakozók.

Az AI-alkalmazások menüneve verziónként és nyelvenként eltérhet.

A DevSpace-t ChatGPT-vel tesztelték. A Claude és a Gemini ugyanazt az MCP-szabványt követi, de a DevSpace-szel még nem tesztelték őket.

## Mit tud az AI

Az AI az egyik projektmappát munkaterületként nyitja meg, majd ezeket az eszközöket használja:

| Eszköz | Mit csinál |
|---|---|
| `open_workspace`, `open_default_workspace` | Egy projektmappa megnyitása (és a `AGENTS.md` / `CLAUDE.md` fájljának olvasása). |
| `read`, `write`, `edit` | Fájlok olvasása, írása, részeik módosítása. |
| `mkdir`, `move`, `ls` | Mappák létrehozása, áthelyezés vagy átnevezés, listázás. |
| `grep`, `glob` | Tartalomban és fájlnevekben keresés. |
| `bash`, `bash_jobs` | Parancsok futtatása (alapértelmezetten PowerShell; cmd, pwsh vagy bash, ha ezt választja), a hosszúak háttérben is, amelyeket az ablakból lehet leállítani. |

## Biztonság

- **A titkos útvonal.** A nyilvános cím `/mcp/<secret>` részre végződik. Az alagúton keresztül ez nélkül érkező kérések `404`-et kapnak. Ez távol tartja azokat az idegeneket, akik megtalálják az alagút címét. A teljes címet kezelje jelszóként. Ha kiszivárog, kattintson a **Új létrehozása** gombra a Beállítások részben, és illessze be az új címet az AI-alkalmazásba.
- **A teljes lemez elérése az alapértelmezés.** A "Egész számítógép" beállítással az AI bármelyik mappát olvashatja és írhatja a meghajtóin, nem csak a megnyitott projektet. A hitelesítési adattárak (SSH-kulcsok, böngésző-jelszavak és hasonlók) és a DevSpace saját beállításai mindig blokkoltak. Az elérés korlátozásához válassza a **Felsorolt mappák** vagy a **Csak a projekt** lehetőséget. A projekten kívüli minden hozzáférés rögzítésre kerül a `.devspace-state\outside-access.log` fájlban.
- **A parancsok az Ön nevében futnak.** A `bash` eszköz a Windows-fiókja jogaival futtat parancsokat. Csak megbízható AI-alkalmazásokat csatlakoztasson, és figyelje a naplót.
- **Csak helyi.** A `provider = 'off'` beállítással kívülről semmi sem érhető el; a szerver a `127.0.0.1` címen figyel.

## Frissítések

A **Beállítások → Frissítések → Frissítések keresése** ellenőrzi ennek a tárolónak a [GitHub-kiadásait](https://github.com/snakex21/devspace-go/releases). A "Keresés a DevSpace indulásakor (legfeljebb naponta egyszer)" bekapcsolt állapotában (alapértelmezés) legfeljebb naponta egyszer néz rá, és csak értesít; semmi sem települ az Ön kattintása nélkül.

A **Letöltés és telepítés** letölti a `devspace-gui.exe`, a `devspace.exe` és az `SHA256SUMS` fájlokat, és mindkét fájlt ellenőrzi az összegekkel. Ha egy összeg nem egyezik, semmi sem változik. Ezután a DevSpace bezáródik, lecseréli a fájljait, a korábbiakat `.old` néven megtartja, és újraindul. A **Újdonságok** megjeleníti a kiadási jegyzeteket. A **Az előző verzió visszaállítása** visszaállítja a `.old` fájlokat.

A `devspace.toml` fájlt és a `.devspace-state` mappát a frissítés nem érinti.

## Hibaelhárítás

| Probléma | Mit tegyen |
|---|---|
| "Port 7676 is in use" | Egy másik program használja a portot. Az ablak megnevezi; válasszon másik portot a Beállítások részben, vagy zárja be a másik programot. Ha másik DevSpace az, használja a Átvétel lehetőséget. |
| Az alagút nem indul el | Nézze meg a naplót (Kapcsolat szűrő). ngrok esetén: az `ngrok.exe` a `tools` mappában van-e, mentve van-e az authtoken, helyes-e a domain? A DevSpace ekkor a következő alagutat próbálja. |
| Az AI-alkalmazás nem tud csatlakozni | Másolja ki újra a címet (a titkos útvonalával kell végződnie), ellenőrizze, hogy az állapot "Fut", és hogy az alagút a "ngrok — működik" állapotot mutatja-e. Véletlenszerű alagútnál a cím minden indításkor változik. |
| Újraindítás után megváltozott a cím | Használjon stabil alagutat: ngrok statikus domainnel vagy állandó Cloudflare-címet. |
| Rossz lett a beállítás | Beállítások → Visszaállítás → Alapértelmezett beállítások visszaállítása. A régi fájl `devspace.toml.bak-...` néven megmarad. |
| A DevSpace összeomlott | Magától újraindul, és legközelebb rövid jelentést mutat. A teljes napló a `.devspace-state\logs` mappában van. |

## Építés forráskódból

A DevSpace 3 [Zig](https://ziglang.org) 0.15.2 nyelven íródott, és más függősége nincs.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

A `zig.cmd` a `tools\` mappából futtatja a rögzített fordítót (lásd: [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). A GUI- és rugalmassági tesztek a `tests\` mappában vannak; a [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), a [docs/DESIGN.md](../docs/DESIGN.md) és a [docs/RESILIENCE.md](../docs/RESILIENCE.md) a tervezést és a tesztek eredményeit írja le.

A 3.0 előtti verziók Go nyelven íródtak. Ez a kód a git-előzményekben található (a váltás előtti címke vagy commit); a DevSpace 3 egyszer beolvassa a régi `.devspace\config.json` fájlt, és abból írja a `devspace.toml` fájlt.

A beépített részek licencéit lásd: [NOTICE.md](../NOTICE.md).
