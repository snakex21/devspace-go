# DevSpace

[English](../README.md) · [Polski](pl.md) · [andre språk](../README.md)

**La ChatGPT, Claude eller en annen AI-app jobbe i prosjektene på din egen Windows-datamaskin.**

DevSpace er en liten lokal MCP-server for Windows. AI-appen din kobler seg til den via en offentlig tunnel og kan deretter lese, søke, redigere og kjøre kode i de lokale mappene dine. Filene blir på datamaskinen din, og ingenting lastes opp til en ekstra tjeneste: DevSpace åpner bare tunnelen og svarer på forespørslene fra AI-appen.

![DevSpace-vindu, kjører](../docs/img/en-overview-dark.png)

## Innhold

- [Hurtigstart](#hurtigstart)
- [Vinduet](#vinduet)
- [Innstillinger](#innstillinger)
- [Tunneler og rekkefølgen deres](#tunneler-og-rekkefølgen-deres)
- [Koble til ChatGPT, Claude og Gemini](#koble-til-chatgpt-claude-og-gemini)
- [Hva AI-en kan gjøre](#hva-ai-en-kan-gjøre)
- [Sikkerhet](#sikkerhet)
- [Oppdateringer](#oppdateringer)
- [Feilsøking](#feilsøking)
- [Bygge fra kildekode](#bygge-fra-kildekode)

## Hurtigstart

1. Last ned `devspace-gui.exe` fra [Releases](https://github.com/snakex21/devspace-go/releases) og legg den i en egen mappe, for eksempel `C:\DevSpace`. `devspace.exe` er den samme serveren uten vindu, for konsollen.
2. For en stabil offentlig adresse, skaff deg en gratis [ngrok](https://ngrok.com)-konto. Legg `ngrok.exe` i en mappe som heter `tools` ved siden av DevSpace, kjør `ngrok config add-authtoken <your token>` én gang, og kopier det gratis statiske domenet ditt (for eksempel `name.ngrok-free.app`) fra ngrok-dashbordet.
3. Dobbeltklikk på `devspace-gui.exe`. Ved første start skriver den en kommentert `devspace.toml` ved siden av seg og starter serveren og tunnelen.
4. I **Innstillinger** legger du til prosjektmappene dine og limer inn ngrok-domenet, og klikker deretter på **Lagre** og **Start på nytt**.
5. Klikk på **Kopier** ved siden av "MCP-serveradresse" og legg den adressen til i AI-appen din (se [Koble til](#koble-til-chatgpt-claude-og-gemini)).

Det trengs ingen installasjonsprogram og ingen kommandolinje. Alle innstillinger finnes i vinduet og i `devspace.toml`; begge holdes synkronisert.

## Vinduet

**Oversikt** viser:

- **MCP-serveradresse**: den offentlige adressen med den hemmelige banen. Den er skjult til du klikker **Vis**; **Kopier** kopierer den;
- **Tunnel** som er i bruk, og statusen;
- **Lokal adresse** (`http://127.0.0.1:7676/mcp`) og innstillingsfilen;
- **Start**, **Stopp** og **Start på nytt**, og **Hvordan koble til?**;
- **Logg**: én linje for hvert verktøykall AI-en gjør (hva, hvor, resultat og tidspunkt), i tillegg til tilkoblingsmeldinger og feil. Filtrer den med Alle / Verktøy / Tilkobling / Feil, eller søk i den.

![Slik kobler du til](../docs/img/en-help.png)

Hvis en annen DevSpace allerede kjører på samme port (for eksempel konsollversjonen), sier vinduet fra om det og tilbyr **Overta** eller **Kun visning**.

DevSpace kan starte sammen med Windows (en snarvei i Oppstart-mappen din) og kan ligge i varslingsområdet. Ikonet i systemstatusfeltet viser tilstanden, og menyen har Vis, Kopier adresse, Start på nytt og Avslutt.

## Innstillinger

![Innstillinger](../docs/img/en-settings-dark.png)

| Seksjon | Det du setter |
|---|---|
| Lokal adresse | Lytteadresse (`127.0.0.1` = bare denne datamaskinen, anbefalt) og port (standard `7676`). |
| Mapper | Prosjektmappene AI-en får åpne; den første er standard. **Tilgang utenfor prosjektet**: Hele datamaskinen (standard), Angitte mapper eller Bare prosjekt. |
| Utseende og språk | 48 språk (eller Windows-språket), Lys, Mørk eller System tema, hvor detaljert loggen er. |
| Start | Start server og tunnel når vinduet åpnes (standard på); start med Windows; behold ikonet i varslingsområdet. |
| Tunnel | Rekkefølgen på tunnelene, ngrok-domenet og stien til `ngrok.exe`, en permanent Cloudflare-adresse og tokenet for den, den hemmelige banen. |
| Oppdateringer | Se etter oppdateringer, og om det skal sjekkes ved oppstart (høyst én gang per dag). |
| Gjenopprett | **Gjenopprett standardinnstillinger**: gjeldende fil beholdes som `devspace.toml.bak-<date-time>`, og den hemmelige banen beholdes med mindre du ber om en ny. Hver seksjon har også sin egen lenke **Gjenopprett standarder**. |

Endringer lagres med **Lagre**. Noen av dem (port, tunnel) gjelder først etter **Start på nytt**; vinduet sier fra når det er nødvendig.

## Tunneler og rekkefølgen deres

AI-appen kjører i skyen, så den trenger en offentlig HTTPS-adresse som fører til datamaskinen din. DevSpace prøver tunnelene fra toppen av listen og bruker den første som fungerer:

![Rekkefølgen på tunnelene](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Hva som trengs |
|---|---|---|
| Permanent Cloudflare-adresse | Ditt eget vertsnavn, endres aldri | Et domene på Cloudflare og et tunneltoken fra Cloudflare Zero Trust; `cloudflared.exe` i `tools`. |
| **ngrok (anbefalt)** | Ditt gratis statiske domene, endres aldri | En gratis ngrok-konto, `ngrok.exe` i `tools`, authtoken lagret med `ngrok config add-authtoken`, og domenet i Innstillinger. |
| Rask Cloudflare-tunnel | Tilfeldig, ny ved hver start | `cloudflared.exe` i `tools`. Ingen konto. |
| pinggy | Tilfeldig, ny ved hver start | `ssh.exe` (innebygd i Windows). Ingen konto; gratis økter er tidsbegrenset. |

En stabil adresse er viktig: med en tilfeldig adresse må du lime inn den nye adressen i AI-appen etter hver omstart. Derfor er ngrok med et gratis statisk domene det anbefalte valget. Fjern haken for å hoppe over en tunnel, bruk pilene for å endre rekkefølgen, eller sett `provider = 'off'` i `devspace.toml` for å holde DevSpace bare lokalt.

Når tunnelen faller ut (dvale, nettverksbytte, leverandørens grense), legger DevSpace merke til det og kobler til igjen, og går over til neste tunnel om nødvendig.

## Koble til ChatGPT, Claude og Gemini

Kopier **MCP-serveradresse** fra vinduet. Den ser slik ut: `https://name.ngrok-free.app/mcp/<secret>`. Legg den til i AI-appen din som en ekstern MCP-server. DevSpace bruker Streamable HTTP-transport og krever ingen pålogging (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → slå på Developer mode, deretter Create → lim inn adressen → Authentication: none.
- **Claude** (claude.ai eller skrivebordsappen): Settings → Connectors → Add custom connector → lim inn adressen.
- **Gemini**: Gemini CLI kobler seg til MCP-servere (`"httpUrl"` i filen `settings.json`). Gemini-nettappen hadde ikke egendefinerte konnektorer da dette ble skrevet.

Menynavnene i AI-appene kan variere etter versjon og språk.

DevSpace er testet med ChatGPT. Claude og Gemini følger den samme MCP-standarden, men er ikke testet med DevSpace ennå.

## Hva AI-en kan gjøre

AI-en åpner en av prosjektmappene dine som arbeidsområde og bruker deretter disse verktøyene:

| Verktøy | Hva det gjør |
|---|---|
| `open_workspace`, `open_default_workspace` | Åpner en prosjektmappe (og leser `AGENTS.md` / `CLAUDE.md` i den). |
| `read`, `write`, `edit` | Leser filer, skriver dem og endrer deler av dem. |
| `mkdir`, `move`, `ls` | Lager mapper, flytter eller gir nytt navn, lister innhold. |
| `grep`, `glob` | Søker i innhold og filnavn. |
| `bash`, `bash_jobs` | Kjører kommandoer (PowerShell som standard; cmd, pwsh eller bash om du velger det), også lange i bakgrunnen, som du kan stoppe fra vinduet. |

## Sikkerhet

- **Den hemmelige banen.** Den offentlige adressen slutter med `/mcp/<secret>`. Forespørsler gjennom tunnelen uten den får `404`. Den holder fremmede borte, også de som finner tunneladressen din. Behandle hele adressen som et passord. Hvis den lekker, klikker du **Lag ny** i Innstillinger og limer den nye adressen inn i AI-appen.
- **Tilgang til hele disken er standard.** Med "Hele datamaskinen" kan AI-en lese og skrive i alle mapper på stasjonene dine, ikke bare i det åpne prosjektet. Lagre for legitimasjon (SSH-nøkler, nettleserpassord og lignende) og DevSpaces egne innstillinger er alltid blokkert. For å begrense tilgangen velger du **Angitte mapper** eller **Bare prosjekt**. All tilgang utenfor prosjektet registreres i `.devspace-state\outside-access.log`.
- **Kommandoer kjøres som deg.** `bash`-verktøyet kjører kommandoer med rettighetene til Windows-kontoen din. Koble bare til AI-apper du stoler på, og følg med i loggen.
- **Bare lokalt.** Med `provider = 'off'` kan ingenting nås utenfra; serveren lytter på `127.0.0.1`.

## Oppdateringer

**Innstillinger → Oppdateringer → Se etter oppdateringer** ser etter nye [GitHub-utgivelser](https://github.com/snakex21/devspace-go/releases) for dette depotet. Med "Sjekk når DevSpace starter (høyst én gang om dagen)" på (standard) sjekker den høyst én gang per dag og sier bare ifra; ingenting installeres uten at du klikker.

**Last ned og installer** laster ned `devspace-gui.exe`, `devspace.exe` og `SHA256SUMS`, og sjekker begge filene mot sumene. Hvis en sum ikke stemmer, endres ingenting. Ellers lukker DevSpace seg, erstatter filene sine, beholder de forrige som `.old` og starter på nytt. **Hva er nytt** viser utgivelsesnotatene. **Gjenopprett forrige versjon** henter tilbake `.old`-filene.

`devspace.toml` og mappen `.devspace-state` berøres ikke av en oppdatering.

## Feilsøking

| Problem | Hva du gjør |
|---|---|
| "Port 7676 is in use" | Et annet program bruker porten. Vinduet nevner hvilket; velg en annen port i Innstillinger, eller lukk det andre programmet. Hvis det er en annen DevSpace, bruk Overta. |
| Tunnelen starter ikke | Sjekk loggen (filteret Tilkobling). For ngrok: ligger `ngrok.exe` i `tools`, er authtoken lagret, stemmer domenet? DevSpace prøver da neste tunnel. |
| AI-appen kan ikke koble til | Kopier adressen på nytt (den må slutte med den hemmelige banen), kontroller at statusen er "Kjører", og at tunnelen viser "ngrok — fungerer". Med en tilfeldig tunnel endres adressen ved hver start. |
| Adressen endret seg etter en omstart | Bruk en stabil tunnel: ngrok med et statisk domene, eller en permanent Cloudflare-adresse. |
| Innstillingene ble feil | Innstillinger → Gjenopprett → Gjenopprett standardinnstillinger. Den gamle filen beholdes som `devspace.toml.bak-...`. |
| DevSpace krasjet | Det starter seg selv på nytt, og viser en kort rapport neste gang. Hele loggen ligger i `.devspace-state\logs`. |

## Bygge fra kildekode

DevSpace 3 er skrevet i [Zig](https://ziglang.org) 0.15.2 og har ingen andre avhengigheter.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` kjører den fastlåste kompilatoren fra `tools\` (se [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- og robusthetstestene ligger i `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) og [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskriver designet og testresultatene.

Versjoner før 3.0 var skrevet i Go. Den koden finnes i git-historikken (en tag eller commit før byttet); DevSpace 3 leser den gamle `.devspace\config.json` én gang og skriver `devspace.toml` fra den.

Se [NOTICE.md](../NOTICE.md) for lisensene til de medfølgende delene.
