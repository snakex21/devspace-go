# DevSpace

**La ChatGPT, Claude eller en annen AI-app jobbe i prosjektene på din egen maskin.**

DevSpace er en liten lokal MCP-server for Windows (med vindu) og for Linux og macOS (et konsollprogram, eksperimentelt). AI-appen din kobler seg til den via en offentlig tunnel og kan deretter lese, søke, redigere og kjøre kode i de lokale mappene dine. Filene blir på maskinen din, og ingenting lastes opp til en ekstra tjeneste: DevSpace åpner bare tunnelen og svarer på forespørslene fra AI-appen.

![DevSpace-vindu, kjører](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [andre språk](../README.md)

## Innhold

- [Hurtigstart](#hurtigstart)
- [Linux og macOS (eksperimentelt)](#linux-og-macos-eksperimentelt)
- [Oppgradering fra DevSpace 2.x](#oppgradering-fra-devspace-2x)
- [Vinduet](#vinduet)
- [Innstillinger](#innstillinger)
- [Tunneler og rekkefølgen deres](#tunneler-og-rekkefølgen-deres)
- [Koble til ChatGPT, Claude og Gemini](#koble-til-chatgpt-claude-og-gemini)
- [Hva AI-en kan gjøre](#hva-ai-en-kan-gjøre)
- [Sikkerhet](#sikkerhet)
- [Oppdateringer](#oppdateringer)
- [Feilsøking](#feilsøking)
- [Bygge fra kildekoden](#bygge-fra-kildekoden)

## Hurtigstart

1. Last ned `devspace-gui.exe` fra [Releases](https://github.com/snakex21/devspace-go/releases) og legg den i en egen mappe, for eksempel `C:\DevSpace`. `devspace.exe` er den samme serveren uten vindu, for konsoll.
2. For en fast offentlig adresse, registrer deg for en gratis konto hos [ngrok](https://ngrok.com). Legg `ngrok.exe` i en mappe som heter `tools` ved siden av DevSpace, kjør `ngrok config add-authtoken <your token>` én gang, og kopier det gratis faste domenet ditt (for eksempel `name.ngrok-free.app`) fra ngrok-dashbordet.
3. Dobbeltklikk på `devspace-gui.exe`. Ved første oppstart skriver den en kommentert `devspace.toml` ved siden av seg og starter serveren og tunnelen.
4. Under **Innstillinger** legger du til prosjektmappene dine og limer inn ngrok-domenet, og klikker deretter **Lagre** og **Start på nytt**.
5. Klikk **Kopier** ved siden av "MCP-serveradresse" og legg til den adressen i AI-appen din (se [Tilkobling](#koble-til-chatgpt-claude-og-gemini)).

Ingen installasjonsprogram eller kommandolinje er nødvendig. Alle innstillinger finnes i vinduet og i `devspace.toml`; de holdes synkronisert.

## Linux og macOS (eksperimentelt)

Fra 3.1 har alle utgivelser også konsollpakker: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) og `devspace-macos-x64.tar.gz` (Intel). Det er den samme serveren med samme verktøy og tunneler som `devspace.exe`, bare uten vindu: innstillingene ligger i `devspace.toml`. Disse pakkene bygges og testes automatisk på GitHub, men de er ennå lite brukt på ekte maskiner, så si gjerne fra om problemer.

1. Last ned pakken for ditt system og `SHA256SUMS` fra [Releases](https://github.com/snakex21/devspace-go/releases), kontroller den (`sha256sum -c SHA256SUMS --ignore-missing`, på macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) og pakk den ut: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` og, hvis utpakkingsverktøyet mistet filrettighetene, `chmod +x devspace`. På macOS er programmet ikke notarisert; hvis macOS nekter å åpne det, kjør `xattr -d com.apple.quarantine devspace` (bare for en fil du har kontrollert sjekksummen til).
3. Kjør `./devspace`. Ved første oppstart skriver den en kommentert `devspace.toml` til `~/.config/devspace/` på Linux (`$XDG_CONFIG_HOME/devspace` hvis satt) eller `~/Library/Application Support/DevSpace/` på macOS, med tilstanden i `.devspace-state` ved siden av, og starter serveren og tunnelen. For et bærbart oppsett legger du en `devspace.toml` ved siden av programmet: da brukes den mappen. `--config FILE` velger en annen fil.
4. Tunnelprogrammer: installer `ngrok` eller `cloudflared` (i `PATH`) eller legg dem i en mappe `tools` ved siden av programmet eller ved siden av `devspace.toml`; pinggy bruker `ssh` (OpenSSH).
5. Rediger `devspace.toml` (prosjektmapper under `[workspaces]`, ngrok-domenet under `[tunnel.ngrok]`), stopp DevSpace med Ctrl+C og start det på nytt. Kopier MCP-serveradressen fra boksen i konsollen over til AI-appen din (se [Koble til](#koble-til-chatgpt-claude-og-gemini)).

Dette er forskjellig fra Windows:

- Verktøyet `bash` kjører innloggingsskallet ditt `bash -l` (eller `sh` hvis det ikke finnes bash); PowerShell 7 (`pwsh`) med `shell = 'powershell'`.
- Full tilgang blokkerer også nøkkelringene (`~/Library/Keychains`, `~/.local/share/keyrings`), nettleserprofiler og DevSpace sin egen innstillingsmappe. `devspace.toml` og tilstandsfilene kan bare leses av deg.
- Når en kommando stoppes, stoppes alt den startet også, unntatt programmer som bevisst forlater sesjonen (demoner, `setsid`).
- Ingen automatiske oppdateringer: last ned den nye pakken og erstatt programmet.
- Start sammen med systemet er ikke innebygd. Vil du ha det, bruk en systemd-brukertjeneste på Linux (`~/.config/systemd/user/devspace.service` med `ExecStart=/sti/til/devspace` og `Restart=on-failure`, deretter `systemctl --user enable --now devspace`) eller en LaunchAgent med `KeepAlive` på macOS.

## Oppgradering fra DevSpace 2.x

**DevSpace 3.0.0 var kun for Windows.** Fra 3.1 har Linux og macOS konsollpakkene over (eksperimentelt); der kan du også fortsette å bruke DevSpace 2.x.

1. Lukk DevSpace 2.x.
2. Legg `devspace-gui.exe` (og `devspace.exe` hvis du bruker konsoll) i mappen til den gamle DevSpace, eller i en ny mappe, og dobbeltklikk på `devspace-gui.exe`.
3. **Lim inn den nye adressen i AI-appen din.** DevSpace 2.x hadde ingen hemmelig sti, så adressen i AI-appen din slutter på `/mcp` og fungerer ikke lenger gjennom tunnelen. Kopier den nye **MCP-serveradresse** fra vinduet (den slutter på `/mcp/<secret>`) og erstatt den gamle adressen i AI-appen: fjern den gamle koblingen og legg til en ny med denne adressen.

Innstillingene dine blir med: ved første oppstart leser DevSpace 3 den gamle `.devspace\config.json` én gang (mapper, port, tilgangsmodus, tunnel, ngrok-domene) og skriver `devspace.toml`. Mappen `tools` (`ngrok.exe`, `cloudflared.exe`) brukes som før. Hvis du bruker en fast Cloudflare-adresse, peker du den til den nye tunnelporten (se [Tunneler](#tunneler-og-rekkefølgen-deres)).

## Vinduet

**Oversikt** viser:

- **MCP-serveradresse**: den offentlige adressen med den hemmelige stien. Den er skjult til du klikker **Vis**; **Kopier** kopierer den;
- **Tunnel** som brukes og statusen til den;
- **Lokal adresse** (`http://127.0.0.1:7676/mcp`) og innstillingsfilen;
- **Start**, **Stopp** og **Start på nytt**, og **Hvordan koble til?**;
- **Logg**: én linje for hvert verktøykall AI-en gjør (hva, hvor, resultatet og tidspunktet), pluss tilkoblingsmeldinger og feil. Filtrer den med Alle / Verktøy / Tilkobling / Feil, eller søk i den.

![Slik kobler du til](../docs/img/en-help.png)

Hvis en annen DevSpace allerede kjører på samme port (for eksempel konsollversjonen), sier vinduet fra om det og tilbyr **Overta** eller **Kun visning**.

DevSpace kan starte sammen med Windows (en snarvei i Startup-mappen) og kan ligge i varslingsområdet. Ikonet i systemkurven viser status, og menyen har Vis, Kopier adresse, Start på nytt og Avslutt.

## Innstillinger

![Innstillinger](../docs/img/en-settings-dark.png)

| Seksjon | Det du setter |
|---|---|
| Lokal adresse | Lyttadresse (`127.0.0.1` = bare denne maskinen, anbefalt) og port (standard `7676`). |
| Mapper | Prosjektmappene AI-en kan åpne; den første er standard. **Tilgang utenfor prosjektet**: Hele datamaskinen (standard), Angitte mapper eller Bare prosjekt. |
| Utseende og språk | 47 språk (eller Windows-språket), Lys, Mørk eller System tema, hvor detaljert loggen er. |
| Start | Start serveren og tunnelen når vinduet åpnes (standard på); start med Windows; behold ikonet i varslingsområdet. |
| Tunnel | Rekkefølgen på tunnelene, ngrok-domenet og stien til `ngrok.exe`, en fast Cloudflare-adresse og tokenet for den, den hemmelige stien. |
| Oppdateringer | Se etter oppdateringer, og om den skal sjekke ved oppstart (høyst én gang om dagen). |
| Gjenopprett | **Gjenopprett standardinnstillinger**: gjeldende fil beholdes som `devspace.toml.bak-<dato-tid>`, og den hemmelige stien blir værende med mindre du ber om en ny. Hver seksjon har også sin egen lenke **Gjenopprett standarder**. |

Endringer lagres med **Lagre**. Noen av dem (port, tunnel) gjelder etter **Start på nytt**; vinduet forteller deg når.

## Tunneler og rekkefølgen deres

AI-appen kjører i skyen, så den trenger en offentlig HTTPS-adresse som fører til maskinen din. DevSpace prøver tunnelene fra toppen av listen og bruker den første som fungerer:

![Rekkefølge på tunnelene](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Hva den krever |
|---|---|---|
| Fast Cloudflare-adresse | Ditt eget vertsnavn, endrer seg aldri | Et domene på Cloudflare og et tunneltoken fra Cloudflare Zero Trust; `cloudflared.exe` i `tools`. I Cloudflare setter du tjenesten for tunnelen til `http://127.0.0.1:7677` (lokal port + 1). |
| **ngrok (anbefalt)** | Ditt gratis faste domene, endrer seg aldri | En gratis ngrok-konto, `ngrok.exe` i `tools`, authtoken lagret med `ngrok config add-authtoken`, og domenet under Innstillinger. |
| Rask Cloudflare-tunnel | Tilfeldig, ny ved hver oppstart | `cloudflared.exe` i `tools`. Ingen konto. |
| pinggy | Tilfeldig, ny ved hver oppstart | `ssh.exe` (innebygd i Windows). Ingen konto; gratis økter er tidsbegrenset. |

En stabil adresse betyr noe: med en tilfeldig adresse må du lime inn den nye adressen i AI-appen etter hver omstart. Derfor er ngrok med et gratis fast domene det anbefalte valget. Fjern haken for å hoppe over en tunnel, bruk pilene for å endre rekkefølgen, eller sett `provider = 'off'` i `devspace.toml` for at DevSpace bare skal kjøre lokalt.

Når tunnelen faller (dvale, nettverksbytte, leverandørens grense), legger DevSpace merke til det og kobler til igjen, og går videre til neste tunnel om nødvendig.

## Koble til ChatGPT, Claude og Gemini

Kopier **MCP-serveradresse** fra vinduet. Den ser slik ut: `https://name.ngrok-free.app/mcp/<secret>`. Legg den til i AI-appen din som en ekstern MCP-server. DevSpace bruker Streamable HTTP-transporten og trenger ingen innlogging (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → slå på Developer mode, deretter Create → lim inn adressen → Authentication: none.
- **Claude** (claude.ai eller skrivebordsappen): Settings → Connectors → Add custom connector → lim inn adressen.
- **Gemini**: Gemini CLI kobler til MCP-servere (`"httpUrl"` i `settings.json`). Gemini-webappen hadde ingen egendefinerte koblinger da dette ble skrevet.

Menynavnene i AI-appene kan variere etter versjon og språk.

DevSpace er testet med ChatGPT. Claude og Gemini følger samme MCP-standard, men er ennå ikke testet med DevSpace.

## Hva AI-en kan gjøre

AI-en åpner en av prosjektmappene dine som arbeidsområde og bruker deretter disse verktøyene:

| Verktøy | Hva det gjør |
|---|---|
| `open_workspace`, `open_default_workspace` | Åpner en prosjektmappe (og leser `AGENTS.md` / `CLAUDE.md` i den). |
| `read`, `write`, `edit` | Leser filer, skriver dem, endrer deler av dem. |
| `mkdir`, `move`, `ls` | Oppretter mapper, flytter eller gir nytt navn, lister innhold. |
| `grep`, `glob` | Søker i innhold og filnavn. |
| `bash`, `bash_jobs` | Kjører kommandoer (PowerShell som standard; cmd, pwsh eller bash om du velger det), også lange i bakgrunnen, som du kan stoppe fra vinduet. |

## Sikkerhet

- **Den hemmelige stien.** Den offentlige adressen slutter på `/mcp/<secret>`. Forespørsler gjennom tunnelen uten den får `404`. Den holder fremmede som finner tunneladressen din ute. Behandle hele adressen som et passord. Hvis den lekker, klikk **Lag ny** under Innstillinger og lim inn den nye adressen i AI-appen.
- **Full disktilgang er standard.** Med "Hele datamaskinen" kan AI-en lese og skrive i alle mapper på stasjonene dine, ikke bare i det åpne prosjektet. Lagre for påloggingsdata (SSH-nøkler, nettleserpassord og lignende) og innstillingene til DevSpace selv er alltid blokkert. For å begrense tilgangen velger du **Angitte mapper** eller **Bare prosjekt**. Hver tilgang utenfor prosjektet logges i `.devspace-state\outside-access.log`. Det betyr også at AI-en kan endre programmene DevSpace starter (for eksempel `tools\ngrok.exe`) og kjøre kommandoer med dine brukerrettigheter, så bruk det bare med AI-apper og chatter du stoler på.
- **Tunneltrafikk har sin egen port.** Tunnelene videresender til en egen port på `127.0.0.1` (lokal port + 1, standard `7677`). Alt som kommer dit regnes som kommet fra internett og krever den hemmelige stien, uansett hva headerne sier. Den lokale porten svarer bare programmer på denne maskinen; forespørsler fra tunnelprogrammer, med videresendingsheadere eller med en gjentatt `Host`-header, avvises eller behandles som eksterne. Denne porten flytter seg aldri av seg selv: er den tatt, starter ikke DevSpace, og det oppgis hvilket program som bruker den. Vinduet og konsollen viser tunnelporten.
- **DevSpace sine egne hemmeligheter er blokkert.** `devspace.toml` og alle kopier av den (for eksempel `devspace.toml.bak-...`), mappen `.devspace-state` og `cloudflare-tunnel.json` kan ikke leses eller endres med filverktøyene, i alle mapper og i alle tilgangsmodi.
- **Å slå av den hemmelige stien** med en tunnel satt opp krever bekreftelse, og vinduet viser en rød advarsel så lenge den er av.
- **Kommandoer kjøres som deg.** `bash`-verktøyet kjører kommandoer med rettighetene til Windows-kontoen din. Koble bare til AI-apper du stoler på, og følg med i loggen.
- **Bare lokalt.** Med `provider = 'off'` kan ingenting nås utenfra; serveren lytter på `127.0.0.1`.

## Oppdateringer

**Innstillinger → Oppdateringer → Se etter oppdateringer** ser etter nye versjoner i [GitHub-utgivelsene](https://github.com/snakex21/devspace-go/releases) for dette repositoriet. Med "Sjekk når DevSpace starter (høyst én gang om dagen)" på (standard) sjekker den høyst én gang om dagen og bare varsler; ingenting installeres uten at du klikker.

**Last ned og installer** laster ned `devspace-gui.exe`, `devspace.exe` og `SHA256SUMS`, og sjekker begge filene mot sumene. Hvis en sum ikke stemmer, endres ingenting. Ellers avslutter DevSpace seg selv, erstatter filene sine, beholder de forrige som `.old` og starter på nytt. **Hva er nytt** viser utgivelsesnotatene. **Gjenopprett forrige versjon** henter tilbake `.old`-filene.

`devspace.toml` og mappen `.devspace-state` berøres ikke av en oppdatering. På Linux og macOS finnes det ingen automatisk oppdatering: last ned den nye pakken fra Releases.

## Feilsøking

| Problem | Hva du gjør |
|---|---|
| "Port 7676 is in use" | Et annet program bruker porten. Vinduet sier hvilket; velg en annen port under Innstillinger, eller lukk det andre programmet. Hvis det er en annen DevSpace, bruk Overta. |
| Tunnelen starter ikke | Sjekk loggen (filteret Tilkobling). For ngrok: ligger `ngrok.exe` i `tools`, er authtoken lagret, er domenet riktig? DevSpace prøver da neste tunnel. |
| AI-appen kan ikke koble til | Kopier adressen på nytt (den må slutte på den hemmelige stien), sjekk at statusen er "Kjører" og at tunnelen viser "ngrok — fungerer". Med en tilfeldig tunnel endres adressen ved hver oppstart. |
| Adressen endret seg etter en omstart | Bruk en stabil tunnel: ngrok med et fast domene, eller en fast Cloudflare-adresse. |
| Innstillingene ble feil | Innstillinger → Gjenopprett → Gjenopprett standardinnstillinger. Den gamle filen blir værende som `devspace.toml.bak-...`. |
| DevSpace krasjet | Det starter av seg selv igjen, og viser en kort rapport neste gang. Hele loggen ligger i `.devspace-state\logs`. |

## Bygge fra kildekoden

DevSpace 3 er skrevet i [Zig](https://ziglang.org) 0.15.2 og har ingen andre avhengigheter.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` kjører den fastlåste kompilatoren fra `tools\` (se [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- og robusthetstestene ligger i `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) og [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskriver design og testresultater.

Versjoner før 3.0 ble skrevet i Go. Den koden finnes i git-historikken (taggen eller committen før byttet); DevSpace 3 leser den gamle `.devspace\config.json` fra disse én gang og skriver `devspace.toml` fra den.

Se [NOTICE.md](../NOTICE.md) for lisensene til de medfølgende delene.
