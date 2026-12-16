# DevSpace

**Låt ChatGPT, Claude eller en annan AI-app arbeta med projekten på din egen dator.**

DevSpace är en liten lokal MCP-server för Windows (med fönster) och för Linux och macOS (ett konsolprogram, experimentellt). Din AI-app ansluter till den via en offentlig tunnel och kan sedan läsa, söka, redigera och köra kod i dina lokala mappar. Filerna stannar på din dator, och inget laddas upp till en extra tjänst: DevSpace öppnar bara tunneln och svarar på AI-appens förfrågningar.

![DevSpace-fönster, igång](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [andra språk](../README.md)

## Innehåll

- [Snabbstart](#snabbstart)
- [Linux och macOS (experimentellt)](#linux-och-macos-experimentellt)
- [Uppgradering från DevSpace 2.x](#uppgradering-från-devspace-2x)
- [Fönstret](#fönstret)
- [Inställningar](#inställningar)
- [Tunnlar och deras ordning](#tunnlar-och-deras-ordning)
- [Ansluta ChatGPT, Claude och Gemini](#ansluta-chatgpt-claude-och-gemini)
- [Vad AI:n kan göra](#vad-ain-kan-göra)
- [Säkerhet](#säkerhet)
- [Uppdateringar](#uppdateringar)
- [Felsökning](#felsökning)
- [Bygga från källkod](#bygga-från-källkod)

## Snabbstart

1. Ladda ner `devspace-gui.exe` från [Releases](https://github.com/snakex21/devspace-go/releases) och lägg den i en egen mapp, till exempel `C:\DevSpace`. `devspace.exe` är samma server utan fönster, för en konsol.
2. För en stabil offentlig adress, skaffa ett gratis konto på [ngrok](https://ngrok.com). Lägg `ngrok.exe` i en mapp som heter `tools` bredvid DevSpace, kör `ngrok config add-authtoken <your token>` en gång och kopiera din gratis statiska domän (till exempel `name.ngrok-free.app`) från ngrok-instrumentpanelen.
3. Dubbelklicka på `devspace-gui.exe`. Vid första starten skriver den en kommenterad `devspace.toml` bredvid sig själv och startar servern och tunneln.
4. Under **Inställningar**, lägg till dina projektmappar och klistra in ngrok-domänen, klicka sedan på **Spara** och **Starta om**.
5. Klicka på **Kopiera** bredvid "MCP-serverns adress" och lägg till adressen i din AI-app (se [Anslutning](#ansluta-chatgpt-claude-och-gemini)).

Ingen installationsfil och ingen kommandorad behövs. Alla inställningar finns i fönstret och i `devspace.toml`; de hålls alltid synkroniserade.

## Linux och macOS (experimentellt)

Sedan 3.1 har varje version även konsolpaket: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) och `devspace-macos-x64.tar.gz` (Intel). Det är samma server med samma verktyg och tunnlar som `devspace.exe`, fast utan fönster: inställningarna finns i `devspace.toml`. Paketen byggs och testas automatiskt på GitHub, men har ännu använts lite på riktiga datorer, så rapportera gärna problem.

1. Ladda ner paketet för ditt system och `SHA256SUMS` från [Releases](https://github.com/snakex21/devspace-go/releases), kontrollera dem (`sha256sum -c SHA256SUMS --ignore-missing`, på macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) och packa upp: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` och, om uppackningsverktyget tappade körrättigheten, `chmod +x devspace`. På macOS är programmet inte notariserat; om macOS vägrar öppna det, kör `xattr -d com.apple.quarantine devspace` (bara för en fil vars summa du kontrollerat).
3. Kör `./devspace`. Vid första starten skriver den en kommenterad `devspace.toml` till `~/.config/devspace/` på Linux (`$XDG_CONFIG_HOME/devspace` om det är satt) eller `~/Library/Application Support/DevSpace/` på macOS, med sitt tillstånd i `.devspace-state` bredvid, och startar servern och tunneln. För en portabel installation lägger du en `devspace.toml` bredvid programmet: då används den mappen. `--config FIL` väljer en annan fil.
4. Tunnelprogram: installera `ngrok` eller `cloudflared` (i din `PATH`) eller lägg dem i en mapp `tools` bredvid programmet eller bredvid `devspace.toml`; pinggy använder `ssh` (OpenSSH).
5. Redigera `devspace.toml` (projektmappar under `[workspaces]`, ngrok-domänen under `[tunnel.ngrok]`), stoppa sedan DevSpace med Ctrl+C och starta om det. Kopiera MCP-serveradressen från rutan i konsolen till din AI-app (se [Anslutning](#ansluta-chatgpt-claude-och-gemini)).

Det här skiljer sig från Windows:

- Verktyget `bash` kör ditt inloggningsskal `bash -l` (eller `sh` om det inte finns någon bash); PowerShell 7 (`pwsh`) med `shell = 'powershell'`.
- Full åtkomst blockerar också nyckelringarna (`~/Library/Keychains`, `~/.local/share/keyrings`), webbläsarprofiler och DevSpace egen inställningsmapp. `devspace.toml` och tillståndsfilerna kan bara läsas av dig.
- När ett kommando stoppas stoppas allt det startat också, utom program som medvetet lämnar dess session (demoner, `setsid`).
- Inga automatiska uppdateringar: ladda ner det nya paketet och ersätt programmet.
- Start med systemet ingår inte. Vill du ha det, använd en systemd-användartjänst på Linux (`~/.config/systemd/user/devspace.service` med `ExecStart=/sökväg/till/devspace` och `Restart=on-failure`, sedan `systemctl --user enable --now devspace`) eller en LaunchAgent med `KeepAlive` på macOS.

## Uppgradering från DevSpace 2.x

**DevSpace 3.0.0 var endast för Windows.** Från 3.1 har Linux och macOS konsolpaketen ovan (experimentellt); där kan du fortsätta använda DevSpace 2.x.

1. Stäng DevSpace 2.x.
2. Lägg `devspace-gui.exe` (och `devspace.exe` om du använder konsolen) i mappen för din gamla DevSpace, eller i en ny mapp, och dubbelklicka på `devspace-gui.exe`.
3. **Klistra in den nya adressen i din AI-app.** DevSpace 2.x hade ingen hemlig sökväg, så adressen i din AI-app slutar med `/mcp` och fungerar inte längre via tunneln. Kopiera den nya **MCP-serverns adress** från fönstret (den slutar med `/mcp/<secret>`) och ersätt den gamla adressen i din AI-app: ta bort den gamla kopplingen och lägg till en ny med denna adress.

Dina inställningar följer med: vid första starten läser DevSpace 3 en gång den gamla `.devspace\config.json` (mappar, port, åtkomstläge, tunnel, ngrok-domän) och skriver `devspace.toml`. Mappen `tools` (`ngrok.exe`, `cloudflared.exe`) används som tidigare. Om du använder en permanent Cloudflare-adress, peka den på den nya tunnelporten (se [Tunnlar](#tunnlar-och-deras-ordning)).

## Fönstret

**Översikt** visar:

- **MCP-serverns adress**: den offentliga adressen med den hemliga sökvägen. Den är dold tills du klickar på **Visa**; **Kopiera** kopierar den;
- den **Tunnel** som används och dess status;
- **Lokal adress** (`http://127.0.0.1:7676/mcp`) och inställningsfilen;
- **Starta**, **Stoppa** och **Starta om**, samt **Hur ansluter jag?**;
- **Logg**: en rad för varje verktygsanrop som AI:n gör (vad, var, resultatet och tiden), plus anslutningsmeddelanden och fel. Filtrera den med Alla / Verktyg / Anslutning / Fel, eller sök i den.

![Så ansluter du](../docs/img/en-help.png)

Om en annan DevSpace redan körs på samma port (till exempel konsolversionen), säger fönstret det och erbjuder **Ta över** eller **Endast visning**.

DevSpace kan starta tillsammans med Windows (en genväg i mappen Autostart) och kan ligga i aktivitetsfältets meddelandeyta. Ikonen i meddelandeytan visar statusen, och dess meny har Visa, Kopiera adress, Starta om och Avsluta.

## Inställningar

![Inställningar](../docs/img/en-settings-dark.png)

| Avsnitt | Vad du ställer in |
|---|---|
| Lokal adress | Lyssningsadress (`127.0.0.1` = bara den här datorn, rekommenderas) och port (standard `7676`). |
| Mappar | Projektmappar som AI:n får öppna; den första är standard. **Åtkomst utanför projektet**: Hela datorn (standard), Angivna mappar eller Endast projekt. |
| Utseende och språk | 47 språk (eller Windows-språket), Ljust, Mörkt eller System tema, hur detaljerad loggen är. |
| Starta | Starta servern och tunneln när fönstret öppnas (standard på); starta med Windows; behåll ikonen i meddelandeytan. |
| Tunnel | Tunnelordningen, ngrok-domänen och sökvägen till `ngrok.exe`, en permanent Cloudflare-adress och dess token, den hemliga sökvägen. |
| Uppdateringar | Sök efter uppdateringar, och om den ska kontrollera vid start (högst en gång per dag). |
| Återställ | **Återställ standardinställningar**: den nuvarande filen sparas som `devspace.toml.bak-<date-time>`, och den hemliga sökvägen behålls om du inte ber om en ny. Varje avsnitt har också en egen länk **Återställ standardvärden**. |

Ändringar sparas med **Spara**. Vissa av dem (port, tunnel) gäller efter **Starta om**; fönstret talar om när det behövs.

## Tunnlar och deras ordning

AI-appen körs i molnet, så den behöver en offentlig HTTPS-adress som leder till din dator. DevSpace provar tunnlarna från toppen av listan och använder den första som fungerar:

![Tunnelordning](../docs/img/en-tunnels-dark.png)

| Tunnel | Adress | Vad den kräver |
|---|---|---|
| Permanent Cloudflare-adress | Ditt eget värdnamn, ändras aldrig | En domän på Cloudflare och en tunneltoken från Cloudflare Zero Trust; `cloudflared.exe` i `tools`. I Cloudflare, ställ in tunnelns tjänst på `http://127.0.0.1:7677` (den lokala porten + 1). |
| **ngrok (rekommenderas)** | Din gratis statiska domän, ändras aldrig | Ett gratis ngrok-konto, `ngrok.exe` i `tools`, authtoken sparad med `ngrok config add-authtoken`, och domänen i Inställningar. |
| Snabb Cloudflare-tunnel | Slumpmässig, ny vid varje start | `cloudflared.exe` i `tools`. Inget konto. |
| pinggy | Slumpmässig, ny vid varje start | `ssh.exe` (inbyggt i Windows). Inget konto; gratissessioner har tidsbegränsning. |

En stabil adress är viktig: med en slumpmässig måste du klistra in den nya adressen i din AI-app efter varje omstart. Därför rekommenderas ngrok med en gratis statisk domän. Avmarkera en tunnel för att hoppa över den, använd pilarna för att ändra ordningen, eller ställ in `provider = 'off'` i `devspace.toml` för att hålla DevSpace enbart lokal.

När tunneln bryts (viloläge, nätverksbyte, leverantörens gräns) märker DevSpace det och ansluter igen, och växlar vid behov till nästa tunnel.

## Ansluta ChatGPT, Claude och Gemini

Kopiera **MCP-serverns adress** från fönstret. Den ser ut så här: `https://name.ngrok-free.app/mcp/<secret>`. Lägg till den i din AI-app som en fjärr-MCP-server. DevSpace använder transporten Streamable HTTP och behöver ingen inloggning (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → aktivera Developer mode, sedan Create → klistra in adressen → Authentication: none.
- **Claude** (claude.ai eller skrivbordsappen): Settings → Connectors → Add custom connector → klistra in adressen.
- **Gemini**: Gemini CLI ansluter till MCP-servrar (`"httpUrl"` i dess `settings.json`). Gemini-webbappen hade inga egna kopplingar när detta skrevs.

DevSpace har testats med ChatGPT. Claude och Gemini följer samma MCP-standard men har ännu inte testats med DevSpace.

Menynamnen i AI-apparna kan skilja sig åt beroende på version och språk.

## Vad AI:n kan göra

AI:n öppnar en av dina projektmappar som arbetsyta och använder sedan dessa verktyg:

| Verktyg | Vad det gör |
|---|---|
| `open_workspace`, `open_default_workspace` | Öppnar en projektmapp (och läser dess `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Läser filer, skriver dem, ändrar delar av dem. |
| `mkdir`, `move`, `ls` | Skapar mappar, flyttar eller byter namn, listar. |
| `grep`, `glob` | Söker i innehåll och filnamn. |
| `bash`, `bash_jobs` | Kör kommandon (PowerShell som standard; cmd, pwsh eller bash om du väljer det), även långa i bakgrunden, som du kan stoppa från fönstret. |

## Säkerhet

- **Den hemliga sökvägen.** Den offentliga adressen slutar med `/mcp/<secret>`. Förfrågningar genom tunneln utan den får `404`. Det håller utomstående som hittar tunneladressen borta. Behandla hela adressen som ett lösenord. Om den läcker, klicka på **Skapa ny** i Inställningar och klistra in den nya adressen i din AI-app.
- **Åtkomst till hela disken är standard.** Med "Hela datorn" kan AI:n läsa och skriva i vilken mapp som helst på dina enheter, inte bara i det öppna projektet. Lagringsplatser för inloggningsuppgifter (SSH-nycklar, webbläsarlösenord och liknande) och DevSpace egna inställningar är alltid blockerade. För att begränsa åtkomsten, välj **Angivna mappar** eller **Endast projekt**. Varje åtkomst utanför projektet loggas i `.devspace-state\outside-access.log`. Det innebär också att AI:n kan ändra de program som DevSpace startar (till exempel `tools\ngrok.exe`) och köra kommandon med dina användarrättigheter, så använd det bara med AI-appar och chattar du litar på.
- **Tunneltrafik har en egen port.** Tunnlarna vidarebefordrar till en separat port på `127.0.0.1` (den lokala porten + 1, `7677` som standard). Allt som kommer dit räknas som kommande från internet och kräver den hemliga sökvägen, oavsett vilka rubriker det har. Den lokala porten svarar bara program på den här datorn; förfrågningar från tunnelprogram med vidarebefordringsrubriker eller med en upprepad `Host`-rubrik avvisas eller behandlas som fjärr. Den här porten flyttar aldrig sig själv: om den är upptagen startar DevSpace inte och anger vilket program som använder den. Fönstret och konsolen visar tunnelporten.
- **DevSpace egna hemligheter är blockerade.** `devspace.toml` och alla kopior av den (till exempel `devspace.toml.bak-...`), mappen `.devspace-state` och `cloudflare-tunnel.json` kan inte läsas eller ändras via filverktygen, i någon mapp och i något åtkomstläge.
- **Att stänga av den hemliga sökvägen** med en konfigurerad tunnel kräver bekräftelse, och fönstret visar en röd varning så länge den är avstängd.
- **Kommandon körs som du.** Verktyget `bash` kör kommandon med rättigheterna för ditt Windows-konto. Anslut bara AI-appar du litar på, och håll koll på loggen.
- **Endast lokalt.** Med `provider = 'off'` går ingenting att nå utifrån; servern lyssnar på `127.0.0.1`.

## Uppdateringar

**Inställningar → Uppdateringar → Sök efter uppdateringar** kollar [GitHub-utgåvorna](https://github.com/snakex21/devspace-go/releases) för det här arkivet. Med "Sök när DevSpace startar (högst en gång per dag)" på (standard) kollar den högst en gång per dag och talar bara om det; inget installeras utan ditt klick.

**Ladda ner och installera** laddar ner `devspace-gui.exe`, `devspace.exe` och `SHA256SUMS` och kontrollerar båda filerna mot kontrollsummorna. Om en summa inte stämmer ändras inget. Därefter stänger DevSpace, ersätter sina filer, sparar de föregående som `.old` och startar om. **Nyheter** visar versionsanteckningarna. **Återställ föregående version** återställer `.old`-filerna.

Din `devspace.toml` och mappen `.devspace-state` berörs inte av en uppdatering. På Linux och macOS finns ingen automatisk uppdatering: ladda ner det nya paketet från Releases.

## Felsökning

| Problem | Vad du ska göra |
|---|---|
| "Port 7676 is in use" | Ett annat program använder porten. Fönstret anger vilket; välj en annan port i Inställningar, eller stäng det andra programmet. Om det är en annan DevSpace, använd Ta över. |
| Tunneln startar inte | Kontrollera loggen (filtret Anslutning). För ngrok: finns `ngrok.exe` i `tools`, är authtoken sparad, är domänen rätt? DevSpace provar då nästa tunnel. |
| AI-appen kan inte ansluta | Kopiera adressen igen (den måste sluta med din hemliga sökväg), kontrollera att statusen är "Körs" och att tunneln visar "ngrok — fungerar". Med en slumpmässig tunnel ändras adressen vid varje start. |
| Adressen ändrades efter en omstart | Använd en stabil tunnel: ngrok med en statisk domän eller en permanent Cloudflare-adress. |
| Inställningarna blev fel | Inställningar → Återställ → Återställ standardinställningar. Den gamla filen finns kvar som `devspace.toml.bak-...`. |
| DevSpace kraschade | Den startar om av sig själv och visar en kort rapport nästa gång. Hela loggen finns i `.devspace-state\logs`. |

## Bygga från källkod

DevSpace 3 är skrivet i [Zig](https://ziglang.org) 0.15.2 och har inga andra beroenden.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` kör den fastlåsta kompilatorn från `tools\` (se [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- och motståndskraftstesterna finns i `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) och [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskriver designen och testresultaten.

Versioner före 3.0 skrevs i Go. Den koden finns i git-historiken (taggen eller committen före bytet); DevSpace 3 läser en gång den gamla `.devspace\config.json` och skriver `devspace.toml` från den.

Se [NOTICE.md](../NOTICE.md) för licenser för medföljande delar.
