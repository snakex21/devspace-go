# DevSpace

**Laske ChatGPT-l, Claude'il või mõnel muul tehisintellekti rakendusel töötada oma arvuti projektides.**

DevSpace on väike kohalik MCP-server Windowsi jaoks (aknaga) ning Linuxi ja macOS-i jaoks (konsooliprogramm, eksperimentaalne). Teie tehisintellekti rakendus ühendub sellega avaliku tunneli kaudu ja saab seejärel lugeda, otsida, muuta ja käivitada koodi teie kohalikes kaustades. Failid jäävad teie arvutisse ning midagi ei laadita üles lisateenusesse: DevSpace avab ainult tunneli ja vastab tehisintellekti rakenduse päringutele.

![DevSpace'i aken töös](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Muud keeled](../README.md)

## Sisukord

- [Kiire algus](#kiire-algus)
- [Linux ja macOS (eksperimentaalne)](#linux-ja-macos-eksperimentaalne)
- [Uuendamine versioonilt DevSpace 2.x](#uuendamine-versioonilt-devspace-2x)
- [Aken](#aken)
- [Seaded](#seaded)
- [Tunnelid ja nende järjekord](#tunnelid-ja-nende-järjekord)
- [ChatGPT, Claude ja Gemini ühendamine](#chatgpt-claude-ja-gemini-ühendamine)
- [Mida tehisintellekt suudab](#mida-tehisintellekt-suudab)
- [Turvalisus](#turvalisus)
- [Uuendused](#uuendused)
- [Tõrkeotsing](#tõrkeotsing)
- [Ehitamine lähtekoodist](#ehitamine-lähtekoodist)

## Kiire algus

1. Laadige `devspace-gui.exe` alla lehelt [Releases](https://github.com/snakex21/devspace-go/releases) ja asetage see oma kausta, näiteks `C:\DevSpace`. `devspace.exe` on sama server ilma aknata, konsooli jaoks.
2. Püsiva avaliku aadressi saamiseks looge tasuta konto teenuses [ngrok](https://ngrok.com). Asetage `ngrok.exe` DevSpace'i kõrvale kausta `tools`, käivitage üks kord käsk `ngrok config add-authtoken <your token>` ja kopeerige oma tasuta staatiline domeen (näiteks `name.ngrok-free.app`) ngrok'i juhtpaneelilt.
3. Topeltklõpsake `devspace-gui.exe`. Esimesel käivitamisel kirjutab see enda kõrvale kommenteeritud faili `devspace.toml` ning käivitab serveri ja tunneli.
4. Lisage jaotises **Seaded** oma projektikaustad ja kleepige ngrok'i domeen, seejärel klõpsake **Salvesta** ja **Taaskäivita**.
5. Klõpsake nupul **Kopeeri** rea "MCP serveri aadress" kõrval ning lisage see aadress oma tehisintellekti rakendusse (vt [Ühendamine](#chatgpt-claude-ja-gemini-ühendamine)).

Installerit ega käsurida pole vaja. Kõik seaded on aknas ja failis `devspace.toml`; mõlemad jäävad sünkroonituks.

## Linux ja macOS (eksperimentaalne)

Versioonist 3.1 alates on igal väljaandel ka konsooli paketid: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) ja `devspace-macos-x64.tar.gz` (Intel). See on sama server samade tööriistade ja tunnelitega nagu `devspace.exe`, ainult ilma aknata: seaded on failis `devspace.toml`. Need paketid ehitatakse ja testitakse GitHubis automaatselt, kuid päris arvutites on neid veel vähe kasutatud, seega teatage palun probleemidest.

1. Laadige oma süsteemi pakett ja `SHA256SUMS` alla lehelt [Releases](https://github.com/snakex21/devspace-go/releases), kontrollige need (`sha256sum -c SHA256SUMS --ignore-missing`, macOS-is `shasum -a 256 -c SHA256SUMS --ignore-missing`) ja pakkige lahti: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` ja kui lahtipakkimise tööriist kaotas õiguse, siis `chmod +x devspace`. macOS-is ei ole programm notariseeritud; kui macOS ei lase seda avada, käivitage `xattr -d com.apple.quarantine devspace` (ainult faili puhul, mille summa olete kontrollinud).
3. Käivitage `./devspace`. Esimesel käivitamisel kirjutab see kommenteeritud faili `devspace.toml` Linuxis kausta `~/.config/devspace/` (või `$XDG_CONFIG_HOME/devspace`, kui see on määratud) või macOS-is kausta `~/Library/Application Support/DevSpace/`, olekuga kausta `.devspace-state` selle kõrval, ning käivitab serveri ja tunneli. Kaasaskantava seadistuse korral asetage `devspace.toml` programmi kõrvale: siis kasutatakse seda kausta. `--config FILE` valib teise faili.
4. Tunneliprogrammid: paigaldage `ngrok` või `cloudflared` (teie `PATH`-i) või asetage need kausta `tools` programmi või `devspace.toml`-i kõrvale; pinggy kasutab `ssh`-d (OpenSSH).
5. Muutke `devspace.toml`-i (projektikaustad jaotises `[workspaces]`, ngrok'i domeen jaotises `[tunnel.ngrok]`), seejärel peatage DevSpace klahviga Ctrl+C ja käivitage uuesti. Kopeerige MCP-serveri aadress konsooli kastist oma tehisintellekti rakendusse (vt [Ühendamine](#chatgpt-claude-ja-gemini-ühendamine)).

Mis erineb Windowsist:

- Tööriist `bash` käivitab teie sisselogimisshelli `bash -l` (või `sh`, kui bashi pole); PowerShell 7 (`pwsh`) koos `shell = 'powershell'`.
- Täielik juurdepääs blokeerib ka võtmehoidlad (`~/Library/Keychains`, `~/.local/share/keyrings`), brauserite profiilid ja DevSpace'i enda seadete kausta. `devspace.toml` ja olekufailid on loetavad ainult teile.
- Kui käsk peatatakse, peatatakse koos sellega kõik, mille see käivitas, välja arvatud programmid, mis lahkuvad selle seansist tahtlikult (deemonid, `setsid`).
- Automaatseid uuendusi ei ole: laadige uus pakett alla ja asendage programm.
- Süsteemiga koos käivitamine ei ole sisseehitatud. Kui soovite seda, kasutage Linuxis systemd kasutajateenust (`~/.config/systemd/user/devspace.service` koos `ExecStart=/tee/devspace` ja `Restart=on-failure`, seejärel `systemctl --user enable --now devspace`) või macOS-is LaunchAgenti koos `KeepAlive`-ga.

## Uuendamine versioonilt DevSpace 2.x

**DevSpace 3.0.0 oli ainult Windowsi jaoks.** Versioonist 3.1 alates on Linuxil ja macOS-il ülal kirjeldatud konsooli paketid (eksperimentaalne); samuti võite seal jätkata DevSpace 2.x kasutamist.

1. Sulgege DevSpace 2.x.
2. Asetage `devspace-gui.exe` (ja `devspace.exe`, kui kasutate konsooli) oma vana DevSpace'i kausta või uude kausta ning topeltklõpsake `devspace-gui.exe`.
3. **Kleepige uus aadress oma tehisintellekti rakendusse.** DevSpace 2.x-l ei olnud salajast teed, seetõttu lõpeb aadress teie tehisintellekti rakenduses `/mcp`-ga ega tööta enam tunneli kaudu. Kopeerige aknast uus **MCP serveri aadress** (see lõpeb `/mcp/<secret>`-ga) ja asendage vana aadress oma tehisintellekti rakenduses: eemaldage vana konnektor ja lisage uus selle aadressiga.

Teie seaded kanduvad üle: esimesel käivitamisel loeb DevSpace 3 vana faili `.devspace\config.json` üks kord (kaustad, port, juurdepääsurežiim, tunnel, ngrok'i domeen) ja kirjutab faili `devspace.toml`. Kausta `tools` (`ngrok.exe`, `cloudflared.exe`) kasutatakse nagu varem. Kui kasutate püsivat Cloudflare'i aadressi, suunake see uuele tunneli pordile (vt [Tunnelid](#tunnelid-ja-nende-järjekord)).

## Aken

**Ülevaade** näitab:

- **MCP serveri aadress**: avalikku aadressi koos salajase teega. See on peidetud, kuni klõpsate nupul **Näita**; **Kopeeri** kopeerib selle;
- kasutusel olevat **Tunnel** ja selle olekut;
- **Kohalik aadress** (`http://127.0.0.1:7676/mcp`) ja seadete faili;
- nupud **Käivita**, **Peata** ja **Taaskäivita** ning **Kuidas ühendada?**;
- **Logi**: iga tehisintellekti tööriistakutse kohta üks rida (mis, kus, tulemus ja aeg), lisaks ühendusteated ja vead. Filtreerige seda valikutega Kõik / Tööriistad / Ühendus / Vead või otsige selles.

![Kuidas ühendada](../docs/img/en-help.png)

Kui samal pordil töötab juba mõni teine DevSpace (näiteks konsooliversioon), teatab aken sellest ja pakub valikuid **Võta üle** või **Ainult vaatamine**.

DevSpace võib käivituda koos Windowsiga (otsetee teie kaustas Startup) ja jääda teavituspiirkonda. Salve ikoon näitab olekut ning selle menüüs on Näita, Kopeeri aadress, Taaskäivita ja Välju.

## Seaded

![Seaded](../docs/img/en-settings-dark.png)

| Jaotis | Mida seadistate |
|---|---|
| Kohalik aadress | Kuulamisaadress (`127.0.0.1` = ainult see arvuti, soovitatav) ja port (vaikimisi `7676`). |
| Kaustad | Projektikaustad, mida tehisintellekt võib avada; esimene on vaikimisi. **Juurdepääs väljaspool projekti**: Kogu arvuti (vaikimisi), Loetletud kaustad või Ainult projekt. |
| Välimus ja keel | 47 keelt (või Windowsi keel), teema Hele, Tume või Süsteemi ning logi detailsus. |
| Käivita | Serveri ja tunneli käivitamine akna avamisel (vaikimisi sees); käivitamine koos Windowsiga; ikooni hoidmine teavituspiirkonnas. |
| Tunnel | Tunnelite järjekord, ngrok'i domeen ja `ngrok.exe` asukoht, püsiv Cloudflare'i aadress ja selle žetoon, salajane tee. |
| Värskendused | Otsi värskendusi ja kas kontrollida käivitamisel (kõige rohkem üks kord päevas). |
| Taasta | **Taasta vaikeseaded**: praegune fail salvestatakse nimega `devspace.toml.bak-<date-time>` ja salajane tee jääb alles, kui just uut ei palu. Igal jaotisel on ka oma link **Taasta vaikeväärtused**. |

Muudatused salvestatakse nupuga **Salvesta**. Mõned neist (port, tunnel) rakenduvad pärast **Taaskäivita**; aken teavitab teid sellest.

## Tunnelid ja nende järjekord

Tehisintellekti rakendus töötab pilves, seetõttu vajab see avalikku HTTPS-aadressi, mis viib teie arvutisse. DevSpace proovib tunneleid loendi algusest ja kasutab esimest töötavat:

![Tunnelite järjekord](../docs/img/en-tunnels-dark.png)

| Tunnel | Aadress | Mida see vajab |
|---|---|---|
| Püsiv Cloudflare'i aadress | Teie oma hostinimi, ei muutu kunagi | Domeen Cloudflare'is ja tunneli žetoon Cloudflare Zero Trustist; `cloudflared.exe` kaustas `tools`. Cloudflare'is seadistage tunneli teenus väärtusele `http://127.0.0.1:7677` (kohalik port + 1). |
| **ngrok (soovitatav)** | Teie tasuta staatiline domeen, ei muutu kunagi | Tasuta ngrok'i konto, `ngrok.exe` kaustas `tools`, käsuga `ngrok config add-authtoken` salvestatud authtoken ning domeen jaotises **Seaded**. |
| Kiire Cloudflare'i tunnel | Juhuslik, iga käivitamisega uus | `cloudflared.exe` kaustas `tools`. Konto pole vaja. |
| pinggy | Juhuslik, iga käivitamisega uus | `ssh.exe` (on Windowsis sisse ehitatud). Konto pole vaja; tasuta seansid on ajaliselt piiratud. |

Stabiilne aadress on oluline: juhusliku aadressi korral peate pärast iga taaskäivitust uue aadressi oma tehisintellekti rakendusse kleepima. Seetõttu on soovitatav valik ngrok koos tasuta staatilise domeeniga. Tunneli vahelejätmiseks eemaldage märkeruut, järjekorra muutmiseks kasutage nooli või seadke failis `devspace.toml` `provider = 'off'`, et DevSpace jääks ainult kohalikuks.

Kui tunnel katkeb (uinak, võrgu vahetus, teenusepakkuja piirang), märkab DevSpace seda ja ühendub uuesti, vajadusel läheb järgmisele tunnelile.

## ChatGPT, Claude ja Gemini ühendamine

Kopeerige aknast **MCP serveri aadress**. See näeb välja nii: `https://name.ngrok-free.app/mcp/<secret>`. Lisage see oma tehisintellekti rakendusse kaugserverina MCP. DevSpace kasutab edastusviisi Streamable HTTP ega vaja sisselogimist (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → lülitage sisse Developer mode, seejärel Create → kleepige aadress → Authentication: none.
- **Claude** (claude.ai või töölauarakendus): Settings → Connectors → Add custom connector → kleepige aadress.
- **Gemini**: Gemini CLI ühendub MCP-serveritega (failis `settings.json` `"httpUrl"`). Gemini veebirakendusel ei olnud selle kirjutamise ajal kohandatud konnektoreid.

Menüünimed tehisintellekti rakendustes võivad versiooni ja keele järgi erineda.

DevSpace'i on testitud ChatGPT-ga. Claude ja Gemini järgivad sama MCP-standardit, kuid neid pole DevSpace'iga veel testitud.

## Mida tehisintellekt suudab

Tehisintellekt avab ühe teie projektikaustadest tööruumina ja kasutab seejärel neid tööriistu:

| Tööriist | Mida see teeb |
|---|---|
| `open_workspace`, `open_default_workspace` | Avab projektikausta (ja loeb selle `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Loeb faile, kirjutab neid, muudab nende osi. |
| `mkdir`, `move`, `ls` | Loob kaustu, teisaldab või nimetab ümber, loetleb. |
| `grep`, `glob` | Otsib sisust ja failinimedest. |
| `bash`, `bash_jobs` | Käivitab käske (vaikimisi PowerShell; cmd, pwsh või bash, kui valite), samuti pikki taustal töötavaid käske, mida saate aknast peatada. |

## Turvalisus

- **Salajane tee.** Avalik aadress lõpeb `/mcp/<secret>`-ga. Tunneli kaudu saabuvad päringud ilma selleta saavad vastuseks `404`. See hoiab eemal võõrad, kes leiavad teie tunneli aadressi. Käsitlege kogu aadressi nagu parooli. Kui see lekib, klõpsake Seaded all nupul **Genereeri uus** ja kleepige uus aadress oma tehisintellekti rakendusse.
- **Täielik kettajuurdepääs on vaikimisi.** Režiimis "Kogu arvuti" saab tehisintellekt lugeda ja kirjutada mis tahes kausta teie ketastel, mitte ainult avatud projekti. Mandaatide hoidlad (SSH-võtmed, brauseri paroolid ja sarnased) ning DevSpace'i enda seaded on alati blokeeritud. Juurdepääsu piiramiseks valige **Loetletud kaustad** või **Ainult projekt**. Iga juurdepääs väljaspool projekti logitakse faili `.devspace-state\outside-access.log`. See tähendab ka seda, et tehisintellekt võib muuta programme, mida DevSpace käivitab (näiteks `tools\ngrok.exe`), ning käivitada käske teie kasutajaõigustega, seega kasutage seda ainult tehisintellekti rakenduste ja vestlustega, mida usaldate.
- **Tunneli liiklusel on oma port.** Tunnelid suunavad liikluse eraldi porti aadressil `127.0.0.1` (kohalik port + 1, vaikimisi `7677`). Kõike, mis sinna jõuab, peetakse internetist tulevaks ja see nõuab salajast teed, olenemata päisetest. Kohalik port vastab ainult selle arvuti programmidele; tunneliprogrammide päringud, mis sisaldavad edastuspäiseid või korduvat päist `Host`, lükatakse tagasi või käsitletakse kaugpäringutena. See port ei liigu kunagi iseenesest: kui see on hõivatud, DevSpace ei käivitu ja nimetab programmi, mis seda kasutab. Aken ja konsool näitavad tunnelipordi numbrit.
- **DevSpace'i enda saladused on blokeeritud.** Faili `devspace.toml` ja selle iga koopiat (näiteks `devspace.toml.bak-...`), kausta `.devspace-state` ja faili `cloudflare-tunnel.json` ei saa failitööriistadega lugeda ega muuta, ükskõik millises kaustas ja ükskõik millises juurdepääsurežiimis.
- **Salajase tee väljalülitamine** seadistatud tunneliga nõuab kinnitust ning aken kuvab punast hoiatust, kuni see on välja lülitatud.
- **Käsud töötavad teie nimel.** Tööriist `bash` käivitab käske teie Windowsi konto õigustega. Ühendage ainult tehisintellekti rakendusi, mida usaldate, ja jälgige logi.
- **Ainult kohalik.** Kui `provider = 'off'`, ei ole väljastpoolt midagi kättesaadav; server kuulab aadressil `127.0.0.1`.

## Uuendused

**Seaded → Värskendused → Otsi värskendusi** vaatab selle hoidla [GitHubi väljaandeid](https://github.com/snakex21/devspace-go/releases). Kui valik "Kontrolli DevSpace'i käivitumisel (kuni üks kord päevas)" on sisse lülitatud (vaikimisi), kontrollib see kõige rohkem üks kord päevas ja teavitab ainult; ilma teie klõpsuta ei paigaldata midagi.

**Laadi alla ja paigalda** laadib alla `devspace-gui.exe`, `devspace.exe` ja `SHA256SUMS` ning kontrollib mõlemat faili kontrollsummade vastu. Kui mõni summa ei klapi, ei muutu midagi. Seejärel DevSpace sulgub, asendab oma failid, jätab varasemad alles nimega `.old` ja käivitub uuesti. **Mis on uut** näitab väljaande märkmeid. **Taasta eelmine versioon** taastab `.old` failid.

Teie fail `devspace.toml` ja kaust `.devspace-state` uuendamine ei puuduta. Linuxis ja macOS-is automaatset uuendust ei ole: laadige uus pakett alla lehelt Releases.

## Tõrkeotsing

| Probleem | Mida teha |
|---|---|
| "Port 7676 is in use" | Port on hõivatud mõne teise programmi poolt. Aken nimetab selle; valige jaotises Seaded teine port või sulgege teine programm. Kui tegemist on teise DevSpace'iga, kasutage Võta üle. |
| Tunnel ei käivitu | Kontrollige logi (filter Ühendus). ngrok'i puhul: kas `ngrok.exe` on kaustas `tools`, kas authtoken on salvestatud, kas domeen on õige? Siis proovib DevSpace järgmist tunnelit. |
| Tehisintellekti rakendus ei saa ühendust | Kopeerige aadress uuesti (see peab lõppema teie salajase teega), kontrollige, et olek oleks "Töötab" ja tunnel näitaks "ngrok — töötab". Juhusliku tunneli korral muutub aadress iga käivitamisega. |
| Aadress muutus pärast taaskäivitamist | Kasutage stabiilset tunnelit: ngrok koos staatilise domeeniga või püsiv Cloudflare'i aadress. |
| Seaded läksid valesti | Seaded → Taasta → Taasta vaikeseaded. Vana fail jääb alles nimega `devspace.toml.bak-...`. |
| DevSpace jooksis kokku | See käivitub ise uuesti ja näitab järgmisel korral lühikest aruannet. Täielik logi asub kaustas `.devspace-state\logs`. |

## Ehitamine lähtekoodist

DevSpace 3 on kirjutatud keeles [Zig](https://ziglang.org) 0.15.2 ja sõltuvusi tal pole.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` käivitab kinnitatud kompilaatori kaustast `tools\` (vt [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI ja vastupidavuse testid asuvad kaustas `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ja [docs/RESILIENCE.md](../docs/RESILIENCE.md) kirjeldavad disaini ja testitulemusi.

Versioonid enne 3.0 on kirjutatud keeles Go. See kood on git'i ajaloos (silt või commit enne üleminekut); DevSpace 3 loeb vana faili `.devspace\config.json` üks kord ja kirjutab sellest faili `devspace.toml`.

Lisatud osade litsentsid leiate failist [NOTICE.md](../NOTICE.md).
