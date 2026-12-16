# DevSpace

**Laat ChatGPT, Claude of ’n ander KI-app in die projekte op jou eie rekenaar werk.**

DevSpace is ’n klein plaaslike MCP-bediener vir Windows (met ’n venster), en vir Linux en macOS (’n konsoleprogram, eksperimenteel). Jou KI-app koppel daaraan deur ’n openbare tonnel en kan dan kode in jou plaaslike vouers lees, soek, wysig en uitvoer. Die lêers bly op jou rekenaar, en niks word na ’n bykomende diens opgelaai nie: DevSpace open net die tonnel en antwoord die KI-app se versoeke.

![DevSpace-venster, lopend](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Ander tale](../README.md)

## Inhoud

- [Vinnige begin](#vinnige-begin)
- [Linux en macOS (eksperimenteel)](#linux-en-macos-eksperimenteel)
- [Opgradeer vanaf DevSpace 2.x](#opgradeer-vanaf-devspace-2x)
- [Die venster](#die-venster)
- [Instellings](#instellings)
- [Tonnels en hul volgorde](#tonnels-en-hul-volgorde)
- [Koppel ChatGPT, Claude en Gemini](#koppel-chatgpt-claude-en-gemini)
- [Wat die KI kan doen](#wat-die-ki-kan-doen)
- [Sekuriteit](#sekuriteit)
- [Opdaterings](#opdaterings)
- [Probleemoplossing](#probleemoplossing)
- [Bou vanuit bronkode](#bou-vanuit-bronkode)

## Vinnige begin

1. Laai `devspace-gui.exe` af vanaf [Releases](https://github.com/snakex21/devspace-go/releases) en plaas dit in sy eie vouer, byvoorbeeld `C:\DevSpace`. `devspace.exe` is dieselfde bediener sonder ’n venster, vir ’n konsole.
2. Vir ’n stabiele openbare adres, kry ’n gratis [ngrok](https://ngrok.com)-rekening. Plaas `ngrok.exe` in ’n `tools`-vouer naas DevSpace, voer `ngrok config add-authtoken <your token>` een keer uit, en kopieer jou gratis statiese domein (byvoorbeeld `name.ngrok-free.app`) uit die ngrok-paneel.
3. Dubbelklik op `devspace-gui.exe`. By die eerste begin skryf dit ’n becommentariëerde `devspace.toml` naas homself en begin die bediener en die tonnel.
4. In **Instellings**, voeg jou projekvouers by en plak die ngrok-domein, klik dan **Stoor** en **Herbegin**.
5. Klik **Kopieer** langs "MCP-bedieneradres" en voeg daardie adres by in jou KI-app (sien [Koppel](#koppel-chatgpt-claude-en-gemini)).

Geen installeerder of opdragreël is nodig nie. Alle instellings is in die venster en in `devspace.toml`; albei bly gesinkroniseer.

## Linux en macOS (eksperimenteel)

Vanaf 3.1 het elke vrystelling ook konsolepakkette: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) en `devspace-macos-x64.tar.gz` (Intel). Dit is dieselfde bediener met dieselfde gereedskap en tonnels as `devspace.exe`, sonder ’n venster: die instellings is in `devspace.toml`. Hierdie pakkette word outomaties op GitHub gebou en getoets, maar is nog min op werklike rekenaars gebruik, so meld asseblief probleme.

1. Laai die pakket vir jou stelsel en `SHA256SUMS` af vanaf [Releases](https://github.com/snakex21/devspace-go/releases), kontroleer dit (`sha256sum -c SHA256SUMS --ignore-missing`, op macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) en pak dit uit: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` en, as jou uitpakprogram die modus verloor het, `chmod +x devspace`. Op macOS is die program nie genotariseer nie; as macOS weier om dit oop te maak, voer `xattr -d com.apple.quarantine devspace` uit (net vir ’n lêer waarvan jy die som gekontroleer het).
3. Voer `./devspace` uit. Met die eerste begin skryf dit ’n becommentariëerde `devspace.toml` na `~/.config/devspace/` op Linux (`$XDG_CONFIG_HOME/devspace` as dit gestel is) of `~/Library/Application Support/DevSpace/` op macOS, met sy toestand in `.devspace-state` langs dit, en begin die bediener en die tonnel. Vir ’n draagbare opstelling, plaas ’n `devspace.toml` langs die program: dan word daardie vouer gebruik. `--config FILE` kies ’n ander lêer.
4. Tonnelprogramme: installeer `ngrok` of `cloudflared` (in jou `PATH`) of plaas hulle in ’n `tools`-vouer langs die program of langs `devspace.toml`; pinggy gebruik `ssh` (OpenSSH).
5. Wysig `devspace.toml` (projekvouers onder `[workspaces]`, die ngrok-domein onder `[tunnel.ngrok]`), stop dan DevSpace met Ctrl+C en begin dit weer. Kopieer die MCP-bedieneradres uit die blokkie in die konsole na jou KI-app (sien [Koppel](#koppel-chatgpt-claude-en-gemini)).

Wat verskil van Windows:

- Die `bash`-gereedskap voer jou aanmeldskul `bash -l` uit (of `sh` as daar geen bash is nie); PowerShell 7 (`pwsh`) met `shell = 'powershell'`.
- Volledige toegang blokkeer ook die sleutelbosse en sleutelringe (`~/Library/Keychains`, `~/.local/share/keyrings`), blaaierprofiele en DevSpace se eie instellingsvouer. `devspace.toml` en die toestandlêers is net deur jou leesbaar.
- Wanneer ’n opdrag gestop word, word alles wat dit begin het, saam daarmee gestop, behalwe programme wat met opset sy sessie verlaat (daemons, `setsid`).
- Geen outomatiese opdaterings nie: laai die nuwe pakket af en vervang die program.
- Begin saam met die stelsel is nie ingebou nie. As jy dit wil hê, gebruik ’n systemd-gebruikersdiens op Linux (`~/.config/systemd/user/devspace.service` met `ExecStart=/path/to/devspace` en `Restart=on-failure`, dan `systemctl --user enable --now devspace`) of ’n LaunchAgent met `KeepAlive` op macOS.

## Opgradeer vanaf DevSpace 2.x

**DevSpace 3.0.0 was slegs vir Windows.** Vanaf 3.1 het Linux en macOS die konsolepakkette hierbo (eksperimenteel); jy kan ook daar DevSpace 2.x aanhou gebruik.

1. Maak DevSpace 2.x toe.
2. Plaas `devspace-gui.exe` (en `devspace.exe` as jy die konsole gebruik) in die vouer van jou ou DevSpace, of in ’n nuwe vouer, en dubbelklik op `devspace-gui.exe`.
3. **Plak die nuwe adres in jou KI-app.** DevSpace 2.x het geen geheime pad gehad nie, so die adres in jou KI-app eindig met `/mcp` en sal nie meer deur die tonnel werk nie. Kopieer die nuwe **MCP-bedieneradres** uit die venster (dit eindig met `/mcp/<secret>`) en vervang die ou adres in jou KI-app: verwyder die ou konnektor en voeg ’n nuwe een by met hierdie adres.

Jou instellings bly behoue: by sy eerste begin lees DevSpace 3 die ou `.devspace\config.json` een keer (vouers, poort, toegangsmodus, tonnel, ngrok-domein) en skryf `devspace.toml`. Die `tools`-vouer (`ngrok.exe`, `cloudflared.exe`) word soos voorheen gebruik. As jy ’n permanente Cloudflare-adres gebruik, wys dit na die nuwe tonnelpoort (sien [Tonnels](#tonnels-en-hul-volgorde)).

## Die venster

**Oorsig** wys:

- die **MCP-bedieneradres**: die openbare adres met die geheime pad. Dit is versteek totdat jy **Wys** klik; **Kopieer** kopieer dit;
- die **Tonnel** in gebruik en sy toestand;
- die **Plaaslike adres** (`http://127.0.0.1:7676/mcp`) en die instellingslêer;
- **Begin**, **Stop** en **Herbegin**, en **Hoe koppel ek?**;
- die **Logboek**: een reël vir elke gereedskapsoproep wat die KI doen (wat, waar, die resultaat en die tyd), plus konneksieboodskappe en foute. Filtreer dit met Alles / Gereedskap / Verbinding / Foute, of soek daarin.

![Hoe om te koppel](../docs/img/en-help.png)

As ’n ander DevSpace reeds op dieselfde poort loop (byvoorbeeld die konsoleweergawe), sê die venster dit en bied **Neem oor** of **Slegs kyk** aan.

DevSpace kan saam met Windows begin (’n snelkoppeling in jou Startup-vouer) en kan in die kennisgewingsarea woon. Die bakkieikoon wys die toestand, en die kieslys het Wys, Kopieer adres, Herbegin en Verlaat.

## Instellings

![Instellings](../docs/img/en-settings-dark.png)

| Afdeling | Wat jy stel |
|---|---|
| Plaaslike adres | Luisteradres (`127.0.0.1` = net hierdie rekenaar, aanbeveel) en poort (standaard `7676`). |
| Vouers | Projekvouers wat die KI mag oopmaak; die eerste een is die standaard. **Toegang buite die projek**: Hele rekenaar (standaard), Gelyste vouers, of Net projek. |
| Voorkoms en taal | 47 tale (of die Windows-taal), Lig, Donker of Stelsel-tema, en hoe gedetailleerd die logboek is. |
| Begin | Begin die bediener en tonnel wanneer die venster oopgaan (standaard aan); begin saam met Windows; hou die ikoon in die kennisgewingsarea. |
| Tonnel | Die tonnelvolgorde, die ngrok-domein en die pad na `ngrok.exe`, ’n permanente Cloudflare-adres en sy token, die geheime pad. |
| Opdaterings | Soek vir opdaterings, en of dit by begin nagaan (hoogstens een keer per dag). |
| Herstel | **Herstel standaardinstellings**: die huidige lêer word as `devspace.toml.bak-<date-time>` bewaar, en die geheime pad bly, tensy jy ’n nuwe een vra. Elke afdeling het ook sy eie **Herstel standaarde**-skakel. |

Veranderinge word gestoor met **Stoor**. Sommige daarvan (poort, tonnel) werk eers na **Herbegin**; die venster sê vir jou wanneer.

## Tonnels en hul volgorde

Die KI-app loop in die wolk, so dit het ’n openbare HTTPS-adres nodig wat na jou rekenaar lei. DevSpace probeer die tonnels van bo af in die lys en gebruik die eerste een wat werk:

![Tonnelvolgorde](../docs/img/en-tunnels-dark.png)

| Tonnel | Adres | Wat dit nodig het |
|---|---|---|
| Permanente Cloudflare-adres | Jou eie hostnaam, verander nooit | ’n Domein op Cloudflare en ’n tonneltoken van Cloudflare Zero Trust; `cloudflared.exe` in `tools`. In Cloudflare, stel die tonnel se diens op `http://127.0.0.1:7677` (die plaaslike poort + 1). |
| **ngrok (aanbeveel)** | Jou gratis statiese domein, verander nooit | ’n gratis ngrok-rekening, `ngrok.exe` in `tools`, die authtoken wat met `ngrok config add-authtoken` gestoor is, en die domein in Instellings. |
| Vinnige Cloudflare-tonnel | Willekeurig, nuut by elke begin | `cloudflared.exe` in `tools`. Geen rekening nie. |
| pinggy | Willekeurig, nuut by elke begin | `ssh.exe` (ingebou in Windows). Geen rekening nie; gratis sessies is tydsgebonde. |

’n Stabiele adres is belangrik: met ’n willekeurige adres moet jy na elke herbegin die nuwe adres in jou KI-app plak. Daarom is ngrok met ’n gratis statiese domein die aanbevole keuse. Ontmerk ’n tonnel om dit oor te slaan, gebruik die pyltjies om die volgorde te verander, of stel `provider = 'off'` in `devspace.toml` om DevSpace net plaaslik te hou.

Wanneer die tonnel afval (slaap, netwerkverandering, die verskaffer se limiet), merk DevSpace dit op en koppel weer, en val indien nodig terug na die volgende tonnel.

## Koppel ChatGPT, Claude en Gemini

Kopieer die **MCP-bedieneradres** uit die venster. Dit lyk soos `https://name.ngrok-free.app/mcp/<secret>`. Voeg dit by jou KI-app as ’n afstandelike MCP-bediener. DevSpace gebruik die Streamable HTTP-vervoer en benodig geen aanmelding (OAuth) nie.

- **ChatGPT**: Settings → Apps & Connectors → Advanced → skakel Developer mode aan, dan Create → plak die adres → Authentication: none.
- **Claude** (claude.ai of die desktop-app): Settings → Connectors → Add custom connector → plak die adres.
- **Gemini**: die Gemini CLI koppel aan MCP-bedieners (`"httpUrl"` in sy `settings.json`). Die Gemini-webapp het nog geen pasgemaakte konnektors gehad toe dit geskryf is nie.

Menunamme in die KI-apps kan verskil volgens weergawe en taal.

DevSpace is met ChatGPT getoets. Claude en Gemini volg dieselfde MCP-standaard, maar is nog nie met DevSpace getoets nie.

## Wat die KI kan doen

Die KI open een van jou projekvouers as ’n werkruimte en gebruik dan hierdie gereedskap:

| Gereedskap | Wat dit doen |
|---|---|
| `open_workspace`, `open_default_workspace` | Open ’n projekvouer (en lees sy `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lees lêers, skryf hulle, verander dele daarvan. |
| `mkdir`, `move`, `ls` | Skep vouers, skuif of hernoem, lys. |
| `grep`, `glob` | Soek in inhoud en lêernaam. |
| `bash`, `bash_jobs` | Voer opdragte uit (standaard PowerShell; cmd, pwsh of bash as jy kies), ook lang opdragte op die agtergrond, wat jy vanuit die venster kan stop. |

## Sekuriteit

- **Die geheime pad.** Die openbare adres eindig met `/mcp/<secret>`. Versoeke deur die tonnel sonder dit kry `404`. Dit hou vreemdelinge wat jou tonneladres vind uit. Behandel die volledige adres soos ’n wagwoord. As dit uitlek, klik **Genereer nuwe** in Instellings en plak die nuwe adres in jou KI-app.
- **Volledige skyftoegang is die standaard.** Met "Hele rekenaar" kan die KI enige vouer op jou skyfies lees en skryf, nie net die oop projek nie. Credential-stores (SSH-sleutels, blaaierwagwoorde en soortgelyke) en DevSpace se eie instellings word altyd geblokkeer. Om toegang te beperk, kies **Gelyste vouers** of **Net projek**. Elke toegang buite die projek word in `.devspace-state\outside-access.log` aangeteken. Dit beteken ook dat die KI die programme wat DevSpace begin, kan verander (byvoorbeeld `tools\ngrok.exe`) en opdragte met jou gebruikerregte kan uitvoer, so gebruik dit net met KI-apps en klets wat jy vertrou.
- **Tonnelverkeer het sy eie poort.** Tonnels stuur na ’n afsonderlike poort op `127.0.0.1` (die plaaslike poort + 1, standaard `7677`). Alles wat daar aankom tel as vanaf die internet en benodig die geheime pad, ongeag sy koptekste. Die plaaslike poort antwoord net aan programme op hierdie rekenaar; versoeke van tonnelprogramme, met deurstuurkoptekste of met ’n herhaalde `Host`-kopteks, word geweier of as afstand behandel. Hierdie poort skuif nooit self nie: as dit geneem is, begin DevSpace nie en noem dit die program wat dit gebruik nie. Die venster en die konsole wys die tonnelpoort.
- **DevSpace se eie geheime is geblokkeer.** `devspace.toml` en elke kopie daarvan (byvoorbeeld `devspace.toml.bak-...`), die `.devspace-state`-vouer en `cloudflare-tunnel.json` kan nie deur die lêergereedskap gelees of verander word nie, in enige vouer en in enige toegangsmodus.
- **Die geheime pad afskakel** met ’n tonnel wat opgestel is, vra om bevestiging, en die venster wys ’n rooi waarskuwing solank dit af bly.
- **Opdragte loop as jy.** Die `bash`-gereedskap voer opdragte uit met jou Windows-rekening se regte. Koppel net KI-apps waaraan jy vertrou, en hou die logboek dop.
- **Net plaaslik.** Met `provider = 'off'` is niks van buite bereikbaar nie; die bediener luister op `127.0.0.1`.

## Opdaterings

**Instellings → Opdaterings → Soek vir opdaterings** kyk na hierdie bewaarplek se [GitHub-vrystellings](https://github.com/snakex21/devspace-go/releases). Met "Soek wanneer DevSpace begin (hoogstens een keer per dag)" aan (die standaard) kyk dit hoogstens een keer per dag en sê net vir jou; niks word installeer sonder jou klik nie.

**Laai af en installeer** laai `devspace-gui.exe`, `devspace.exe` en `SHA256SUMS` af, en kontroleer albei lêers teen die somme. As ’n som nie pas nie, verander niks nie. Dan maak DevSpace toe, vervang sy lêers, bewaar die vorige as `.old` en begin weer. **Wat is nuut** wys die vrystellingnotas. **Herstel die vorige weergawe** bring die `.old`-lêers terug.

Jou `devspace.toml` en die `.devspace-state`-vouer word nie deur ’n opdatering geraak nie. Op Linux en macOS is daar geen outomatiese opdatering nie: laai die nuwe pakket van Releases af.

## Probleemoplossing

| Probleem | Wat om te doen |
|---|---|
| "Port 7676 is in use" | ’n Ander program gebruik die poort. Die venster noem dit; kies ’n ander poort in Instellings, of maak die ander program toe. As dit ’n ander DevSpace is, gebruik Neem oor. |
| Die tonnel begin nie | Kyk die logboek (Verbinding-filter). Vir ngrok: is `ngrok.exe` in `tools`, is die authtoken gestoor, is die domein reg? DevSpace probeer dan die volgende tonnel. |
| Die KI-app kan nie koppel nie | Kopieer die adres weer (dit moet met jou geheime pad eindig), kontroleer dat die toestand "Loop" is, en dat die tonnel "ngrok — werk" wys. Met ’n willekeurige tonnel verander die adres by elke begin. |
| Adres het verander na ’n herbegin | Gebruik ’n stabiele tonnel: ngrok met ’n statiese domein, of ’n permanente Cloudflare-adres. |
| Instellings het verkeerd gegaan | Instellings → Herstel → Herstel standaardinstellings. Die ou lêer bly as `devspace.toml.bak-...`. |
| DevSpace het ineengestort | Dit begin self weer en wys ’n kort verslag die volgende keer. Die volledige logboek is in `.devspace-state\logs`. |

## Bou vanuit bronkode

DevSpace 3 is geskryf in [Zig](https://ziglang.org) 0.15.2 en het geen ander afhanklikhede nie.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` voer die vasgemaakte kompilator uit `tools\` uit (sien [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Die GUI- en veerkragtigheidstoetse is in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) en [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskryf die ontwerp en die toetsresultate.

Weergawes voor 3.0 is in Go geskryf. Daardie kode is in die git-geskiedenis (merker of verbintenis voor die oorskakeling); DevSpace 3 lees sy ou `.devspace\config.json` een keer en skryf `devspace.toml` daaruit.

Sien [NOTICE.md](../NOTICE.md) vir lisensies van ingeslote dele.
