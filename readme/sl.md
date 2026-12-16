# DevSpace

**Naj ChatGPT, Claude ali druga aplikacija AI delajo s projekti na vašem računalniku.**

DevSpace je majhen lokalni strežnik MCP za Windows (z oknom) in za Linux in macOS (konzolni program, eksperimentalno). Vaša aplikacija AI se nanj poveže prek javnega tunela in nato lahko bere, išče, ureja in zaganja kodo v vaših lokalnih mapah. Datoteke ostanejo na vašem računalniku, nič pa se ne naloži v dodatno storitev: DevSpace samo odpre tunel in odgovarja na zahteve aplikacije AI.

![Okno DevSpace, zagnano](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [drugi jeziki](../README.md)

## Vsebina

- [Hitri začetek](#hitri-začetek)
- [Linux in macOS (eksperimentalno)](#linux-in-macos-eksperimentalno)
- [Nadgradnja iz DevSpace 2.x](#nadgradnja-iz-devspace-2x)
- [Okno](#okno)
- [Nastavitve](#nastavitve)
- [Tuneli in njihov vrstni red](#tuneli-in-njihov-vrstni-red)
- [Povezovanje ChatGPT, Claude in Gemini](#povezovanje-chatgpt-claude-in-gemini)
- [Kaj lahko počne AI](#kaj-lahko-počne-ai)
- [Varnost](#varnost)
- [Posodobitve](#posodobitve)
- [Odpravljanje težav](#odpravljanje-težav)
- [Gradnja iz izvorne kode](#gradnja-iz-izvorne-kode)

## Hitri začetek

1. Prenesite `devspace-gui.exe` iz [Releases](https://github.com/snakex21/devspace-go/releases) in ga shranite v svojo mapo, na primer `C:\DevSpace`. `devspace.exe` je isti strežnik brez okna, za konzolo.
2. Za stabilen javni naslov ustvarite brezplačen račun na [ngrok](https://ngrok.com). Datoteko `ngrok.exe` shranite v mapo `tools` poleg DevSpace, enkrat zaženite `ngrok config add-authtoken <your token>` in iz nadzorne plošče ngrok skopirajte svojo brezplačno statično domeno (na primer `name.ngrok-free.app`).
3. Dvokliknite `devspace-gui.exe`. Ob prvem zagonu poleg sebe zapiše komentirano datoteko `devspace.toml` ter zažene strežnik in tunel.
4. V razdelku **Nastavitve** dodajte mape svojih projektov in prilepite domeno ngrok, nato kliknite **Shrani** in **Znova zaženi**.
5. Kliknite **Kopiraj** poleg »Naslov strežnika MCP« in ta naslov dodajte v svojo aplikacijo AI (glejte [Povezovanje](#povezovanje-chatgpt-claude-in-gemini)).

Namestitveni program in ukazna vrstica nista potrebna. Vse nastavitve so v oknu in v `devspace.toml`; oboje je vedno usklajeno.

## Linux in macOS (eksperimentalno)

Od različice 3.1 ima vsaka izdaja tudi konzolne pakete: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) in `devspace-macos-x64.tar.gz` (Intel). Gre za isti strežnik z enakimi orodji in tuneli kot `devspace.exe`, le brez okna: nastavitve so v `devspace.toml`. Ti paketi se na GitHubu samodejno gradijo in preizkušajo, vendar so bili na pravih računalnikih doslej malo uporabljeni, zato prosimo, da poročate o težavah.

1. Prenesite paket za svoj sistem in `SHA256SUMS` iz [Releases](https://github.com/snakex21/devspace-go/releases), preverite ju (`sha256sum -c SHA256SUMS --ignore-missing`, na macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) in ju razpakirajte: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` in, če je orodje za razpakiranje izgubilo dovoljenja, `chmod +x devspace`. Na macOS program ni notariziran; če ga macOS noče odpreti, zaženite `xattr -d com.apple.quarantine devspace` (samo za datoteko, katere vsoto ste preverili).
3. Zaženite `./devspace`. Ob prvem zagonu zapiše komentirano datoteko `devspace.toml` v `~/.config/devspace/` v Linuxu (ali `$XDG_CONFIG_HOME/devspace`, če je nastavljeno) oziroma v `~/Library/Application Support/DevSpace/` na macOS, stanje pa v `.devspace-state` poleg nje, in zažene strežnik ter tunel. Za prenosno namestitev dajte `devspace.toml` poleg programa: uporabi se ta mapa. `--config DATOTEKA` izbere drugo datoteko.
4. Programi za tunel: namestite `ngrok` ali `cloudflared` (v `PATH`) ali ju shranite v mapo `tools` poleg programa ali poleg `devspace.toml`; pinggy uporablja `ssh` (OpenSSH).
5. Uredite `devspace.toml` (mape projektov pod `[workspaces]`, domena ngrok pod `[tunnel.ngrok]`), nato DevSpace ustavite s Ctrl+C in ga znova zaženite. Naslov strežnika MCP iz okvirja v konzoli kopirajte v svojo aplikacijo AI (glejte [Povezovanje](#povezovanje-chatgpt-claude-in-gemini)).

Kaj se razlikuje od Windows:

- Orodje `bash` zažene vašo prijavno lupino `bash -l` (ali `sh`, če bash ni na voljo); PowerShell 7 (`pwsh`) z `shell = 'powershell'`.
- Poln dostop blokira tudi zbirke ključev (`~/Library/Keychains`, `~/.local/share/keyrings`), profile brskalnikov in lastno mapo nastavitev DevSpace. `devspace.toml` in datoteke stanja lahko berete samo vi.
- Ko se ukaz ustavi, se ustavi vse, kar je zagnal, razen programov, ki namerno zapustijo njegovo sejo (demoni, `setsid`).
- Ni samodejnih posodobitev: prenesite nov paket in zamenjajte program.
- Zagon ob zagonu sistema ni vgrajen. Če ga želite, v Linuxu uporabite uporabniško storitev systemd (`~/.config/systemd/user/devspace.service` z `ExecStart=/pot/do/devspace` in `Restart=on-failure`, nato `systemctl --user enable --now devspace`), na macOS pa LaunchAgent z `KeepAlive`.

## Nadgradnja iz DevSpace 2.x

**DevSpace 3.0.0 je bil samo za Windows.** Od različice 3.1 imata Linux in macOS zgoraj opisane konzolne pakete (eksperimentalno); tam lahko še naprej uporabljate DevSpace 2.x.

1. Zaprite DevSpace 2.x.
2. Datoteki `devspace-gui.exe` (in `devspace.exe`, če uporabljate konzolo) premestite v mapo starega DevSpace ali v novo mapo in dvokliknite `devspace-gui.exe`.
3. **Prilepite novi naslov v svojo aplikacijo AI.** DevSpace 2.x ni imel skrite poti, zato se naslov v aplikaciji AI konča z `/mcp` in prek tunela ne bo več deloval. Iz okna skopirajte novi **Naslov strežnika MCP** (konča se z `/mcp/<secret>`) in zamenjajte stari naslov v aplikaciji AI: odstranite stari konektor in dodajte novega s tem naslovom.

Vaše nastavitve se ohranijo: ob prvem zagonu DevSpace 3 enkrat prebere stari `.devspace\config.json` (mape, vrata, način dostopa, tunel, domeno ngrok) in zapiše `devspace.toml`. Mapa `tools` (`ngrok.exe`, `cloudflared.exe`) se uporablja kot prej. Če uporabljate trajni naslov Cloudflare, ga usmerite na novo vrata tunela (glejte [Tuneli](#tuneli-in-njihov-vrstni-red)).

## Okno

**Pregled** prikazuje:

- **Naslov strežnika MCP**: javni naslov s skrito potjo. Skrit je, dokler ne kliknete **Prikaži**; **Kopiraj** ga kopira;
- uporabljeni **Tunel** in njegovo stanje;
- **Lokalni naslov** (`http://127.0.0.1:7676/mcp`) in datoteko nastavitev;
- **Zaženi**, **Ustavi** in **Znova zaženi** ter **Kako se povezati?**;
- **Dnevnik**: po ena vrstica za vsak klic orodja, ki ga naredi AI (kaj, kje, rezultat in čas), ter sporočila o povezavi in napake. Filtrirate ga z Vse / Orodja / Povezava / Napake ali po njem iščete.

![Kako se povezati](../docs/img/en-help.png)

Če na istih vratih že teče drug DevSpace (na primer različica za konzolo), okno to sporoči in ponudi **Prevzemi** ali **Samo ogled**.

DevSpace se lahko zažene skupaj z Windows (bližnjica v mapi Zagon) in lahko živi v območju za obvestila. Ikona v območju za obvestila kaže stanje, njen meni pa ima Pokaži, Kopiraj naslov, Ponovno zaženi in Izhod.

## Nastavitve

![Nastavitve](../docs/img/en-settings-dark.png)

| Razdelek | Kaj nastavite |
|---|---|
| Lokalni naslov | Naslov poslušanja (`127.0.0.1` = samo ta računalnik, priporočeno) in vrata (privzeto `7676`). |
| Mape | Mape projektov, ki jih AI lahko odpre; prva je privzeta. **Dostop izven projekta**: Ves računalnik (privzeto), Navedene mape ali Samo projekt. |
| Videz in jezik | 47 jezikov (ali jezik Windows), tema Svetla, Temna ali Sistemska, podrobnost dnevnika. |
| Zaženi | Zaženi strežnik in tunel, ko se odpre okno (privzeto vklopljeno); zaženi skupaj z Windows; ohrani ikono v območju za obvestila. |
| Tunel | Vrstni red tunelov, domena ngrok in pot do `ngrok.exe`, trajni naslov Cloudflare in njegov žeton, skrita pot. |
| Posodobitve | Preveri posodobitve in ali naj preverja ob zagonu (največ enkrat na dan). |
| Obnovi | **Obnovi privzete nastavitve**: trenutna datoteka se ohrani kot `devspace.toml.bak-<date-time>`, skrita pot pa ostane, razen če zahtevate novo. Vsak razdelek ima tudi svojo povezavo **Obnovi privzeto**. |

Spremembe shranite s **Shrani**. Nekatere (vrata, tunel) začnejo veljati po **Znova zaženi**; okno vas o tem obvesti.

## Tuneli in njihov vrstni red

Aplikacija AI teče v oblaku, zato potrebuje javni naslov HTTPS, ki vodi do vašega računalnika. DevSpace preizkusi tunele od zgoraj navzdol in uporabi prvega, ki deluje:

![Vrstni red tunelov](../docs/img/en-tunnels-dark.png)

| Tunel | Naslov | Kaj potrebuje |
|---|---|---|
| Trajni naslov Cloudflare | Vaše lastno ime gostitelja, nikoli se ne spremeni | Domena na Cloudflare in žeton tunela iz Cloudflare Zero Trust; `cloudflared.exe` v `tools`. V Cloudflare nastavite storitev tunela na `http://127.0.0.1:7677` (lokalna vrata + 1). |
| **ngrok (priporočeno)** | Vaša brezplačna statična domena, nikoli se ne spremeni | Brezplačen račun ngrok, `ngrok.exe` v `tools`, authtoken, shranjen z `ngrok config add-authtoken`, in domena v Nastavitve. |
| Hitri tunel Cloudflare | Naključen, nov ob vsakem zagonu | `cloudflared.exe` v `tools`. Brez računa. |
| pinggy | Naključen, nov ob vsakem zagonu | `ssh.exe` (vgrajen v Windows). Brez računa; brezplačne seje so časovno omejene. |

Stabilen naslov je pomemben: pri naključnem morate po vsakem ponovnem zagonu v aplikacijo AI prilepiti nov naslov. Zato je priporočen ngrok z brezplačno statično domeno. Tunel preskočite tako, da odznačite možnost, vrstni red spremenite s puščicami, ali v `devspace.toml` nastavite `provider = 'off'`, da DevSpace deluje samo lokalno.

Ko se tunel prekine (spanje, sprememba omrežja, omejitev ponudnika), DevSpace to opazi in se ponovno poveže, po potrebi pa preklopi na naslednji tunel.

## Povezovanje ChatGPT, Claude in Gemini

Iz okna kopirajte **Naslov strežnika MCP**. Videti je tako: `https://name.ngrok-free.app/mcp/<secret>`. Dodajte ga v svojo aplikacijo AI kot oddaljen strežnik MCP. DevSpace uporablja prenos Streamable HTTP in ne zahteva prijave (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → vklopite Developer mode, nato Create → prilepite naslov → Authentication: none.
- **Claude** (claude.ai ali namizna aplikacija): Settings → Connectors → Add custom connector → prilepite naslov.
- **Gemini**: Gemini CLI se povezuje s strežniki MCP (`"httpUrl"` v njegovi datoteki `settings.json`). Spletna aplikacija Gemini ob pisanju teh navodil ni podpirala lastnih konektorjev.

DevSpace je bil preizkušen s ChatGPT. Claude in Gemini sledita istemu standardu MCP, vendar še nista bila preizkušena z DevSpace.

Imena menijev v aplikacijah AI se lahko razlikujejo glede na različico in jezik.

## Kaj lahko počne AI

AI odpre eno od vaših projektnih map kot delovni prostor in nato uporablja ta orodja:

| Orodje | Kaj počne |
|---|---|
| `open_workspace`, `open_default_workspace` | Odpre projektno mapo (in prebere njeno datoteko `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Bere datoteke, jih zapisuje, spreminja njihove dele. |
| `mkdir`, `move`, `ls` | Ustvarja mape, premika ali preimenuje, izpisuje seznam. |
| `grep`, `glob` | Išče po vsebini in imenih datotek. |
| `bash`, `bash_jobs` | Zaganja ukaze (privzeto PowerShell; cmd, pwsh ali bash, če izberete), tudi dolge v ozadju, ki jih lahko ustavite iz okna. |

## Varnost

- **Skrita pot.** Javni naslov se konča z `/mcp/<secret>`. Zahteve prek tunela brez nje dobijo `404`. Tako so tujci, ki najdejo naslov tunela, zunaj. Celoten naslov obravnavajte kot geslo. Če uide, kliknite **Ustvari novo** v Nastavitve in v aplikacijo AI prilepite novi naslov.
- **Dostop do celotnega diska je privzet.** Pri »Ves računalnik« lahko AI bere in piše v katero koli mapo na vaših diskih, ne samo v odprt projekt. Shrambe poverilnic (ključi SSH, gesla brskalnika in podobno) ter lastne nastavitve DevSpace so vedno zaklenjene. Če želite dostop omejiti, izberite **Navedene mape** ali **Samo projekt**. Vsak dostop zunaj projekta se zabeleži v `.devspace-state\outside-access.log`. To tudi pomeni, da lahko AI spremeni programe, ki jih DevSpace zažene (na primer `tools\ngrok.exe`), in zaganja ukaze z vašimi uporabniškimi pravicami, zato ga uporabljajte samo z aplikacijami AI in klepeti, ki jim zaupate.
- **Promet tunela ima svoja vrata.** Tuneli preusmerjajo na ločena vrata na `127.0.0.1` (lokalna vrata + 1, privzeto `7677`). Vse, kar tja pride, se šteje kot prihod z interneta in zahteva skrito pot, ne glede na glave. Lokalna vrata odgovarjajo samo programom na tem računalniku; zahteve programov tunela z glavami za posredovanje ali s ponovljeno glavo `Host` so zavrnjene ali obravnavane kot oddaljene. Ta vrata se nikoli sama ne premaknejo: če so zasedena, se DevSpace ne zažene in navede program, ki jih uporablja. Okno in konzola prikazujeta vrata predora.
- **Lastne skrivnosti DevSpace so zaklenjene.** `devspace.toml` in vsaka njegova kopija (na primer `devspace.toml.bak-...`), mapa `.devspace-state` in `cloudflare-tunnel.json` ni mogoče brati ali spreminjati prek datotečnih orodij, v nobeni mapi in v nobenem načinu dostopa.
- **Izklop skrite poti** ob nastavljenem tunelu zahteva potrditev, okno pa prikazuje rdeče opozorilo, dokler je izklopljena.
- **Ukazi tečejo z vašimi pravicami.** Orodje `bash` zažene ukaze s pravicami vašega računa Windows. Povežite samo aplikacije AI, ki jim zaupate, in spremljajte dnevnik.
- **Samo lokalno.** Pri `provider = 'off'` nič ni dosegljivo od zunaj; strežnik posluša na `127.0.0.1`.

## Posodobitve

**Nastavitve → Posodobitve → Preveri posodobitve** preveri [izdaje na GitHubu](https://github.com/snakex21/devspace-go/releases) tega repozitorija. Ob vklopljeni možnosti »Preveri ob zagonu programa DevSpace (največ enkrat na dan)« (privzeto) preverja največ enkrat na dan in samo obvesti; brez vašega klika se nič ne namesti.

**Prenesi in namesti** prenese `devspace-gui.exe`, `devspace.exe` in `SHA256SUMS` ter obe datoteki preveri s kontrolnimi vsotami. Če se vsota ne ujema, se nič ne spremeni. Nato se DevSpace zapre, zamenja svoje datoteke, prejšnje ohrani kot `.old` in se znova zažene. **Kaj je novega** prikaže opombe k izdaji. **Obnovi prejšnjo različico** povrne datoteke `.old`.

Vaše datoteke `devspace.toml` in mapa `.devspace-state` se ob posodobitvi ne spremenijo. V Linuxu in macOS ni samodejne posodobitve: prenesite novi paket iz Releases.

## Odpravljanje težav

| Težava | Kaj storiti |
|---|---|
| „Port 7676 is in use“ | Vrata uporablja drug program. Okno ga poimenuje; v Nastavitve izberite druga vrata ali zaprite drug program. Če gre za drug DevSpace, uporabite Prevzemi. |
| Tunel se ne zažene | Preverite dnevnik (filter Povezava). Za ngrok: ali je `ngrok.exe` v `tools`, je authtoken shranjen, je domena pravilna? DevSpace nato poskusi naslednji tunel. |
| Aplikacija AI se ne more povezati | Naslov znova skopirajte (mora se končati s skrito potjo), preverite, ali je stanje »Deluje« in ali tunel kaže »ngrok — deluje«. Pri naključnem tunelu se naslov ob vsakem zagonu spremeni. |
| Naslov se je po ponovnem zagonu spremenil | Uporabite stabilen tunel: ngrok s statično domeno ali trajni naslov Cloudflare. |
| Nastavitve so se pokvarile | Nastavitve → Obnovi → Obnovi privzete nastavitve. Stara datoteka ostane kot `devspace.toml.bak-...`. |
| DevSpace se je zrušil | Samodejno se znova zažene in naslednjič pokaže kratko poročilo. Celoten dnevnik je v `.devspace-state\logs`. |

## Gradnja iz izvorne kode

DevSpace 3 je napisan v [Zig](https://ziglang.org) 0.15.2 in nima drugih odvisnosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` zažene pripet prevajalnik iz `tools\` (glejte [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testi GUI in odpornosti so v `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) in [docs/RESILIENCE.md](../docs/RESILIENCE.md) opisujejo zasnovo in rezultate testov.

Različice pred 3.0 so bile napisane v Go. Ta koda je v zgodovini gita (oznaka ali commit pred preklopom); DevSpace 3 enkrat prebere njihovo stari `.devspace\config.json` in iz njega zapiše `devspace.toml`.

Licence vključenih delov so v [NOTICE.md](../NOTICE.md).
