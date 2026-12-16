# DevSpace

**Lad ChatGPT, Claude eller en anden AI-app arbejde i projekterne på din egen Windows-computer.**

DevSpace er en lille lokal MCP-server til Windows. Din AI-app forbinder til den via en offentlig tunnel og kan derefter læse, søge i, redigere og køre kode i dine lokale mapper. Filerne bliver på din computer, og intet bliver uploadet til en ekstra tjeneste: DevSpace åbner kun tunnelen og besvarer AI-appens forespørgsler.

![DevSpace-vindue, kørende](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [andre sprog](../README.md)

## Indhold

- [Hurtig start](#hurtig-start)
- [Vinduet](#vinduet)
- [Indstillinger](#indstillinger)
- [Tunneller og deres rækkefølge](#tunneller-og-deres-rækkefølge)
- [Forbind ChatGPT, Claude og Gemini](#forbind-chatgpt-claude-og-gemini)
- [Hvad AI'en kan](#hvad-aien-kan)
- [Sikkerhed](#sikkerhed)
- [Opdateringer](#opdateringer)
- [Fejlfinding](#fejlfinding)
- [Byg fra kildekode](#byg-fra-kildekode)

## Hurtig start

1. Download `devspace-gui.exe` fra [Releases](https://github.com/snakex21/devspace-go/releases) og læg den i sin egen mappe, for eksempel `C:\DevSpace`. `devspace.exe` er den samme server uden vindue, til en konsol.
2. For en stabil offentlig adresse skal du oprette en gratis [ngrok](https://ngrok.com)-konto. Læg `ngrok.exe` i en mappe kaldet `tools` ved siden af DevSpace, kør `ngrok config add-authtoken <dit token>` én gang, og kopiér dit gratis faste domæne (for eksempel `name.ngrok-free.app`) fra ngrok-dashboardet.
3. Dobbeltklik på `devspace-gui.exe`. Ved første start skriver den en kommenteret `devspace.toml` ved siden af sig selv og starter serveren og tunnelen.
4. Under fanen **Indstillinger** tilføjer du dine projektmapper og indsætter ngrok-domænet, og klikker derefter på **Gem** og **Genstart**.
5. Klik på **Kopiér** ved siden af "MCP-serveradresse", og tilføj den adresse i din AI-app (se [Forbindelse](#forbind-chatgpt-claude-og-gemini)).

Der kræves hverken installationsprogram eller kommandolinje. Alle indstillinger findes i vinduet og i `devspace.toml`; de er altid synkroniserede.

## Vinduet

**Oversigt** viser:

- **MCP-serveradresse**: den offentlige adresse med den hemmelige sti. Den er skjult, indtil du klikker på **Vis**; **Kopiér** kopierer den;
- den **Tunnel**, der bruges, og dens tilstand;
- **Lokal adresse** (`http://127.0.0.1:7676/mcp`) og indstillingsfilen;
- **Start**, **Stop** og **Genstart**, samt **Hvordan forbinder jeg?**;
- **Logfil**: én linje for hvert værktøjskald AI'en laver (hvad, hvor, resultatet og tidspunktet), plus forbindelsesbeskeder og fejl. Filtrér den med Alle / Værktøjer / Forbindelse / Fejl, eller søg i den.

![Sådan forbinder du](../docs/img/en-help.png)

Hvis en anden DevSpace allerede kører på samme port (for eksempel konsolversionen), siger vinduet det og tilbyder **Overtag** eller **Kun visning**.

DevSpace kan starte sammen med Windows (en genvej i din Startup-mappe) og kan blive i meddelelsesområdet. Statusikonet viser tilstanden, og dets menu indeholder Vis, Kopiér adresse, Genstart og Afslut.

## Indstillinger

![Indstillinger](../docs/img/en-settings-dark.png)

| Afsnit | Hvad du indstiller |
|---|---|
| Lokal adresse | Lytteadresse (`127.0.0.1` = kun denne computer, anbefalet) og port (standard `7676`). |
| Mapper | Projektmapper, som AI'en må åbne; den første er standard. **Adgang uden for projektet**: Hele computeren (standard), Angivne mapper eller Kun projekt. |
| Udseende og sprog | 48 sprog (eller Windows-sproget), temaet Lys, Mørk eller System, hvor detaljeret loggen er. |
| Start | Start serveren og tunnelen, når vinduet åbnes (standard til); start med Windows; behold ikonet i meddelelsesområdet. |
| Tunnel | Tunnelrækkefølgen, ngrok-domænet og stien til `ngrok.exe`, en permanent Cloudflare-adresse og dens token, den hemmelige sti. |
| Opdateringer | Søg efter opdateringer, og om der skal tjekkes ved start (højst én gang om dagen). |
| Gendan | **Gendan standardindstillinger**: den nuværende fil gemmes som `devspace.toml.bak-<dato-tid>`; den hemmelige sti bliver, medmindre du beder om en ny. Hvert afsnit har også sit eget link **Gendan standarder**. |

Ændringer gemmes med **Gem**. Nogle af dem (port, tunnel) træder først i kraft efter **Genstart**; vinduet fortæller dig det.

## Tunneller og deres rækkefølge

AI-appen kører i skyen, så den har brug for en offentlig HTTPS-adresse, der fører til din computer. DevSpace prøver tunnellerne fra toppen af listen og bruger den første, der virker:

![Tunnelrækkefølge](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Hvad den kræver |
|---|---|---|
| Permanent Cloudflare-adresse | Dit eget værtsnavn, ændrer sig aldrig | Et domæne hos Cloudflare og et tunneltoken fra Cloudflare Zero Trust; `cloudflared.exe` i `tools`. |
| **ngrok (anbefalet)** | Dit gratis faste domæne, ændrer sig aldrig | En gratis ngrok-konto, `ngrok.exe` i `tools`, authtokenet gemt med `ngrok config add-authtoken`, og domænet i Indstillinger. |
| Hurtig Cloudflare-tunnel | Tilfældig, ny ved hver start | `cloudflared.exe` i `tools`. Ingen konto. |
| pinggy | Tilfældig, ny ved hver start | `ssh.exe` (indbygget i Windows). Ingen konto; gratis sessioner er tidsbegrænsede. |

En stabil adresse er vigtig: med en tilfældig adresse skal du indsætte den nye adresse i din AI-app efter hver genstart. Derfor er ngrok med et gratis fast domæne det anbefalede valg. Fjern markeringen ved en tunnel for at springe den over, brug pilene til at ændre rækkefølgen, eller sæt `provider = 'off'` i `devspace.toml`, så DevSpace kun er lokal.

Når tunnelen falder ud (dvale, netværksskift, udbyderens grænse), opdager DevSpace det og forbinder igen, med skift til næste tunnel om nødvendigt.

## Forbind ChatGPT, Claude og Gemini

Kopiér **MCP-serveradresse** fra vinduet. Den ser sådan ud: `https://name.ngrok-free.app/mcp/<secret>`. Tilføj den i din AI-app som en fjern MCP-server. DevSpace bruger Streamable HTTP-transporten og kræver ingen login (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → slå Developer mode til, derefter Create → indsæt adressen → Authentication: none.
- **Claude** (claude.ai eller desktop-appen): Settings → Connectors → Add custom connector → indsæt adressen.
- **Gemini**: Gemini CLI forbinder til MCP-servere (`"httpUrl"` i dens `settings.json`). Gemini-webappen havde ingen brugerdefinerede connectors, da dette blev skrevet.

Menunavnene i AI-apperne kan variere efter version og sprog.

DevSpace er testet med ChatGPT. Claude og Gemini følger den samme MCP-standard, men er endnu ikke testet med DevSpace.

## Hvad AI'en kan

AI'en åbner en af dine projektmapper som arbejdsområde og bruger derefter disse værktøjer:

| Værktøj | Hvad det gør |
|---|---|
| `open_workspace`, `open_default_workspace` | Åbner en projektmappe (og læser dens `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Læser filer, skriver dem, ændrer dele af dem. |
| `mkdir`, `move`, `ls` | Opretter mapper, flytter eller omdøber, lister indhold. |
| `grep`, `glob` | Søger i indhold og filnavne. |
| `bash`, `bash_jobs` | Kører kommandoer (PowerShell som standard; cmd, pwsh eller bash, hvis du vælger det), også lange i baggrunden, som du kan stoppe fra vinduet. |

## Sikkerhed

- **Den hemmelige sti.** Den offentlige adresse ender med `/mcp/<secret>`. Forespørgsler gennem tunnelen uden den får `404`. Det holder fremmede væk, der finder din tunneladresse. Behandl hele adressen som en adgangskode. Hvis den lækker, skal du klikke på **Generer ny** i Indstillinger og indsætte den nye adresse i din AI-app.
- **Fuld diskadgang er standard.** Med "Hele computeren" kan AI'en læse og skrive i enhver mappe på dine drev, ikke kun det åbne projekt. Lagre af legitimationsoplysninger (SSH-nøgler, browseradgangskoder og lignende) og DevSpaces egne indstillinger er altid blokeret. For at begrænse adgangen skal du vælge **Angivne mapper** eller **Kun projekt**. Hver adgang uden for projektet logges i `.devspace-state\outside-access.log`.
- **Kommandoer kører som dig.** Værktøjet `bash` kører kommandoer med rettighederne på din Windows-konto. Forbind kun AI-apps, du stoler på, og hold øje med loggen.
- **Kun lokalt.** Med `provider = 'off'` kan intet nås udefra; serveren lytter på `127.0.0.1`.

## Opdateringer

**Indstillinger → Opdateringer → Søg efter opdateringer** tjekker dette repositories [GitHub-releases](https://github.com/snakex21/devspace-go/releases). Med "Søg, når DevSpace starter (højst én gang om dagen)" slået til (standard) tjekker den højst én gang om dagen og siger kun til; intet installeres uden dit klik.

**Download og installer** downloader `devspace-gui.exe`, `devspace.exe` og `SHA256SUMS` og kontrollerer begge filer mod checksummerne. Hvis en checksum ikke passer, ændres intet. Ellers lukker DevSpace, erstatter sine filer, gemmer de tidligere som `.old` og starter igen. **Hvad er nyt** viser udgivelsesnoterne. **Gendan den forrige version** henter `.old`-filerne tilbage.

Din `devspace.toml` og mappen `.devspace-state` berøres ikke af en opdatering.

## Fejlfinding

| Problem | Hvad du gør |
|---|---|
| "Port 7676 is in use" | Et andet program bruger porten. Vinduet nævner det; vælg en anden port i Indstillinger, eller luk det andet program. Hvis det er en anden DevSpace, så brug Overtag. |
| Tunnelen starter ikke | Tjek loggen (filteret Forbindelse). For ngrok: ligger `ngrok.exe` i `tools`, er authtokenet gemt, er domænet rigtigt? DevSpace prøver så den næste tunnel. |
| AI-appen kan ikke forbinde | Kopiér adressen igen (den skal ende med din hemmelige sti), kontrollér at tilstanden er "Kører", og at tunnelen viser "ngrok — virker". Med en tilfældig tunnel ændrer adressen sig ved hver start. |
| Adressen ændrede sig efter en genstart | Brug en stabil tunnel: ngrok med et fast domæne eller en permanent Cloudflare-adresse. |
| Indstillingerne gik galt | Indstillinger → Gendan → Gendan standardindstillinger. Den gamle fil bliver liggende som `devspace.toml.bak-...`. |
| DevSpace gik ned | Den starter selv igen og viser en kort rapport næste gang. Den fulde log ligger i `.devspace-state\logs`. |

## Byg fra kildekode

DevSpace 3 er skrevet i [Zig](https://ziglang.org) 0.15.2 og har ingen andre afhængigheder.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` kører den fastlåste compiler fra `tools\` (se [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- og robusthedstestene ligger i `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) og [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskriver design og testresultater.

Versioner før 3.0 var skrevet i Go. Den kode findes i git-historikken (et tag eller en commit før skiftet); DevSpace 3 læser den gamle `.devspace\config.json` én gang og skriver `devspace.toml` ud fra den.

Se [NOTICE.md](../NOTICE.md) for licenserne til de medfølgende dele.
