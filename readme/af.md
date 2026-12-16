# DevSpace

**Laat ChatGPT, Claude of 'n ander KI-app in die projekte op jou eie Windows-rekenaar werk.**

DevSpace is 'n klein plaaslike MCP-bediener vir Windows. Jou KI-app koppel daaraan via 'n openbare tonnel en kan dan kode in jou plaaslike vouers lees, soek, wysig en uitvoer. Die lêers bly op jou rekenaar, en niks word na 'n bykomende diens opgelaai nie: DevSpace maak net die tonnel oop en antwoord die KI-app se versoeke.

![DevSpace-venster, besig om te loop](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [ander tale](../README.md)

## Inhoud

- [Vinnige begin](#vinnige-begin)
- [Die venster](#die-venster)
- [Instellings](#instellings)
- [Tonnels en hul volgorde](#tonnels-en-hul-volgorde)
- [Koppel ChatGPT, Claude en Gemini](#koppel-chatgpt-claude-en-gemini)
- [Wat die KI kan doen](#wat-die-ki-kan-doen)
- [Sekuriteit](#sekuriteit)
- [Opdaterings](#opdaterings)
- [Probleemoplossing](#probleemoplossing)
- [Bou vanaf bronkode](#bou-vanaf-bronkode)

## Vinnige begin

1. Laai `devspace-gui.exe` af van [Releases](https://github.com/snakex21/devspace-go/releases) en plaas dit in sy eie vouer, byvoorbeeld `C:\DevSpace`. `devspace.exe` is dieselfde bediener sonder 'n venster, vir 'n konsole.
2. Vir 'n stabiele openbare adres, kry 'n gratis [ngrok](https://ngrok.com)-rekening. Plaas `ngrok.exe` in 'n `tools`-vouer langs DevSpace, voer `ngrok config add-authtoken <jou token>` een keer uit, en kopieer jou gratis statiese domein (byvoorbeeld `name.ngrok-free.app`) van die ngrok-paneel.
3. Dubbelklik op `devspace-gui.exe`. By die eerste begin skryf dit 'n becommentariëerde `devspace.toml` langs homself en begin die bediener en die tonnel.
4. Voeg in die **Instellings**-oortjie jou projekvouers by en plak die ngrok-domein, klik dan op **Stoor** en **Herbegin**.
5. Klik op **Kopieer** langs "MCP-bedieneradres" en voeg daardie adres by in jou KI-app (sien [Koppeling](#koppel-chatgpt-claude-en-gemini)).

Geen installeerder of opdragreël is nodig nie. Alle instellings is in die venster en in `devspace.toml`; albei bly gesinchroniseer.

## Die venster

**Oorsig** wys:

- die **MCP-bedieneradres**: die openbare adres met die geheime pad. Dit is versteek totdat jy op **Wys** klik; **Kopieer** kopieer dit;
- die **Tonnel** wat gebruik word en sy toestand;
- die **Plaaslike adres** (`http://127.0.0.1:7676/mcp`) en die instellingslêer;
- **Begin**, **Stop** en **Herbegin**, en **Hoe koppel ek?**;
- die **Logboek**: een reël vir elke gereedskapsoproep wat die KI maak (wat, waar, die resultaat en die tyd), plus koppelingsboodskappe en foute. Filtreer dit met Alles / Gereedskap / Verbinding / Foute, of soek daarin.

![Hoe om te koppel](../docs/img/en-help.png)

As 'n ander DevSpace reeds op dieselfde poort loop (byvoorbeeld die konsoleweergawe), sê die venster dit en bied **Neem oor** of **Slegs kyk** aan.

DevSpace kan saam met Windows begin ('n kortpad in jou Opstartvouer) en kan in die kennisgewingsarea bly. Die bakkie-ikoon wys die toestand, en sy kieslys bevat Wys, Kopieer adres, Herbegin en Verlaat.

## Instellings

![Instellings](../docs/img/en-settings-dark.png)

| Afdeling | Wat jy instel |
|---|---|
| Plaaslike adres | Luisteradres (`127.0.0.1` = net hierdie rekenaar, aanbeveel) en poort (standaard `7676`). |
| Vouers | Projekvouers wat die KI mag oopmaak; die eerste een is die standaard. **Toegang buite die projek**: Hele rekenaar (standaard), Gelyste vouers of Net projek. |
| Voorkoms en taal | 48 tale (of die Windows-taal), Lig, Donker of Stelsel-tema, hoe breedvoerig die logboek is. |
| Begin | Begin die bediener en tonnel wanneer die venster oopgaan (standaard aan); begin saam met Windows; hou die ikoon in die kennisgewingsarea. |
| Tonnel | Die tonnelvolgorde, die ngrok-domein en die pad na `ngrok.exe`, 'n permanente Cloudflare-adres en sy token, die geheime pad. |
| Opdaterings | Soek vir opdaterings, en of dit by begin nagaan (hoogstens een keer per dag). |
| Herstel | **Herstel standaardinstellings**: die huidige lêer word as `devspace.toml.bak-<datum-tyd>` bewaar; die geheime pad bly, tensy jy 'n nuwe vra. Elke afdeling het ook sy eie skakel **Herstel standaarde**. |

Veranderinge word met **Stoor** gestoor. Sommige (poort, tonnel) werk eers na **Herbegin**; die venster sê vir jou wanneer.

## Tonnels en hul volgorde

Die KI-app loop in die wolk, so dit het 'n openbare HTTPS-adres nodig wat na jou rekenaar lei. DevSpace probeer die tonnels van bo na onder in die lys en gebruik die eerste een wat werk:

![Tonnelvolgorde](../docs/img/en-tunnels-dark.png)

| Tonnel | Adres | Wat dit nodig het |
|---|---|---|
| Permanente Cloudflare-adres | Jou eie gasheernaam, verander nooit | 'n Domein op Cloudflare en 'n tonneltoken van Cloudflare Zero Trust; `cloudflared.exe` in `tools`. |
| **ngrok (aanbeveel)** | Jou gratis statiese domein, verander nooit | 'n Gratis ngrok-rekening, `ngrok.exe` in `tools`, die authtoken wat met `ngrok config add-authtoken` gestoor is, en die domein in Instellings. |
| Vinnige Cloudflare-tonnel | Ewekansig, nuut by elke begin | `cloudflared.exe` in `tools`. Geen rekening nie. |
| pinggy | Ewekansig, nuut by elke begin | `ssh.exe` (ingebou in Windows). Geen rekening nie; gratis sessies is tydgebonde. |

'n Stabiele adres maak saak: met 'n ewekansige een moet jy na elke herbegin die nuwe adres in jou KI-app plak. Daarom is ngrok met 'n gratis statiese domein die aanbevole keuse. Ontmerk 'n tonnel om dit oor te slaan, gebruik die pyltjies om die volgorde te verander, of stel `provider = 'off'` in `devspace.toml` sodat DevSpace net plaaslik bly.

Wanneer die tonnel wegval (slaapmodus, netwerkverandering, die verskaffer se limiet), merk DevSpace dit op en koppel weer, en val indien nodig terug na die volgende tonnel.

## Koppel ChatGPT, Claude en Gemini

Kopieer die **MCP-bedieneradres** uit die venster. Dit lyk soos `https://name.ngrok-free.app/mcp/<secret>`. Voeg dit in jou KI-app as 'n afstandbeheer-MCP-bediener by. DevSpace gebruik die Streamable HTTP-vervoer en benodig geen aanmelding (OAuth) nie.

- **ChatGPT**: Settings → Apps & Connectors → Advanced → skakel Developer mode aan, dan Create → plak die adres → Authentication: none.
- **Claude** (claude.ai of die desktop-app): Settings → Connectors → Add custom connector → plak die adres.
- **Gemini**: die Gemini CLI koppel aan MCP-bedieners (`"httpUrl"` in sy `settings.json`). Die Gemini-webapp het toe dit geskryf is nie pasgemaakte koppelings gehad nie.

Kieslysnaamme in die KI-apps kan volgens weergawe en taal verskil.

DevSpace is met ChatGPT getoets. Claude en Gemini volg dieselfde MCP-standaard, maar is nog nie met DevSpace getoets nie.

## Wat die KI kan doen

Die KI maak een van jou projekvouers as 'n werkruimte oop en gebruik dan hierdie gereedskap:

| Gereedskap | Wat dit doen |
|---|---|
| `open_workspace`, `open_default_workspace` | Maak 'n projekvouer oop (en lees sy `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lees lêers, skryf hulle, verander dele daarvan. |
| `mkdir`, `move`, `ls` | Skep vouers, skuif of hernoem, lys. |
| `grep`, `glob` | Soek inhoud en lêernaam. |
| `bash`, `bash_jobs` | Voer opdragte uit (PowerShell by verstek; cmd, pwsh of bash as jy kies), ook lang opdragte op die agtergrond, wat jy uit die venster kan stop. |

## Sekuriteit

- **Die geheime pad.** Die openbare adres eindig met `/mcp/<secret>`. Versoeke deur die tonnel sonder dit kry `404`. Dit hou vreemdelinge uit wat jou tonneladres vind. Behandel die volle adres soos 'n wagwoord. As dit uitlek, klik op **Genereer nuwe** in Instellings en plak die nuwe adres in jou KI-app.
- **Volle skyftoegang is die standaard.** Met "Hele rekenaar" kan die KI enige vouer op jou skywe lees en skryf, nie net die oop projek nie. Geloofsbriefberging (SSH-sleutels, blaaierwagwoorde en soortgelyke) en DevSpace se eie instellings is altyd geblokkeer. Om toegang te beperk, kies **Gelyste vouers** of **Net projek**. Elke toegang buite die projek word in `.devspace-state\outside-access.log` aangeteken.
- **Opdragte loop as jou.** Die `bash`-gereedskap voer opdragte uit met jou Windows-rekening se regte. Koppel net KI-apps wat jy vertrou, en hou die logboek dop.
- **Slegs plaaslik.** Met `provider = 'off'` is niks van buite bereikbaar nie; die bediener luister op `127.0.0.1`.

## Opdaterings

**Instellings → Opdaterings → Soek vir opdaterings** kyk na hierdie bewaarplek se [GitHub-releases](https://github.com/snakex21/devspace-go/releases). Met "Soek wanneer DevSpace begin (hoogstens een keer per dag)" aan (die standaard) kyk dit hoogstens een keer per dag en vertel jou net; niks word sonder jou klik geïnstalleer nie.

**Laai af en installeer** laai `devspace-gui.exe`, `devspace.exe` en `SHA256SUMS` af en kontroleer albei lêers teen die somme. As 'n som nie pas nie, verander niks. Andersins sluit DevSpace, vervang sy lêers, bewaar die vorige as `.old` en begin weer. **Wat is nuut** wys die vrystellingsnotas. **Herstel die vorige weergawe** herstel die `.old`-lêers.

Jou `devspace.toml` en die `.devspace-state`-vouer word nie deur 'n opdatering geraak nie.

## Probleemoplossing

| Probleem | Wat om te doen |
|---|---|
| "Port 7676 is in use" | 'n Ander program gebruik die poort. Die venster noem dit; kies 'n ander poort in Instellings, of sluit die ander program. As dit 'n ander DevSpace is, gebruik Neem oor. |
| Die tonnel begin nie | Kyk na die logboek (Verbinding-filter). Vir ngrok: is `ngrok.exe` in `tools`, is die authtoken gestoor, is die domein reg? DevSpace probeer dan die volgende tonnel. |
| Die KI-app kan nie koppel nie | Kopieer die adres weer (dit moet met jou geheime pad eindig), kontroleer dat die toestand "Loop" is en dat die tonnel "ngrok — werk" wys. Met 'n ewekansige tonnel verander die adres by elke begin. |
| Adres het verander ná 'n herbegin | Gebruik 'n stabiele tonnel: ngrok met 'n statiese domein, of 'n permanente Cloudflare-adres. |
| Instellings het verkeerd gegaan | Instellings → Herstel → Herstel standaardinstellings. Die ou lêer bly as `devspace.toml.bak-...`. |
| DevSpace het gecrash | Dit begin homself weer en wys 'n kort verslag die volgende keer. Die volledige logboek is in `.devspace-state\logs`. |

## Bou vanaf bronkode

DevSpace 3 is in [Zig](https://ziglang.org) 0.15.2 geskryf en het geen ander afhanklikhede nie.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` voer die vasgespeldekompilator uit `tools\` uit (sien [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Die GUI- en veerkragtigheidstoetse is in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) en [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskryf die ontwerp en die toetsresultate.

Weergawes voor 3.0 is in Go geskryf. Daardie kode is in die git-geskiedenis (etiket of commit voor die oorskakeling); DevSpace 3 lees een keer die ou `.devspace\config.json` en skryf daaruit `devspace.toml`.

Sien [NOTICE.md](../NOTICE.md) vir die lisensies van ingeslote dele.
