# DevSpace

**Laat ChatGPT, Claude of een andere AI-app werken in de projecten op je eigen computer.**

DevSpace is een kleine lokale MCP-server voor Windows (met een venster) en voor Linux en macOS (een consoleprogramma, experimenteel). Je AI-app verbindt ermee via een publieke tunnel en kan vervolgens code in je lokale mappen lezen, zoeken, bewerken en uitvoeren. De bestanden blijven op je computer en er wordt niets naar een extra dienst geüpload: DevSpace opent alleen de tunnel en beantwoordt de verzoeken van de AI-app.

![DevSpace-venster, actief](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [andere talen](../README.md)

## Inhoud

- [Snelstart](#snelstart)
- [Linux en macOS (experimenteel)](#linux-en-macos-experimenteel)
- [Upgraden vanaf DevSpace 2.x](#upgraden-vanaf-devspace-2x)
- [Het venster](#het-venster)
- [Instellingen](#instellingen)
- [Tunnels en hun volgorde](#tunnels-en-hun-volgorde)
- [Verbinden met ChatGPT, Claude en Gemini](#verbinden-met-chatgpt-claude-en-gemini)
- [Wat de AI kan doen](#wat-de-ai-kan-doen)
- [Beveiliging](#beveiliging)
- [Updates](#updates)
- [Problemen oplossen](#problemen-oplossen)
- [Bouwen vanuit de broncode](#bouwen-vanuit-de-broncode)

## Snelstart

1. Download `devspace-gui.exe` via [Releases](https://github.com/snakex21/devspace-go/releases) en zet het in een eigen map, bijvoorbeeld `C:\DevSpace`. `devspace.exe` is dezelfde server zonder venster, voor een console.
2. Voor een vast publiek adres maak je een gratis account aan bij [ngrok](https://ngrok.com). Zet `ngrok.exe` in een map `tools` naast DevSpace, voer eenmalig `ngrok config add-authtoken <your token>` uit en kopieer je gratis statische domein (bijvoorbeeld `name.ngrok-free.app`) uit het ngrok-dashboard.
3. Dubbelklik op `devspace-gui.exe`. Bij de eerste start schrijft het naast zichzelf een becommentarieerd `devspace.toml` en start het de server en de tunnel.
4. Voeg in **Instellingen** je projectmappen toe en plak het ngrok-domein, klik daarna op **Opslaan** en **Opnieuw starten**.
5. Klik op **Kopiëren** naast "MCP-serveradres" en voeg dat adres toe in je AI-app (zie [Verbinden](#verbinden-met-chatgpt-claude-en-gemini)).

Er is geen installatieprogramma of opdrachtregel nodig. Alle instellingen staan in het venster en in `devspace.toml`; die blijven gelijk.

## Linux en macOS (experimenteel)

Sinds 3.1 hebben alle releases ook consolepakketten: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) en `devspace-macos-x64.tar.gz` (Intel). Het is dezelfde server met dezelfde tools en tunnels als `devspace.exe`, zonder venster: de instellingen staan in `devspace.toml`. Deze pakketten worden automatisch gebouwd en getest op GitHub, maar zijn op echte computers nog weinig gebruikt, dus meld problemen alsjeblieft.

1. Download het pakket voor je systeem en `SHA256SUMS` van [Releases](https://github.com/snakex21/devspace-go/releases), controleer het (`sha256sum -c SHA256SUMS --ignore-missing`, op macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) en pak het uit: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` en, als je uitpakprogramma de rechten is kwijtgeraakt, `chmod +x devspace`. Op macOS is het programma niet genotariseerd; als macOS weigert het te openen, voer dan `xattr -d com.apple.quarantine devspace` uit (alleen voor een bestand waarvan je de checksum hebt gecontroleerd).
3. Voer `./devspace` uit. Bij de eerste start schrijft het een becommentarieerd `devspace.toml` naar `~/.config/devspace/` op Linux (`$XDG_CONFIG_HOME/devspace` als dat is ingesteld) of naar `~/Library/Application Support/DevSpace/` op macOS, met de status in `.devspace-state` ernaast, en start het de server en de tunnel. Voor een draagbare opzet zet je een `devspace.toml` naast het programma: dan wordt die map gebruikt. `--config FILE` kiest een ander bestand.
4. Tunnelprogramma's: installeer `ngrok` of `cloudflared` (in je `PATH`) of zet ze in een map `tools` naast het programma of naast `devspace.toml`; pinggy gebruikt `ssh` (OpenSSH).
5. Pas `devspace.toml` aan (projectmappen onder `[workspaces]`, het ngrok-domein onder `[tunnel.ngrok]`), stop DevSpace met Ctrl+C en start het opnieuw. Kopieer het MCP-serveradres uit het kader in de console naar je AI-app (zie [Verbinden](#verbinden-met-chatgpt-claude-en-gemini)).

Wat er anders is dan bij Windows:

- De tool `bash` draait je inlogshell `bash -l` (of `sh` als er geen bash is); PowerShell 7 (`pwsh`) met `shell = 'powershell'`.
- Volledige toegang blokkeert ook de sleutelhangers (`~/Library/Keychains`, `~/.local/share/keyrings`), browserprofielen en de instellingenmap van DevSpace zelf. `devspace.toml` en de statusbestanden zijn alleen door jou leesbaar.
- Wanneer een opdracht wordt gestopt, wordt alles wat die startte ook gestopt, behalve programma's die bewust hun sessie verlaten (daemons, `setsid`).
- Geen automatische updates: download het nieuwe pakket en vervang het programma.
- Starten met het systeem is niet ingebouwd. Wil je dat, gebruik dan op Linux een systemd-gebruikersservice (`~/.config/systemd/user/devspace.service` met `ExecStart=/pad/naar/devspace` en `Restart=on-failure`, daarna `systemctl --user enable --now devspace`) of op macOS een LaunchAgent met `KeepAlive`.

## Upgraden vanaf DevSpace 2.x

**DevSpace 3.0.0 was alleen voor Windows.** Vanaf 3.1 hebben Linux en macOS de consolepakketten hierboven (experimenteel); daar kun je ook DevSpace 2.x blijven gebruiken.

1. Sluit DevSpace 2.x af.
2. Zet `devspace-gui.exe` (en `devspace.exe` als je de console gebruikt) in de map van je oude DevSpace, of in een nieuwe map, en dubbelklik op `devspace-gui.exe`.
3. **Plak het nieuwe adres in je AI-app.** DevSpace 2.x had geen geheim pad, dus het adres in je AI-app eindigt op `/mcp` en werkt niet meer via de tunnel. Kopieer de nieuwe **MCP-serveradres** uit het venster (die eindigt op `/mcp/<secret>`) en vervang het oude adres in de AI-app: verwijder de oude connector en voeg een nieuwe toe met dit adres.

Je instellingen worden overgenomen: bij de eerste start leest DevSpace 3 eenmalig het oude `.devspace\config.json` (mappen, poort, toegangsmodus, tunnel, ngrok-domein) en schrijft `devspace.toml`. De map `tools` (`ngrok.exe`, `cloudflared.exe`) wordt gebruikt zoals voorheen. Als je een permanent Cloudflare-adres gebruikt, wijs je dat naar de nieuwe tunnelpoort (zie [Tunnels](#tunnels-en-hun-volgorde)).

## Het venster

**Overzicht** toont:

- het **MCP-serveradres**: het publieke adres met het geheime pad. Het is verborgen tot je op **Tonen** klikt; **Kopiëren** kopieert het;
- de gebruikte **Tunnel** en de status ervan;
- het **Lokaal adres** (`http://127.0.0.1:7676/mcp`) en het instellingenbestand;
- **Starten**, **Stoppen** en **Opnieuw starten**, en **Hoe verbind ik?**;
- het **Logboek**: één regel voor elke toolaanroep die de AI doet (wat, waar, het resultaat en de tijd), plus verbindingsberichten en fouten. Filter het met Alles / Hulpmiddelen / Verbinding / Fouten, of zoek erin.

![Hoe verbind je](../docs/img/en-help.png)

Als er al een andere DevSpace draait op dezelfde poort (bijvoorbeeld de consoleversie), meldt het venster dat en biedt het **Overnemen** of **Alleen bekijken** aan.

DevSpace kan meestarten met Windows (een snelkoppeling in de map Startup) en kan in het meldingsgebied blijven. Het systeemvakpictogram toont de status, en het menu heeft Tonen, Adres kopiëren, Opnieuw starten en Afsluiten.

## Instellingen

![Instellingen](../docs/img/en-settings-dark.png)

| Sectie | Wat je instelt |
|---|---|
| Lokaal adres | Luisteradres (`127.0.0.1` = alleen deze computer, aanbevolen) en poort (standaard `7676`). |
| Mappen | Projectmappen die de AI mag openen; de eerste is de standaard. **Toegang buiten het project**: Hele computer (standaard), Opgegeven mappen of Alleen project. |
| Uiterlijk en taal | 47 talen (of de Windows-taal), Licht, Donker of Systeem thema, hoe gedetailleerd het log is. |
| Starten | De server en tunnel starten wanneer het venster opent (standaard aan); starten met Windows; het pictogram in het meldingsgebied houden. |
| Tunnel | De volgorde van de tunnels, het ngrok-domein en het pad naar `ngrok.exe`, een permanent Cloudflare-adres en zijn token, het geheime pad. |
| Updates | Controleren op updates, en of er bij het starten gecontroleerd wordt (hooguit één keer per dag). |
| Herstellen | **Standaardinstellingen herstellen**: het huidige bestand wordt bewaard als `devspace.toml.bak-<datum-tijd>`, en het geheime pad blijft staan tenzij je om een nieuwe vraagt. Elke sectie heeft ook een eigen **Standaardwaarden herstellen**-link. |

Wijzigingen worden opgeslagen met **Opslaan**. Sommige ervan (poort, tunnel) gelden pas na **Opnieuw starten**; het venster laat je weten wanneer.

## Tunnels en hun volgorde

De AI-app draait in de cloud, dus hij heeft een publiek HTTPS-adres nodig dat naar je computer leidt. DevSpace probeert de tunnels van boven naar beneden in de lijst en gebruikt de eerste die werkt:

![Volgorde van tunnels](../docs/img/en-tunnels-dark.png)

| Tunnel | Adres | Wat je nodig hebt |
|---|---|---|
| Permanent Cloudflare-adres | Je eigen hostnaam, verandert nooit | Een domein op Cloudflare en een tunneltoken uit Cloudflare Zero Trust; `cloudflared.exe` in `tools`. Stel in Cloudflare de service van de tunnel in op `http://127.0.0.1:7677` (de lokale poort + 1). |
| **ngrok (aanbevolen)** | Je gratis statische domein, verandert nooit | Een gratis ngrok-account, `ngrok.exe` in `tools`, de authtoken opgeslagen met `ngrok config add-authtoken`, en het domein in Instellingen. |
| Snelle Cloudflare-tunnel | Willekeurig, bij elke start nieuw | `cloudflared.exe` in `tools`. Geen account nodig. |
| pinggy | Willekeurig, bij elke start nieuw | `ssh.exe` (ingebouwd in Windows). Geen account nodig; gratis sessies zijn in tijd beperkt. |

Een stabiel adres is belangrijk: met een willekeurig adres moet je na elke herstart het nieuwe adres in je AI-app plakken. Daarom is ngrok met een gratis statisch domein de aanbevolen keuze. Schakel een tunnel uit door het vinkje weg te halen, gebruik de pijltjes om de volgorde te wijzigen, of zet `provider = 'off'` in `devspace.toml` om DevSpace alleen lokaal te laten draaien.

Wanneer de tunnel wegvalt (slaapstand, netwerkwijziging, limiet van de provider), merkt DevSpace dat en maakt het opnieuw verbinding, zo nodig met de volgende tunnel.

## Verbinden met ChatGPT, Claude en Gemini

Kopieer het **MCP-serveradres** uit het venster. Het ziet eruit als `https://name.ngrok-free.app/mcp/<secret>`. Voeg het toe aan je AI-app als externe MCP-server. DevSpace gebruikt het Streamable HTTP-transport en vereist geen aanmelding (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → zet Developer mode aan, dan Create → plak het adres → Authentication: none.
- **Claude** (claude.ai of de desktopapp): Settings → Connectors → Add custom connector → plak het adres.
- **Gemini**: de Gemini CLI verbindt met MCP-servers (`"httpUrl"` in zijn `settings.json`). De Gemini-webapp had op het moment van schrijven geen aangepaste connectors.

Menunamen in de AI-apps kunnen per versie en taal verschillen.

DevSpace is getest met ChatGPT. Claude en Gemini volgen dezelfde MCP-standaard, maar zijn nog niet met DevSpace getest.

## Wat de AI kan doen

De AI opent een van je projectmappen als werkruimte en gebruikt daarna deze tools:

| Tool | Wat het doet |
|---|---|
| `open_workspace`, `open_default_workspace` | Opent een projectmap (en leest de `AGENTS.md` / `CLAUDE.md` ervan). |
| `read`, `write`, `edit` | Bestanden lezen, schrijven, delen ervan wijzigen. |
| `mkdir`, `move`, `ls` | Mappen maken, verplaatsen of hernoemen, weergeven. |
| `grep`, `glob` | Zoeken in inhoud en bestandsnamen. |
| `bash`, `bash_jobs` | Opdrachten uitvoeren (standaard PowerShell; cmd, pwsh of bash als je dat kiest), ook lange op de achtergrond, die je vanuit het venster kunt stoppen. |

## Beveiliging

- **Het geheime pad.** Het publieke adres eindigt op `/mcp/<secret>`. Verzoeken via de tunnel zonder dat pad krijgen `404`. Het houdt vreemden die je tunneladres vinden buiten. Behandel het volledige adres als een wachtwoord. Als het uitlekt, klik je in Instellingen op **Nieuw genereren** en plak je het nieuwe adres in je AI-app.
- **Volledige schijftoegang is de standaard.** In de modus "Hele computer" kan de AI elke map op je schijven lezen en beschrijven, niet alleen het geopende project. Opslagplaatsen voor inloggegevens (SSH-sleutels, browserwachtwoorden en dergelijke) en de eigen instellingen van DevSpace zijn altijd geblokkeerd. Om de toegang te beperken kies je **Opgegeven mappen** of **Alleen project**. Elke toegang buiten het project wordt vastgelegd in `.devspace-state\outside-access.log`. Het betekent ook dat de AI de programma's kan wijzigen die DevSpace start (bijvoorbeeld `tools\ngrok.exe`) en opdrachten met jouw gebruikersrechten kan uitvoeren, dus gebruik dit alleen met AI-apps en chats die je vertrouwt.
- **Tunnelverkeer heeft een eigen poort.** Tunnels sturen door naar een aparte poort op `127.0.0.1` (de lokale poort + 1, standaard `7677`). Alles wat daar binnenkomt geldt als afkomstig van het internet en heeft het geheime pad nodig, wat de headers ook zeggen. De lokale poort antwoordt alleen programma's op deze computer; verzoeken van tunnelprogramma's met doorstuurheaders of met een herhaalde `Host`-header worden geweigerd of als extern behandeld. Deze poort verplaatst zich nooit zelf: als hij bezet is, start DevSpace niet en noemt het het programma dat hem gebruikt. Het venster en de console tonen de tunnelpoort.
- **De eigen geheimen van DevSpace zijn geblokkeerd.** `devspace.toml` en elke kopie ervan (bijvoorbeeld `devspace.toml.bak-...`), de map `.devspace-state` en `cloudflare-tunnel.json` kunnen niet via de bestandstools worden gelezen of gewijzigd, in elke map en in elke toegangsmodus.
- **Het geheime pad uitschakelen** vraagt om bevestiging wanneer er een tunnel is ingesteld, en het venster toont een rode waarschuwing zolang het uit staat.
- **Opdrachten draaien als jij.** De `bash`-tool voert opdrachten uit met de rechten van je Windows-account. Verbind alleen AI-apps die je vertrouwt en houd het log in de gaten.
- **Alleen lokaal.** Met `provider = 'off'` is niets van buitenaf bereikbaar; de server luistert op `127.0.0.1`.

## Updates

**Instellingen → Updates → Controleren op updates** kijkt naar de [GitHub-releases](https://github.com/snakex21/devspace-go/releases) van deze repository. Met "Controleren bij het starten van DevSpace (maximaal één keer per dag)" aan (standaard) kijkt het hooguit één keer per dag en meldt alleen; niets wordt geïnstalleerd zonder jouw klik.

**Downloaden en installeren** downloadt `devspace-gui.exe`, `devspace.exe` en `SHA256SUMS` en controleert beide bestanden aan de hand van de checksums. Als een checksum niet klopt, verandert er niets. Anders sluit DevSpace zichzelf af, vervangt zijn bestanden, bewaart de vorige als `.old` en start opnieuw. **Wat is er nieuw** toont de releasenotities. **De vorige versie herstellen** zet de `.old`-bestanden terug.

Je `devspace.toml` en de map `.devspace-state` worden door een update niet aangeraakt. Op Linux en macOS is er geen automatische update: download het nieuwe pakket via Releases.

## Problemen oplossen

| Probleem | Wat te doen |
|---|---|
| "Port 7676 is in use" | Een ander programma gebruikt de poort. Het venster noemt het; kies een andere poort in Instellingen, of sluit het andere programma af. Als het een andere DevSpace is, gebruik Overnemen. |
| De tunnel start niet | Kijk in het log (filter Verbinding). Voor ngrok: staat `ngrok.exe` in `tools`, is de authtoken opgeslagen, klopt het domein? DevSpace probeert dan de volgende tunnel. |
| De AI-app kan niet verbinden | Kopieer het adres opnieuw (het moet eindigen op je geheime pad), controleer of de status "Actief" is en of de tunnel "ngrok — actief" toont. Bij een willekeurige tunnel verandert het adres bij elke start. |
| Adres veranderd na een herstart | Gebruik een stabiele tunnel: ngrok met een statisch domein, of een permanent Cloudflare-adres. |
| Instellingen zijn in de war | Instellingen → Herstellen → Standaardinstellingen herstellen. Het oude bestand blijft bewaard als `devspace.toml.bak-...`. |
| DevSpace is gecrasht | Het start zichzelf opnieuw en toont de volgende keer een kort rapport. Het volledige log staat in `.devspace-state\logs`. |

## Bouwen vanuit de broncode

DevSpace 3 is geschreven in [Zig](https://ziglang.org) 0.15.2 en heeft geen andere afhankelijkheden.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` draait de vastgezette compiler uit `tools\` (zie [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). De GUI- en veerkrachttests staan in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) en [docs/RESILIENCE.md](../docs/RESILIENCE.md) beschrijven het ontwerp en de testresultaten.

Versies vóór 3.0 zijn geschreven in Go. Die code staat in de git-geschiedenis (de tag of commit vóór de overstap); DevSpace 3 leest het oude `.devspace\config.json` daarvan eenmalig en schrijft daaruit `devspace.toml`.

Zie [NOTICE.md](../NOTICE.md) voor de licenties van de meegeleverde onderdelen.
