# DevSpace

**Naj ChatGPT, Claude ali druga aplikacija UI dela v projektih na vašem računalniku z Windows.**

DevSpace je majhen lokalni strežnik MCP za Windows. Vaša aplikacija UI se nanj poveže prek javnega tunela in nato lahko bere, išče, ureja in zaganja kodo v vaših lokalnih mapah. Datoteke ostanejo na vašem računalniku, nič se ne naloži v dodatno storitev: DevSpace le odpre tunel in odgovarja na zahteve aplikacije UI.

![Okno DevSpace, zagnano](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [drugi jeziki](../README.md)

## Vsebina

- [Hitri začetek](#hitri-začetek)
- [Okno](#okno)
- [Nastavitve](#nastavitve)
- [Tuneli in njihov vrstni red](#tuneli-in-njihov-vrstni-red)
- [Povezovanje ChatGPT, Claude in Gemini](#povezovanje-chatgpt-claude-in-gemini)
- [Kaj zmore UI](#kaj-zmore-ui)
- [Varnost](#varnost)
- [Posodobitve](#posodobitve)
- [Odpravljanje težav](#odpravljanje-težav)
- [Gradnja iz izvorne kode](#gradnja-iz-izvorne-kode)

## Hitri začetek

1. Prenesite `devspace-gui.exe` iz [Releases](https://github.com/snakex21/devspace-go/releases) in ga shranite v svojo mapo, na primer `C:\DevSpace`. `devspace.exe` je isti strežnik brez okna, za konzolo.
2. Za stabilen javni naslov si ustvarite brezplačen račun na [ngrok](https://ngrok.com). Datoteko `ngrok.exe` shranite v mapo `tools` poleg DevSpace, enkrat zaženite `ngrok config add-authtoken <vaš žeton>` in iz nadzorne plošče ngrok skopirajte svojo brezplačno statično domeno (na primer `name.ngrok-free.app`).
3. Dvokliknite `devspace-gui.exe`. Ob prvem zagonu poleg sebe zapiše komentirano datoteko `devspace.toml` ter zažene strežnik in tunel.
4. V **Nastavitve** dodajte mape svojih projektov in prilepite domeno ngrok, nato kliknite **Shrani** in **Znova zaženi**.
5. Kliknite **Kopiraj** poleg »Naslov strežnika MCP« in ta naslov dodajte v svojo aplikacijo UI (glejte [Povezovanje](#povezovanje-chatgpt-claude-in-gemini)).

Namestitveni program in ukazna vrstica nista potrebna. Vse nastavitve so v oknu in v datoteki `devspace.toml`; obe ostaneta usklajeni.

## Okno

**Pregled** prikazuje:

- **Naslov strežnika MCP**: javni naslov s skrito potjo. Skrit je, dokler ne kliknete **Prikaži**; **Kopiraj** ga kopira;
- **Tunel** v uporabi in njegovo stanje;
- **Lokalni naslov** (`http://127.0.0.1:7676/mcp`) in datoteko z nastavitvami;
- **Zaženi**, **Ustavi** in **Znova zaženi**, ter **Kako se povezati?**;
- **Dnevnik**: po eno vrstico za vsak klic orodja, ki ga naredi UI (kaj, kje, rezultat in čas), ter sporočila o povezavi in napake. Filtrirate ga z Vse / Orodja / Povezava / Napake ali ga iščete.

![Kako se povezati](../docs/img/en-help.png)

Če na istih vratih že teče drug DevSpace (na primer konzolna različica), okno to sporoči in ponudi **Prevzemi** ali **Samo ogled**.

DevSpace se lahko zažene skupaj z Windows (bližnjica v mapi Startup) in lahko ostane v obvestilnem območju. Ikona v njem prikazuje stanje, njen meni pa ima Pokaži, Kopiraj naslov, Ponovno zaženi in Izhod.

## Nastavitve

![Nastavitve](../docs/img/en-settings-dark.png)

| Razdelek | Kaj nastavite |
|---|---|
| Lokalni naslov | Naslov poslušanja (`127.0.0.1` = samo ta računalnik, priporočeno) in vrata (privzeto `7676`). |
| Mape | Mape projektov, ki jih UI sme odpreti; prva je privzeta. **Dostop izven projekta**: Ves računalnik (privzeto), Navedene mape ali Samo projekt. |
| Videz in jezik | 48 jezikov (ali jezik Windows), tema Svetla, Temna ali Sistemska, podrobnost dnevnika. |
| Zaženi | Zagon strežnika in tunela ob odprtju okna (privzeto vklopljeno); zagon s Windows; ikona ostane v obvestilnem območju. |
| Tunel | Vrstni red tunelov, domena ngrok in pot do `ngrok.exe`, trajni naslov Cloudflare in njegov žeton, skrita pot. |
| Posodobitve | Preveri posodobitve in ali preverja ob zagonu (največ enkrat na dan). |
| Obnovi | **Obnovi privzete nastavitve**: trenutna datoteka se ohrani kot `devspace.toml.bak-<datum-čas>`, skrita pot pa ostane, razen če zahtevate novo. Vsak razdelek ima tudi svojo povezavo **Obnovi privzeto**. |

Spremembe shranite s **Shrani**. Nekatere (vrata, tunel) začnejo veljati po **Znova zaženi**; okno vas o tem obvesti.

## Tuneli in njihov vrstni red

Aplikacija UI teče v oblaku, zato potrebuje javni naslov HTTPS, ki vodi do vašega računalnika. DevSpace preizkuša tunele od vrha seznama navzdol in uporabi prvega, ki deluje:

![Vrstni red tunelov](../docs/img/en-tunnels-dark.png)

| Tunel | Naslov | Kaj potrebuje |
|---|---|---|
| Trajni naslov Cloudflare | Vaše lastno ime gostitelja, se nikoli ne spremeni | Domena na Cloudflare in žeton tunela iz Cloudflare Zero Trust; `cloudflared.exe` v `tools`. |
| **ngrok (priporočeno)** | Vaša brezplačna statična domena, se nikoli ne spremeni | Brezplačen račun ngrok, `ngrok.exe` v `tools`, avtorizacijski žeton, shranjen z `ngrok config add-authtoken`, in domena v **Nastavitve**. |
| Hitri tunel Cloudflare | Naključen, ob vsakem zagonu nov | `cloudflared.exe` v `tools`. Brez računa. |
| pinggy | Naključen, ob vsakem zagonu nov | `ssh.exe` (vgrajen v Windows). Brez računa; brezplačne seje so časovno omejene. |

Stabilen naslov je pomemben: pri naključnem morate po vsakem ponovnem zagonu v aplikacijo UI prilepiti nov naslov. Zato je priporočen ngrok z brezplačno statično domeno. Tunel izključite z odstranitvijo kljukice, vrstni red spremenite s puščicami ali v `devspace.toml` nastavite `provider = 'off'`, če naj DevSpace deluje samo lokalno.

Ko se tunel prekine (spanje, sprememba omrežja, omejitev ponudnika), DevSpace to opazi in se znova poveže, po potrebi pa preklopi na naslednji tunel.

## Povezovanje ChatGPT, Claude in Gemini

Kopirajte **Naslov strežnika MCP** iz okna. Izgleda tako: `https://name.ngrok-free.app/mcp/<secret>`. Dodajte ga v svojo aplikacijo UI kot oddaljen strežnik MCP. DevSpace uporablja prenos Streamable HTTP in ne zahteva prijave (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → vklopite Developer mode, nato Create → prilepite naslov → Authentication: none.
- **Claude** (claude.ai ali namizna aplikacija): Settings → Connectors → Add custom connector → prilepite naslov.
- **Gemini**: Gemini CLI se povezuje s strežniki MCP (`"httpUrl"` v njegovi datoteki `settings.json`). Spletna aplikacija Gemini ob nastanku tega besedila ni imela lastnih konektorjev.

DevSpace je bil preizkušen s ChatGPT. Claude in Gemini sledita istemu standardu MCP, vendar z DevSpace še nista bila preizkušena.

Imena menijev v aplikacijah UI se lahko razlikujejo glede na različico in jezik.

## Kaj zmore UI

UI odpre eno od vaših projektnih map kot delovni prostor in nato uporablja ta orodja:

| Orodje | Kaj počne |
|---|---|
| `open_workspace`, `open_default_workspace` | Odpre projektno mapo (in prebere njen `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Bere datoteke, jih zapisuje, spreminja dele vsebine. |
| `mkdir`, `move`, `ls` | Ustvarja mape, premika ali preimenuje, izpisuje vsebino. |
| `grep`, `glob` | Išče po vsebini in imenih datotek. |
| `bash`, `bash_jobs` | Zaganja ukaze (privzeto PowerShell; cmd, pwsh ali bash po izbiri), tudi dolge v ozadju, ki jih lahko ustavite iz okna. |

## Varnost

- **Skrita pot.** Javni naslov se konča z `/mcp/<secret>`. Zahteve prek tunela brez nje dobijo `404`. Tako tujci, ki najdejo naslov tunela, ne pridejo noter. Celoten naslov obravnavajte kot geslo. Če pride v javnost, kliknite **Ustvari novo** v **Nastavitve** in novi naslov prilepite v aplikacijo UI.
- **Dostop do celotnega diska je privzet.** Pri »Ves računalnik« lahko UI bere in piše v katero koli mapo na vaših diskih, ne le v odprti projekt. Shrambe poverilnic (ključi SSH, gesla brskalnika in podobno) ter nastavitve samega DevSpace so vedno blokirane. Za omejitev izberite **Navedene mape** ali **Samo projekt**. Vsak dostop zunaj projekta se zabeleži v `.devspace-state\outside-access.log`.
- **Ukazi se izvajajo kot vi.** Orodje `bash` izvaja ukaze s pravicami vašega računa Windows. Povežite samo aplikacije UI, ki jim zaupate, in spremljajte dnevnik.
- **Samo lokalno.** Z `provider = 'off'` do ničesar ni dostopa od zunaj; strežnik posluša na `127.0.0.1`.

## Posodobitve

**Nastavitve → Posodobitve → Preveri posodobitve** preveri [izdaje na GitHubu](https://github.com/snakex21/devspace-go/releases) tega repozitorija. Ob vklopljeni možnosti »Preveri ob zagonu programa DevSpace (največ enkrat na dan)« (privzeto) preverja največ enkrat na dan in vas samo obvesti; brez vašega klika se nič ne namesti.

**Prenesi in namesti** prenese `devspace-gui.exe`, `devspace.exe` in `SHA256SUMS` ter obe datoteki preveri z vsotami. Če se vsota ne ujema, se nič ne spremeni. Nato se DevSpace zapre, zamenja svoje datoteke, prejšnje ohrani kot `.old` in se znova zažene. **Kaj je novega** prikaže opombe ob izdaji. **Obnovi prejšnjo različico** obnovi datoteke `.old`.

Vaša datoteka `devspace.toml` in mapa `.devspace-state` se ob posodobitvi ne spremenita.

## Odpravljanje težav

| Težava | Kaj storiti |
|---|---|
| »Port 7676 is in use« | Drug program uporablja vrata. Okno ga navede; izberite druga vrata v **Nastavitve** ali zaprite drugi program. Če gre za drug DevSpace, uporabite Prevzemi. |
| Tunel se ne zažene | Preverite dnevnik (filter Povezava). Pri ngrok: ali je `ngrok.exe` v `tools`, je avtorizacijski žeton shranjen, je domena pravilna? DevSpace nato preizkusi naslednji tunel. |
| Aplikacija UI se ne more povezati | Znova kopirajte naslov (mora se končati s skrito potjo), preverite, ali je stanje »Deluje« in ali tunel kaže »ngrok — deluje«. Pri naključnem tunelu se naslov ob vsakem zagonu spremeni. |
| Naslov se je po ponovnem zagonu spremenil | Uporabite stabilen tunel: ngrok s statično domeno ali trajni naslov Cloudflare. |
| Nastavitve so se pokvarile | **Nastavitve** → **Obnovi** → **Obnovi privzete nastavitve**. Stara datoteka ostane kot `devspace.toml.bak-...`. |
| DevSpace se je sesul | Sam se znova zažene in ob naslednjem zagonu prikaže kratko poročilo. Celoten dnevnik je v `.devspace-state\logs`. |

## Gradnja iz izvorne kode

DevSpace 3 je napisan v [Zig](https://ziglang.org) 0.15.2 in nima drugih odvisnosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe in devspace.exe
zig.cmd build test                     # enotski testi
zig.cmd build -Doptimize=ReleaseSafe   # izdajna gradnja
```

`zig.cmd` zažene pripet prevajalnik iz `tools\` (glejte [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testi grafičnega vmesnika in odpornosti so v `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) in [docs/RESILIENCE.md](../docs/RESILIENCE.md) opisujejo zasnovo in rezultate testov.

Različice pred 3.0 so bile napisane v Go. Ta koda je v zgodovini git (oznaka ali commit pred prehodom); DevSpace 3 enkrat prebere stari `.devspace\config.json` in iz njega zapiše `devspace.toml`.

Licence vgrajenih delov so v [NOTICE.md](../NOTICE.md).
