# DevSpace

**Lad ChatGPT, Claude eller en anden AI-app arbejde i projekterne på din egen computer.**

DevSpace er en lille lokal MCP-server til Windows (med vindue) og til Linux og macOS (et konsolprogram, eksperimentelt). Din AI-app forbinder til den gennem en offentlig tunnel og kan derefter læse, søge, redigere og køre kode i dine lokale mapper. Filerne bliver på din computer, og intet uploades til en ekstra tjeneste: DevSpace åbner kun tunnelen og besvarer AI-appens forespørgsler.

![DevSpace-vindue, kører](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Andre sprog](../README.md)

## Indhold

- [Hurtig start](#hurtig-start)
- [Linux og macOS (eksperimentel)](#linux-og-macos-eksperimentel)
- [Opgradering fra DevSpace 2.x](#opgradering-fra-devspace-2x)
- [Vinduet](#vinduet)
- [Indstillinger](#indstillinger)
- [Tunneller og deres rækkefølge](#tunneller-og-deres-rækkefølge)
- [Tilslutning af ChatGPT, Claude og Gemini](#tilslutning-af-chatgpt-claude-og-gemini)
- [Hvad AI'en kan](#hvad-aien-kan)
- [Sikkerhed](#sikkerhed)
- [Opdateringer](#opdateringer)
- [Fejlfinding](#fejlfinding)
- [Bygning fra kildekode](#bygning-fra-kildekode)

## Hurtig start

1. Download `devspace-gui.exe` fra [Releases](https://github.com/snakex21/devspace-go/releases) og læg den i sin egen mappe, for eksempel `C:\DevSpace`. `devspace.exe` er den samme server uden vindue, til en konsol.
2. For en stabil offentlig adresse skal du oprette en gratis konto hos [ngrok](https://ngrok.com). Læg `ngrok.exe` i en mappe kaldet `tools` ved siden af DevSpace, kør `ngrok config add-authtoken <your token>` én gang, og kopiér dit gratis statiske domæne (for eksempel `name.ngrok-free.app`) fra ngrok-dashboardet.
3. Dobbeltklik på `devspace-gui.exe`. Ved første start skriver den en kommenteret `devspace.toml` ved siden af sig selv og starter serveren og tunnelen.
4. Under **Indstillinger** tilføjer du dine projektmapper og indsætter ngrok-domænet, og klikker derefter på **Gem** og **Genstart**.
5. Klik på **Kopiér** ved siden af "MCP-serveradresse", og tilføj adressen i din AI-app (se [Tilslutning](#tilslutning-af-chatgpt-claude-og-gemini)).

Der er ikke brug for et installationsprogram eller en kommandolinje. Alle indstillinger findes i vinduet og i `devspace.toml`; begge holdes synkroniseret.

## Linux og macOS (eksperimentel)

Fra 3.1 har hver udgivelse også konsolpakker: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) og `devspace-macos-x64.tar.gz` (Intel). Det er den samme server med de samme værktøjer og tunneller som `devspace.exe`, bare uden vindue: indstillingerne findes i `devspace.toml`. Pakkerne bygges og testes automatisk på GitHub, men er endnu kun blevet brugt lidt på rigtige computere, så meld gerne problemer.

1. Download pakken til dit system og `SHA256SUMS` fra [Releases](https://github.com/snakex21/devspace-go/releases), kontrollér dem (`sha256sum -c SHA256SUMS --ignore-missing`, på macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) og pak dem ud: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` og, hvis dit udpakningsprogram har mistet filrettighederne, `chmod +x devspace`. På macOS er programmet ikke notariseret; hvis macOS nægter at åbne det, kør `xattr -d com.apple.quarantine devspace` (kun for en fil, hvis checksum du har kontrolleret).
3. Kør `./devspace`. Ved første start skriver det en kommenteret `devspace.toml` til `~/.config/devspace/` på Linux (`$XDG_CONFIG_HOME/devspace`, hvis sat) eller `~/Library/Application Support/DevSpace/` på macOS, med dets tilstand i `.devspace-state` ved siden af, og starter serveren og tunnelen. Til en bærbar opsætning lægges en `devspace.toml` ved siden af programmet: så bruges den mappe. `--config FILE` vælger en anden fil.
4. Tunnelprogrammer: installer `ngrok` eller `cloudflared` (i din `PATH`) eller læg dem i en mappe `tools` ved siden af programmet eller ved siden af `devspace.toml`; pinggy bruger `ssh` (OpenSSH).
5. Redigér `devspace.toml` (projektmapper under `[workspaces]`, ngrok-domænet under `[tunnel.ngrok]`), stop derefter DevSpace med Ctrl+C og start det igen. Kopiér MCP-serveradressen fra boksen i konsollen ind i din AI-app (se [Tilslutning](#tilslutning-af-chatgpt-claude-og-gemini)).

Hvad er anderledes end Windows:

- Værktøjet `bash` kører din login-shell `bash -l` (eller `sh`, hvis der ikke er bash); PowerShell 7 (`pwsh`) med `shell = 'powershell'`.
- Fuld adgang blokerer også nøglering og nøglebundter (`~/Library/Keychains`, `~/.local/share/keyrings`), browserprofiler og DevSpaces egen indstillingsmappe. `devspace.toml` og tilstandsfilerne kan kun læses af dig.
- Når en kommando stoppes, stoppes alt, den har startet, undtagen programmer, der med vilje forlader dens session (dæmoner, `setsid`).
- Ingen automatiske opdateringer: download den nye pakke og erstat programmet.
- Start sammen med systemet er ikke indbygget. Hvis du vil have det, så brug en systemd-brugertjeneste på Linux (`~/.config/systemd/user/devspace.service` med `ExecStart=/path/to/devspace` og `Restart=on-failure`, derefter `systemctl --user enable --now devspace`) eller en LaunchAgent med `KeepAlive` på macOS.

## Opgradering fra DevSpace 2.x

**DevSpace 3.0.0 var kun til Windows.** Fra 3.1 har Linux og macOS konsolpakkerne ovenfor (eksperimentelt); du kan også blive ved med at bruge DevSpace 2.x dér.

1. Luk DevSpace 2.x.
2. Læg `devspace-gui.exe` (og `devspace.exe`, hvis du bruger konsollen) i mappen til din gamle DevSpace, eller i en ny mappe, og dobbeltklik på `devspace-gui.exe`.
3. **Indsæt den nye adresse i din AI-app.** DevSpace 2.x havde ingen hemmelig sti, så adressen i din AI-app ender på `/mcp` og virker ikke længere gennem tunnelen. Kopiér den nye **MCP-serveradresse** fra vinduet (den ender på `/mcp/<secret>`), og erstat den gamle adresse i din AI-app: fjern den gamle connector og tilføj en ny med denne adresse.

Dine indstillinger følger med: ved første start læser DevSpace 3 den gamle `.devspace\config.json` én gang (mapper, port, adgangstilstand, tunnel, ngrok-domæne) og skriver `devspace.toml`. Mappen `tools` (`ngrok.exe`, `cloudflared.exe`) bruges som før. Hvis du bruger en permanent Cloudflare-adresse, skal du pege den på den nye tunnelport (se [Tunneller](#tunneller-og-deres-rækkefølge)).

## Vinduet

**Oversigt** viser:

- **MCP-serveradresse**: den offentlige adresse med den hemmelige sti. Den er skjult, indtil du klikker på **Vis**; **Kopiér** kopierer den;
- den **Tunnel**, der bruges, og dens tilstand;
- **Lokal adresse** (`http://127.0.0.1:7676/mcp`) og indstillingsfilen;
- **Start**, **Stop** og **Genstart**, og **Hvordan forbinder jeg?**;
- **Logfil**: én linje for hvert værktøjskald AI'en foretager (hvad, hvor, resultatet og tidspunktet), samt forbindelsesbeskeder og fejl. Filtrér det med Alle / Værktøjer / Forbindelse / Fejl, eller søg i det.

![Sådan forbinder du](../docs/img/en-help.png)

Hvis en anden DevSpace allerede kører på samme port (for eksempel konsolversionen), siger vinduet det og tilbyder **Overtag** eller **Kun visning**.

DevSpace kan starte sammen med Windows (en genvej i din Startup-mappe) og kan blive i meddelelsesområdet. Statusikonet i bakken viser tilstanden, og dets menu har Vis, Kopiér adresse, Genstart og Afslut.

## Indstillinger

![Indstillinger](../docs/img/en-settings-dark.png)

| Afsnit | Hvad du indstiller |
|---|---|
| Lokal adresse | Lytteadresse (`127.0.0.1` = kun denne computer, anbefales) og port (standard `7676`). |
| Mapper | Projektmapper, som AI'en må åbne; den første er standard. **Adgang uden for projektet**: Hele computeren (standard), Angivne mapper eller Kun projekt. |
| Udseende og sprog | 47 sprog (eller Windows-sproget), temaet Lys, Mørk eller System, og hvor detaljeret loggen er. |
| Start | Start serveren og tunnelen, når vinduet åbnes (standard til); start med Windows; behold ikonet i meddelelsesområdet. |
| Tunnel | Tunnelrækkefølgen, ngrok-domænet og stien til `ngrok.exe`, en permanent Cloudflare-adresse og dens token, den hemmelige sti. |
| Opdateringer | Søg efter opdateringer, og om der skal kontrolleres ved start (højst én gang om dagen). |
| Gendan | **Gendan standardindstillinger**: den aktuelle fil gemmes som `devspace.toml.bak-<date-time>`, og den hemmelige sti bevares, medmindre du beder om en ny. Hvert afsnit har også sit eget **Gendan standarder**-link. |

Ændringer gemmes med **Gem**. Nogle af dem (port, tunnel) træder i kraft efter **Genstart**; vinduet fortæller dig, hvornår.

## Tunneller og deres rækkefølge

AI-appen kører i skyen, så den har brug for en offentlig HTTPS-adresse, der fører til din computer. DevSpace prøver tunnellerne fra toppen af listen og bruger den første, der virker:

![Tunnelrækkefølge](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Hvad den kræver |
|---|---|---|
| Permanent Cloudflare-adresse | Dit eget værtsnavn, ændres aldrig | Et domæne hos Cloudflare og en tunneltoken fra Cloudflare Zero Trust; `cloudflared.exe` i `tools`. Sæt tunnelens tjeneste til `http://127.0.0.1:7677` i Cloudflare (den lokale port + 1). |
| **ngrok (anbefalet)** | Dit gratis statiske domæne, ændres aldrig | En gratis ngrok-konto, `ngrok.exe` i `tools`, authtoken gemt med `ngrok config add-authtoken`, og domænet under **Indstillinger**. |
| Hurtig Cloudflare-tunnel | Tilfældig, ny ved hver start | `cloudflared.exe` i `tools`. Ingen konto. |
| pinggy | Tilfældig, ny ved hver start | `ssh.exe` (indbygget i Windows). Ingen konto; gratis sessioner er tidsbegrænsede. |

En stabil adresse er vigtig: med en tilfældig adresse skal du indsætte den nye adresse i din AI-app efter hver genstart. Derfor er ngrok med et gratis statisk domæne det anbefalede valg. Fjern markeringen ved en tunnel for at springe den over, brug pilene til at ændre rækkefølgen, eller sæt `provider = 'off'` i `devspace.toml` for kun at holde DevSpace lokal.

Når tunnelen forsvinder (dvale, netværksskift, udbyderens grænse), opdager DevSpace det og forbinder igen, og falder tilbage til næste tunnel, hvis det er nødvendigt.

## Tilslutning af ChatGPT, Claude og Gemini

Kopiér **MCP-serveradresse** fra vinduet. Den ser sådan ud: `https://name.ngrok-free.app/mcp/<secret>`. Tilføj den i din AI-app som en fjern MCP-server. DevSpace bruger Streamable HTTP-transporten og kræver ingen login (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → slå Developer mode til, derefter Create → indsæt adressen → Authentication: none.
- **Claude** (claude.ai eller desktop-appen): Settings → Connectors → Add custom connector → indsæt adressen.
- **Gemini**: Gemini CLI forbinder til MCP-servere (`"httpUrl"` i dens `settings.json`). Gemini-webappen havde ingen brugerdefinerede connectors, da dette blev skrevet.

Menunavne i AI-apperne kan variere efter version og sprog.

DevSpace er testet med ChatGPT. Claude og Gemini følger den samme MCP-standard, men er endnu ikke testet med DevSpace.

## Hvad AI'en kan

AI'en åbner en af dine projektmapper som arbejdsområde og bruger derefter disse værktøjer:

| Værktøj | Hvad det gør |
|---|---|
| `open_workspace`, `open_default_workspace` | Åbner en projektmappe (og læser dens `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Læser filer, skriver dem, ændrer dele af dem. |
| `mkdir`, `move`, `ls` | Opretter mapper, flytter eller omdøber, lister indhold. |
| `grep`, `glob` | Søger i indhold og filnavne. |
| `bash`, `bash_jobs` | Kører kommandoer (PowerShell som standard; cmd, pwsh eller bash, hvis du vælger det), også lange kommandoer i baggrunden, som du kan stoppe fra vinduet. |

## Sikkerhed

- **Den hemmelige sti.** Den offentlige adresse ender på `/mcp/<secret>`. Forespørgsler gennem tunnelen uden den får `404`. Det holder fremmede, der finder din tunneladresse, ude. Behandl hele adressen som en adgangskode. Hvis den lækker, skal du klikke på **Generer ny** i Indstillinger og indsætte den nye adresse i din AI-app.
- **Fuld diskadgang er standard.** Med "Hele computeren" kan AI'en læse og skrive i alle mapper på dine drev, ikke kun det åbne projekt. Credential-lagre (SSH-nøgler, browseradgangskoder og lignende) og DevSpaces egne indstillinger er altid blokeret. For at begrænse adgangen skal du vælge **Angivne mapper** eller **Kun projekt**. Enhver adgang uden for projektet registreres i `.devspace-state\outside-access.log`. Det betyder også, at AI'en kan ændre de programmer, DevSpace starter (for eksempel `tools\ngrok.exe`), og køre kommandoer med dine brugerrettigheder, så brug det kun med AI-apps og chats, du stoler på.
- **Tunneltrafik har sin egen port.** Tunneller videresender til en særskilt port på `127.0.0.1` (den lokale port + 1, `7677` som standard). Alt, der ankommer ddér, regnes som kommende fra internettet og kræver den hemmelige sti, uanset hvilke headers det har. Den lokale port svarer kun programmer på denne computer; forespørgsler fra tunnelprogrammer, med videresendelses-headers eller med en gentagen `Host`-header, afvises eller behandles som eksterne. Denne port flytter sig aldrig af sig selv: Hvis den er optaget, starter DevSpace ikke, og den nævner det program, der bruger den. Vinduet og konsollen viser tunnelporten.
- **DevSpaces egne hemmeligheder er blokeret.** `devspace.toml` og enhver kopi af den (for eksempel `devspace.toml.bak-...`), mappen `.devspace-state` og `cloudflare-tunnel.json` kan ikke læses eller ændres via filværktøjerne, i enhver mappe og i enhver adgangstilstand.
- **Hvis du slår den hemmelige sti fra**, når en tunnel er sat op, skal du bekræfte det, og vinduet viser en rød advarsel, så længe den er slået fra.
- **Kommandoer kører som dig.** `bash`-værktøjet kører kommandoer med din Windows-kontos rettigheder. Forbind kun AI-apps, du stoler på, og hold øje med loggen.
- **Kun lokalt.** Med `provider = 'off'` kan intet nås udefra; serveren lytter på `127.0.0.1`.

## Opdateringer

**Indstillinger → Opdateringer → Søg efter opdateringer** kigger efter [GitHub-udgivelser](https://github.com/snakex21/devspace-go/releases) for dette repository. Med "Søg, når DevSpace starter (højst én gang om dagen)" slået til (standard) kigger den højst én gang om dagen og fortæller dig det kun; intet installeres uden dit klik.

**Download og installer** downloader `devspace-gui.exe`, `devspace.exe` og `SHA256SUMS` og kontrollerer begge filer mod checksummerne. Hvis en checksum ikke passer, ændres intet. Derefter lukker DevSpace, erstatter sine filer, gemmer de tidligere som `.old` og starter igen. **Hvad er nyt** viser udgivelsesnoterne. **Gendan den forrige version** henter `.old`-filerne tilbage.

Din `devspace.toml` og mappen `.devspace-state` berøres ikke af en opdatering. På Linux og macOS er der ingen automatisk opdatering: download den nye pakke fra Releases.

## Fejlfinding

| Problem | Hvad du skal gøre |
|---|---|
| "Port 7676 is in use" | Et andet program bruger porten. Vinduet nævner det; vælg en anden port under Indstillinger, eller luk det andet program. Hvis det er en anden DevSpace, så brug Overtag. |
| Tunnellen starter ikke | Tjek loggen (filteret Forbindelse). For ngrok: ligger `ngrok.exe` i `tools`, er authtoken gemt, og er domænet rigtigt? DevSpace prøver så den næste tunnel. |
| AI-appen kan ikke forbinde | Kopiér adressen igen (den skal ende med din hemmelige sti), tjek at tilstanden er "Kører", og at tunnelen viser "ngrok — virker". Med en tilfældig tunnel ændres adressen ved hver start. |
| Adressen ændrede sig efter en genstart | Brug en stabil tunnel: ngrok med et statisk domæne, eller en permanent Cloudflare-adresse. |
| Indstillingerne gik galt | Indstillinger → Gendan → Gendan standardindstillinger. Den gamle fil bliver liggende som `devspace.toml.bak-...`. |
| DevSpace gik ned | Den starter af sig selv igen og viser en kort rapport næste gang. Den fulde log ligger i `.devspace-state\logs`. |

## Bygning fra kildekode

DevSpace 3 er skrevet i [Zig](https://ziglang.org) 0.15.2 og har ingen andre afhængigheder.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` kører den fastlåste compiler fra `tools\` (se [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- og robusthedstestene ligger i `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) og [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskriver designet og testresultaterne.

Versioner før 3.0 blev skrevet i Go. Den kode findes i git-historikken (et tag eller en commit før skiftet); DevSpace 3 læser den gamle `.devspace\config.json` én gang og skriver `devspace.toml` ud fra den.

Se [NOTICE.md](../NOTICE.md) for licenser til de medfølgende dele.
