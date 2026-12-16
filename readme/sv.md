# DevSpace

**Låt ChatGPT, Claude eller en annan AI-app arbeta i projekten på din egen Windows-dator.**

DevSpace är en liten lokal MCP-server för Windows. Din AI-app ansluter till den via en offentlig tunnel och kan sedan läsa, söka, redigera och köra kod i dina lokala mappar. Filerna stannar på din dator, och inget laddas upp till en extra tjänst: DevSpace öppnar bara tunneln och svarar på AI-appens förfrågningar.

![DevSpace-fönstret, igång](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [andra språk](../README.md)

## Innehåll

- [Snabbstart](#snabbstart)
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
2. För en stabil offentlig adress, skaffa ett gratis konto hos [ngrok](https://ngrok.com). Lägg `ngrok.exe` i en mapp som heter `tools` bredvid DevSpace, kör `ngrok config add-authtoken <din token>` en gång och kopiera din gratis statiska domän (till exempel `name.ngrok-free.app`) från ngrok-instrumentpanelen.
3. Dubbelklicka på `devspace-gui.exe`. Vid första start skriver den en kommenterad `devspace.toml` bredvid sig och startar servern och tunneln.
4. Under **Inställningar** lägger du till dina projektmappar och klistrar in ngrok-domänen, klickar sedan på **Spara** och **Starta om**.
5. Klicka på **Kopiera** bredvid "MCP-serverns adress" och lägg till adressen i din AI-app (se [Anslutning](#ansluta-chatgpt-claude-och-gemini)).

Varken installationsprogram eller kommandorad behövs. Alla inställningar finns i fönstret och i `devspace.toml`; de hålls synkroniserade.

## Fönstret

**Översikt** visar:

- den **MCP-serverns adress**: den offentliga adressen med den hemliga sökvägen. Den är dold tills du klickar på **Visa**; **Kopiera** kopierar den;
- den **Tunnel** som används och dess tillstånd;
- den **Lokal adress** (`http://127.0.0.1:7676/mcp`) och inställningsfilen;
- **Starta**, **Stoppa** och **Starta om**, samt **Hur ansluter jag?**;
- **Logg**: en rad för varje verktygsanrop som AI:n gör (vad, var, resultatet och tiden), plus anslutningsmeddelanden och fel. Filtrera den med Alla / Verktyg / Anslutning / Fel, eller sök i den.

![Så ansluter du](../docs/img/en-help.png)

Om en annan DevSpace redan körs på samma port (till exempel konsolversionen) säger fönstret till det och erbjuder **Ta över** eller **Endast visning**.

DevSpace kan starta med Windows (en genväg i din Startup-mapp) och kan ligga i meddelandefältet. Ikonen där visar tillståndet, och dess meny har Visa, Kopiera adress, Starta om och Avsluta.

## Inställningar

![Inställningar](../docs/img/en-settings-dark.png)

| Avsnitt | Vad du ställer in |
|---|---|
| Lokal adress | Lyssningsadress (`127.0.0.1` = bara den här datorn, rekommenderas) och port (standard `7676`). |
| Mappar | Projektmappar som AI:n får öppna; den första är standard. **Åtkomst utanför projektet**: Hela datorn (standard), Angivna mappar eller Endast projekt. |
| Utseende och språk | 48 språk (eller Windows-språket), Ljust, Mörkt eller System-tema, hur detaljerad loggen är. |
| Starta | Starta servern och tunneln när fönstret öppnas (standard på); starta med Windows; behåll ikonen i meddelandefältet. |
| Tunnel | Tunnelordningen, ngrok-domänen och sökvägen till `ngrok.exe`, en permanent Cloudflare-adress och dess token, den hemliga sökvägen. |
| Uppdateringar | Sök efter uppdateringar, och om den ska kontrollera vid start (högst en gång om dagen). |
| Återställ | **Återställ standardinställningar**: den aktuella filen sparas som `devspace.toml.bak-<datum-tid>`, och den hemliga sökvägen finns kvar om du inte begär en ny. Varje avsnitt har också en egen länk **Återställ standardvärden**. |

Ändringar sparas med **Spara**. Vissa av dem (port, tunnel) träder i kraft efter **Starta om**; fönstret säger till när det gäller.

## Tunnlar och deras ordning

AI-appen körs i molnet, så den behöver en offentlig HTTPS-adress som leder till din dator. DevSpace provar tunnlarna från toppen av listan och använder den första som fungerar:

![Tunnelordningen](../docs/img/en-tunnels-dark.png)

| Tunnel | Adress | Vad den kräver |
|---|---|---|
| Permanent Cloudflare-adress | Ditt eget värdnamn, ändras aldrig | En domän på Cloudflare och en tunneltoken från Cloudflare Zero Trust; `cloudflared.exe` i `tools`. |
| **ngrok (rekommenderas)** | Din gratis statiska domän, ändras aldrig | Ett gratis ngrok-konto, `ngrok.exe` i `tools`, authtoken sparad med `ngrok config add-authtoken` och domänen under **Inställningar**. |
| Snabb Cloudflare-tunnel | Slumpmässig, ny vid varje start | `cloudflared.exe` i `tools`. Inget konto. |
| pinggy | Slumpmässig, ny vid varje start | `ssh.exe` (inbyggd i Windows). Inget konto; gratissessioner är tidsbegränsade. |

En stabil adress spelar roll: med en slumpmässig måste du klistra in den nya adressen i AI-appen efter varje omstart. Därför är ngrok med en gratis statisk domän det rekommenderade valet. Avmarkera en tunnel för att hoppa över den, använd pilarna för att ändra ordningen, eller ange `provider = 'off'` i `devspace.toml` för att hålla DevSpace enbart lokalt.

När tunneln bryts (viloläge, nätverksbyte, leverantörens gräns) märker DevSpace det och ansluter igen, och växlar vid behov till nästa tunnel.

## Ansluta ChatGPT, Claude och Gemini

Kopiera **MCP-serverns adress** från fönstret. Den ser ut så här: `https://name.ngrok-free.app/mcp/<secret>`. Lägg till den i din AI-app som en fjärr-MCP-server. DevSpace använder Streamable HTTP-transport och kräver ingen inloggning (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → slå på Developer mode, sedan Create → klistra in adressen → Authentication: none.
- **Claude** (claude.ai eller skrivbordsappen): Settings → Connectors → Add custom connector → klistra in adressen.
- **Gemini**: Gemini CLI ansluter till MCP-servrar (`"httpUrl"` i dess `settings.json`). Gemini-webbappen hade inga egna konnektorer när detta skrevs.

DevSpace har testats med ChatGPT. Claude och Gemini följer samma MCP-standard men har ännu inte testats med DevSpace.

Menynamnen i AI-apparna kan skilja sig åt beroende på version och språk.

## Vad AI:n kan göra

AI:n öppnar en av dina projektmappar som arbetsyta och använder sedan dessa verktyg:

| Verktyg | Vad det gör |
|---|---|
| `open_workspace`, `open_default_workspace` | Öppnar en projektmapp (och läser dess `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Läser filer, skriver dem, ändrar delar av dem. |
| `mkdir`, `move`, `ls` | Skapar mappar, flyttar eller byter namn, listar innehåll. |
| `grep`, `glob` | Söker i innehåll och filnamn. |
| `bash`, `bash_jobs` | Kör kommandon (PowerShell som standard; cmd, pwsh eller bash om du väljer det), även långa i bakgrunden, som du kan stoppa från fönstret. |

## Säkerhet

- **Den hemliga sökvägen.** Den offentliga adressen slutar med `/mcp/<secret>`. Förfrågningar genom tunneln utan den får `404`. Det håller främlingar som hittar tunneladressen ute. Behandla hela adressen som ett lösenord. Om den läcker klickar du på **Skapa ny** under **Inställningar** och klistrar in den nya adressen i AI-appen.
- **Åtkomst till hela disken är standard.** Med "Hela datorn" kan AI:n läsa och skriva i vilken mapp som helst på dina enheter, inte bara i det öppna projektet. Lagringsplatser för uppgifter (SSH-nycklar, webbläsarens lösenord och liknande) och DevSpaces egna inställningar blockeras alltid. För att begränsa åtkomsten väljer du **Angivna mappar** eller **Endast projekt**. All åtkomst utanför projektet registreras i `.devspace-state\outside-access.log`.
- **Kommandon körs som du.** Verktyget `bash` kör kommandon med rättigheterna på ditt Windows-konto. Anslut bara AI-appar du litar på, och håll koll på loggen.
- **Endast lokalt.** Med `provider = 'off'` går ingenting att nå utifrån; servern lyssnar på `127.0.0.1`.

## Uppdateringar

**Inställningar → Uppdateringar → Sök efter uppdateringar** tittar på [GitHub-utgåvorna](https://github.com/snakex21/devspace-go/releases) för det här förrådet. Med "Sök när DevSpace startar (högst en gång per dag)" på (standard) tittar den högst en gång om dagen och säger bara till; inget installeras utan att du klickar.

**Ladda ner och installera** laddar ner `devspace-gui.exe`, `devspace.exe` och `SHA256SUMS` och kontrollerar båda filerna mot summorna. Om en summa inte stämmer ändras ingenting. Därefter stängs DevSpace, filerna ersätts, de tidigare behålls som `.old` och det startar igen. **Nyheter** visar versionsanteckningarna. **Återställ föregående version** återställer `.old`-filerna.

Din `devspace.toml` och mappen `.devspace-state` berörs inte av en uppdatering.

## Felsökning

| Problem | Vad du gör |
|---|---|
| "Port 7676 is in use" | Ett annat program använder porten. Fönstret anger vilket; välj en annan port under **Inställningar**, eller stäng det andra programmet. Om det är en annan DevSpace, använd Ta över. |
| Tunneln startar inte | Kontrollera loggen (filtret Anslutning). För ngrok: finns `ngrok.exe` i `tools`, är authtoken sparad, är domänen rätt? DevSpace provar då nästa tunnel. |
| AI-appen kan inte ansluta | Kopiera adressen igen (den måste sluta med din hemliga sökväg), kontrollera att tillståndet är "Körs" och att tunneln visar "ngrok — fungerar". Med en slumpmässig tunnel ändras adressen vid varje start. |
| Adressen ändrades efter en omstart | Använd en stabil tunnel: ngrok med statisk domän eller en permanent Cloudflare-adress. |
| Inställningarna blev fel | **Inställningar** → **Återställ** → **Återställ standardinställningar**. Den gamla filen finns kvar som `devspace.toml.bak-...`. |
| DevSpace kraschade | Den startar om av sig själv och visar en kort rapport nästa gång. Hela loggen finns i `.devspace-state\logs`. |

## Bygga från källkod

DevSpace 3 är skrivet i [Zig](https://ziglang.org) 0.15.2 och har inga andra beroenden.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe och devspace.exe
zig.cmd build test                     # enhetstester
zig.cmd build -Doptimize=ReleaseSafe   # releasebygge
```

`zig.cmd` kör den fastlåsta kompilatorn från `tools\` (se [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- och motståndskraftstesterna finns i `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) och [docs/RESILIENCE.md](../docs/RESILIENCE.md) beskriver designen och testresultaten.

Versioner före 3.0 skrevs i Go. Den koden finns i git-historiken (taggen eller commit:en före bytet); DevSpace 3 läser sin gamla `.devspace\config.json` en gång och skriver `devspace.toml` utifrån den.

Se [NOTICE.md](../NOTICE.md) för licenser för medföljande delar.
