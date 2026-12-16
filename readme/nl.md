# DevSpace

[English](../README.md) · [Polski](pl.md) · [andere talen](../README.md)

**Laat ChatGPT, Claude of een andere AI-app werken in de projecten op je eigen Windows-computer.**

DevSpace is een kleine lokale MCP-server voor Windows. Je AI-app verbindt ermee via een publieke tunnel en kan daarna code in je lokale mappen lezen, zoeken, bewerken en uitvoeren. De bestanden blijven op je computer en er wordt niets naar een extra dienst geüpload: DevSpace opent alleen de tunnel en beantwoordt de verzoeken van de AI-app.

![DevSpace-venster, actief](../docs/img/en-overview-dark.png)

## Inhoud

- [Snelle start](#snelle-start)
- [Het venster](#het-venster)
- [Instellingen](#instellingen)
- [Tunnels en hun volgorde](#tunnels-en-hun-volgorde)
- [ChatGPT, Claude en Gemini verbinden](#chatgpt-claude-en-gemini-verbinden)
- [Wat de AI kan doen](#wat-de-ai-kan-doen)
- [Beveiliging](#beveiliging)
- [Updates](#updates)
- [Problemen oplossen](#problemen-oplossen)
- [Bouwen vanuit de broncode](#bouwen-vanuit-de-broncode)

## Snelle start

1. Download `devspace-gui.exe` van [Releases](https://github.com/snakex21/devspace-go/releases) en zet het in een eigen map, bijvoorbeeld `C:\DevSpace`. `devspace.exe` is dezelfde server zonder venster, voor een console.
2. Voor een vast publiek adres maak je een gratis [ngrok](https://ngrok.com)-account aan. Zet `ngrok.exe` in een map `tools` naast DevSpace, voer eenmalig `ngrok config add-authtoken <your token>` uit en kopieer je gratis statische domein (bijvoorbeeld `name.ngrok-free.app`) uit het ngrok-dashboard.
3. Dubbelklik op `devspace-gui.exe`. Bij de eerste start schrijft het ernaast een `devspace.toml` met commentaar en start het de server en de tunnel.
4. Voeg in **Instellingen** je projectmappen toe en plak het ngrok-domein, en klik daarna op **Opslaan** en **Opnieuw starten**.
5. Klik op **Kopiëren** naast "MCP-serveradres" en voeg dat adres toe in je AI-app (zie [Verbinden](#chatgpt-claude-en-gemini-verbinden)).

Er is geen installatieprogramma en geen opdrachtregel nodig. Alle instellingen staan in het venster en in `devspace.toml`; beide blijven gesynchroniseerd.

## Het venster

**Overzicht** toont:

- het **MCP-serveradres**: het publieke adres met het geheime pad. Het is verborgen tot je op **Tonen** klikt; **Kopiëren** kopieert het;
- de gebruikte **Tunnel** en de status ervan;
- de **Lokaal adres** (`http://127.0.0.1:7676/mcp`) en het instellingenbestand;
- **Starten**, **Stoppen** en **Opnieuw starten**, en **Hoe verbind ik?**;
- het **Logboek**: één regel voor elke toolaanroep die de AI doet (wat, waar, het resultaat en de tijd), plus verbindingsberichten en fouten. Filter het met Alles / Hulpmiddelen / Verbinding / Fouten, of zoek erin.

![Hoe te verbinden](../docs/img/en-help.png)

Als er al een andere DevSpace op dezelfde poort draait (bijvoorbeeld de consoleversie), meldt het venster dat en biedt het **Overnemen** of **Alleen bekijken** aan.

DevSpace kan meestarten met Windows (een snelkoppeling in je map Opstarten) en kan in het systeemvak blijven. Het pictogram in het systeemvak toont de status, en het menu heeft Tonen, Adres kopiëren, Opnieuw starten en Afsluiten.

## Instellingen

![Instellingen](../docs/img/en-settings-dark.png)

| Sectie | Wat je instelt |
|---|---|
| Lokaal adres | Luisteradres (`127.0.0.1` = alleen deze computer, aanbevolen) en poort (standaard `7676`). |
| Mappen | Projectmappen die de AI mag openen; de eerste is de standaard. **Toegang buiten het project**: Hele computer (standaard), Opgegeven mappen of Alleen project. |
| Uiterlijk en taal | 48 talen (of de Windows-taal), Licht, Donker of Systeem thema, hoe gedetailleerd het log is. |
| Starten | De server en tunnel starten wanneer het venster opent (standaard aan); starten met Windows; het pictogram in het systeemvak houden. |
| Tunnel | De volgorde van de tunnels, het ngrok-domein en het pad naar `ngrok.exe`, een permanent Cloudflare-adres en het token ervan, het geheime pad. |
| Updates | Controleren op updates, en of er bij het starten gecontroleerd wordt (hooguit één keer per dag). |
| Herstellen | **Standaardinstellingen herstellen**: het huidige bestand wordt bewaard als `devspace.toml.bak-<date-time>`, en het geheime pad blijft behouden tenzij je om een nieuw pad vraagt. Elke sectie heeft ook een eigen link **Standaardwaarden herstellen**. |

Wijzigingen worden opgeslagen met **Opslaan**. Sommige ervan (poort, tunnel) gelden na **Opnieuw starten**; het venster laat je weten wanneer.

## Tunnels en hun volgorde

De AI-app draait in de cloud, dus heeft die een publiek HTTPS-adres nodig dat naar je computer leidt. DevSpace probeert de tunnels van boven naar beneden in de lijst en gebruikt de eerste die werkt:

![Volgorde van de tunnels](../docs/img/en-tunnels-dark.png)

| Tunnel | Adres | Wat er nodig is |
|---|---|---|
| Permanent Cloudflare-adres | Je eigen hostnaam, verandert nooit | Een domein op Cloudflare en een tunneltoken van Cloudflare Zero Trust; `cloudflared.exe` in `tools`. |
| **ngrok (aanbevolen)** | Je gratis statische domein, verandert nooit | Een gratis ngrok-account, `ngrok.exe` in `tools`, de authtoken opgeslagen met `ngrok config add-authtoken`, en het domein in Instellingen. |
| Snelle Cloudflare-tunnel | Willekeurig, bij elke start nieuw | `cloudflared.exe` in `tools`. Geen account. |
| pinggy | Willekeurig, bij elke start nieuw | `ssh.exe` (ingebouwd in Windows). Geen account; gratis sessies zijn in tijd beperkt. |

Een stabiel adres is belangrijk: met een willekeurig adres moet je na elke herstart het nieuwe adres in je AI-app plakken. Daarom is ngrok met een gratis statisch domein de aanbevolen keuze. Haal het vinkje weg om een tunnel over te slaan, gebruik de pijlen om de volgorde te wijzigen, of zet `provider = 'off'` in `devspace.toml` om DevSpace alleen lokaal te houden.

Wanneer de tunnel wegvalt (slaapstand, netwerkwijziging, limiet van de aanbieder), merkt DevSpace dat op en maakt het opnieuw verbinding, indien nodig met de volgende tunnel.

## ChatGPT, Claude en Gemini verbinden

Kopieer het **MCP-serveradres** uit het venster. Het ziet eruit als `https://name.ngrok-free.app/mcp/<secret>`. Voeg het toe aan je AI-app als externe MCP-server. DevSpace gebruikt het Streamable HTTP-transport en vereist geen inloggen (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → schakel Developer mode in, dan Create → plak het adres → Authentication: none.
- **Claude** (claude.ai of de desktopapp): Settings → Connectors → Add custom connector → plak het adres.
- **Gemini**: de Gemini CLI verbindt met MCP-servers (`"httpUrl"` in het bestand `settings.json`). De Gemini-webapp had op het moment van schrijven geen aangepaste connectors.

Menunamen in de AI-apps kunnen verschillen per versie en taal.

DevSpace is getest met ChatGPT. Claude en Gemini volgen dezelfde MCP-standaard, maar zijn nog niet getest met DevSpace.

## Wat de AI kan doen

De AI opent een van je projectmappen als werkruimte en gebruikt daarna deze tools:

| Tool | Wat het doet |
|---|---|
| `open_workspace`, `open_default_workspace` | Een projectmap openen (en de `AGENTS.md` / `CLAUDE.md` ervan lezen). |
| `read`, `write`, `edit` | Bestanden lezen, schrijven, delen ervan wijzigen. |
| `mkdir`, `move`, `ls` | Mappen maken, verplaatsen of hernoemen, weergeven. |
| `grep`, `glob` | Zoeken in inhoud en bestandsnamen. |
| `bash`, `bash_jobs` | Opdrachten uitvoeren (standaard PowerShell; cmd, pwsh of bash als je dat kiest), ook lange op de achtergrond, die je vanuit het venster kunt stoppen. |

## Beveiliging

- **Het geheime pad.** Het publieke adres eindigt op `/mcp/<secret>`. Verzoeken via de tunnel zonder dat pad krijgen een `404`. Het houdt vreemden die je tunneladres vinden buiten de deur. Behandel het volledige adres als een wachtwoord. Als het uitlekt, klik je op **Nieuw genereren** in Instellingen en plak je het nieuwe adres in je AI-app.
- **Toegang tot de hele schijf is standaard.** Met "Hele computer" kan de AI elke map op je schijven lezen en beschrijven, niet alleen het geopende project. Opslagplaatsen van inloggegevens (SSH-sleutels, browserwachtwoorden en dergelijke) en de eigen instellingen van DevSpace worden altijd geblokkeerd. Om de toegang te beperken, kies je **Opgegeven mappen** of **Alleen project**. Elke toegang buiten het project wordt vastgelegd in `.devspace-state\outside-access.log`.
- **Opdrachten draaien als jij.** De `bash`-tool voert opdrachten uit met de rechten van je Windows-account. Verbind alleen AI-apps die je vertrouwt en houd het log in de gaten.
- **Alleen lokaal.** Met `provider = 'off'` is er niets van buitenaf bereikbaar; de server luistert op `127.0.0.1`.

## Updates

**Instellingen → Updates → Controleren op updates** kijkt naar de [GitHub-releases](https://github.com/snakex21/devspace-go/releases) van deze repository. Met "Controleren bij het starten van DevSpace (maximaal één keer per dag)" aan (standaard) kijkt het hooguit één keer per dag en meldt het alleen; er wordt niets geïnstalleerd zonder jouw klik.

**Downloaden en installeren** downloadt `devspace-gui.exe`, `devspace.exe` en `SHA256SUMS`, en controleert beide bestanden tegen de checksums. Als een checksum niet klopt, verandert er niets. Anders sluit DevSpace af, vervangt het zijn bestanden, bewaart de vorige als `.old` en start het opnieuw. **Wat is er nieuw** toont de releasenotities. **De vorige versie herstellen** zet de `.old`-bestanden terug.

Je `devspace.toml` en de map `.devspace-state` worden door een update niet aangeraakt.

## Problemen oplossen

| Probleem | Wat te doen |
|---|---|
| "Port 7676 is in use" | Een ander programma gebruikt de poort. Het venster noemt het; kies een andere poort in Instellingen, of sluit het andere programma. Als het een andere DevSpace is, gebruik dan Overnemen. |
| De tunnel start niet | Controleer het log (filter Verbinding). Voor ngrok: staat `ngrok.exe` in `tools`, is de authtoken opgeslagen, klopt het domein? DevSpace probeert dan de volgende tunnel. |
| De AI-app kan niet verbinden | Kopieer het adres opnieuw (het moet eindigen op je geheime pad), controleer of de status "Actief" is en of de tunnel "ngrok — actief" toont. Met een willekeurige tunnel verandert het adres bij elke start. |
| Adres veranderd na een herstart | Gebruik een stabiele tunnel: ngrok met een statisch domein, of een permanent Cloudflare-adres. |
| Instellingen zijn fout gegaan | Instellingen → Herstellen → Standaardinstellingen herstellen. Het oude bestand blijft bewaard als `devspace.toml.bak-...`. |
| DevSpace is gecrasht | Het start zichzelf opnieuw en toont de volgende keer een kort rapport. Het volledige log staat in `.devspace-state\logs`. |

## Bouwen vanuit de broncode

DevSpace 3 is geschreven in [Zig](https://ziglang.org) 0.15.2 en heeft geen andere afhankelijkheden.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` draait de vastgezette compiler uit `tools\` (zie [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). De GUI- en veerkrachttests staan in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) en [docs/RESILIENCE.md](../docs/RESILIENCE.md) beschrijven het ontwerp en de testresultaten.

Versies vóór 3.0 zijn in Go geschreven. Die code staat in de git-geschiedenis (tag of commit vóór de overstap); DevSpace 3 leest eenmalig het oude `.devspace\config.json` en schrijft daaruit `devspace.toml`.

Zie [NOTICE.md](../NOTICE.md) voor de licenties van de meegeleverde onderdelen.
