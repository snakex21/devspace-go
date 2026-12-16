# DevSpace

**Laske ChatGPT-l, Claude'il või mõnel muul tehisintellekti rakendusel töötada oma Windowsi arvuti projektides.**

DevSpace on väike kohalik MCP-server Windowsi jaoks. Teie tehisintellekti rakendus ühendub sellega avaliku tunneli kaudu ja saab seejärel lugeda, otsida, muuta ja käivitada koodi teie kohalikes kaustades. Failid jäävad teie arvutisse ning midagi ei laadita üles lisateenusesse: DevSpace avab ainult tunneli ja vastab tehisintellekti rakenduse päringutele.

![DevSpace'i aken töös](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [muud keeled](../README.md)

## Sisukord

- [Kiire algus](#kiire-algus)
- [Aken](#aken)
- [Seaded](#seaded)
- [Tunnelid ja nende järjekord](#tunnelid-ja-nende-järjekord)
- [ChatGPT, Claude ja Gemini ühendamine](#chatgpt-claude-ja-gemini-ühendamine)
- [Mida tehisintellekt teha saab](#mida-tehisintellekt-teha-saab)
- [Turvalisus](#turvalisus)
- [Uuendused](#uuendused)
- [Tõrkeotsing](#tõrkeotsing)
- [Ehitamine lähtekoodist](#ehitamine-lähtekoodist)

## Kiire algus

1. Laadige `devspace-gui.exe` alla lehelt [Releases](https://github.com/snakex21/devspace-go/releases) ja paigutage see oma kausta, näiteks `C:\DevSpace`. `devspace.exe` on sama server ilma aknata, konsooli jaoks.
2. Püsiva avaliku aadressi saamiseks looge tasuta [ngrok](https://ngrok.com) konto. Paigutage `ngrok.exe` DevSpace'i kõrval asuvasse kausta `tools`, käivitage üks kord käsk `ngrok config add-authtoken <teie tunnus>` ning kopeerige oma tasuta staatiline domeen (näiteks `name.ngrok-free.app`) ngrok-i juhtpaneelilt.
3. Topeltklõpsake `devspace-gui.exe`. Esimesel käivitamisel kirjutab see enda kõrvale kommenteeritud faili `devspace.toml` ning käivitab serveri ja tunneli.
4. Vahekaardil **Seaded** lisage oma projektikaustad ja kleepige ngrok-i domeen, seejärel klõpsake **Salvesta** ja **Taaskäivita**.
5. Klõpsake "MCP serveri aadress" kõrval nupul **Kopeeri** ja lisage see aadress oma tehisintellekti rakendusse (vt [Ühendamine](#chatgpt-claude-ja-gemini-ühendamine)).

Installiprogrammi ega käsurida pole vaja. Kõik seaded asuvad aknas ja failis `devspace.toml`; mõlemad jäävad sünkroonituks.

## Aken

**Ülevaade** näitab:

- **MCP serveri aadress**: avalikku aadressi koos salajase teega. See on peidetud, kuni klõpsate **Näita**; **Kopeeri** kopeerib selle;
- kasutatavat **Tunnel** ja selle olekut;
- **Kohalik aadress** (`http://127.0.0.1:7676/mcp`) ja seadete faili;
- **Käivita**, **Peata** ja **Taaskäivita**, ning **Kuidas ühendada?**;
- **Logi**: üks rida iga tehisintellekti tööriistakutse kohta (mida, kus, tulemus ja aeg), lisaks ühendumise teated ja vead. Filtreerige seda valikutega Kõik / Tööriistad / Ühendus / Vead või otsige selles.

![Kuidas ühendada](../docs/img/en-help.png)

Kui samal pordil töötab juba mõni teine DevSpace (näiteks konsooliversioon), teatab aken sellest ja pakub **Võta üle** või **Ainult vaatamine**.

DevSpace võib käivituda koos Windowsiga (otsetee kaustas Startup) ja jääda teavituspiirkonda. Salve ikoon näitab olekut ning selle menüüs on Näita, Kopeeri aadress, Taaskäivita ja Välju.

## Seaded

![Seaded](../docs/img/en-settings-dark.png)

| Jaotis | Mida seadistate |
|---|---|
| Kohalik aadress | Kuulamisaadress (`127.0.0.1` = ainult see arvuti, soovitatav) ja port (vaikimisi `7676`). |
| Kaustad | Projektikaustad, mida tehisintellekt tohib avada; esimene on vaikimisi. **Juurdepääs väljaspool projekti**: Kogu arvuti (vaikimisi), Loetletud kaustad või Ainult projekt. |
| Välimus ja keel | 48 keelt (või Windowsi keel), teema Hele, Tume või Süsteemi, logi üksikasjalikkus. |
| Käivita | Serveri ja tunneli käivitamine akna avamisel (vaikimisi sees); käivitamine koos Windowsiga; ikooni hoidmine teavituspiirkonnas. |
| Tunnel | Tunnelite järjekord, ngrok-i domeen ja `ngrok.exe` asukoht, püsiv Cloudflare'i aadress ja selle tunnus, salajane tee. |
| Värskendused | Otsi värskendusi ja kas kontrollida käivitamisel (kuni üks kord päevas). |
| Taasta | **Taasta vaikeseaded**: praegune fail salvestatakse nimega `devspace.toml.bak-<kuupäev-kellaaeg>`; salajane tee jääb alles, kui just uut ei palu. Igal jaotisel on ka oma link **Taasta vaikeväärtused**. |

Muudatused salvestatakse nupuga **Salvesta**. Mõned neist (port, tunnel) rakenduvad pärast **Taaskäivita**; aken teatab sellest.

## Tunnelid ja nende järjekord

Tehisintellekti rakendus töötab pilves, seega vajab see avalikku HTTPS-aadressi, mis viib teie arvutisse. DevSpace proovib tunneleid nimekirja algusest ja kasutab esimest töötavat:

![Tunnelite järjekord](../docs/img/en-tunnels-dark.png)

| Tunnel | Aadress | Mida see vajab |
|---|---|---|
| Püsiv Cloudflare'i aadress | Teie enda hostinimi, ei muutu kunagi | Domeen Cloudflare'is ja tunnelitunnus Cloudflare Zero Trustist; `cloudflared.exe` kaustas `tools`. |
| **ngrok (soovitatav)** | Teie tasuta staatiline domeen, ei muutu kunagi | Tasuta ngrok-i konto, `ngrok.exe` kaustas `tools`, käsuga `ngrok config add-authtoken` salvestatud authtoken ja domeen seadistuses Seaded. |
| Kiire Cloudflare'i tunnel | Juhuslik, iga käivitamisega uus | `cloudflared.exe` kaustas `tools`. Kontot pole vaja. |
| pinggy | Juhuslik, iga käivitamisega uus | `ssh.exe` (Windowsi sisseehitatud). Kontot pole vaja; tasuta seansid on ajaliselt piiratud. |

Stabiilne aadress on oluline: juhusliku aadressi korral tuleb pärast iga taaskäivitamist uus aadress tehisintellekti rakendusse kleepida. Seetõttu on soovitatav valik ngrok koos tasuta staatilise domeeniga. Tunneli vahelejätmiseks eemaldage selle märkeruut, järjekorra muutmiseks kasutage nooli või määrake failis `devspace.toml` `provider = 'off'`, et DevSpace töötaks ainult kohalikult.

Kui tunnel katkeb (uinumine, võrgu vahetus, teenusepakkuja piirang), märkab DevSpace seda ja ühendub uuesti, vajadusel minnes järgmisele tunnelile.

## ChatGPT, Claude ja Gemini ühendamine

Kopeerige aknast **MCP serveri aadress**. See näeb välja nii: `https://name.ngrok-free.app/mcp/<secret>`. Lisage see oma tehisintellekti rakendusse kaugserverina MCP. DevSpace kasutab edastusviisi Streamable HTTP ega vaja sisselogimist (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → lülitage sisse Developer mode, seejärel Create → kleepige aadress → Authentication: none.
- **Claude** (claude.ai või töölauarakendus): Settings → Connectors → Add custom connector → kleepige aadress.
- **Gemini**: Gemini CLI ühendub MCP-serveritega (`"httpUrl"` selle failis `settings.json`). Gemini veebirakendusel ei olnud selle kirjutamise ajal kohandatud ühendusi.

Tehisintellekti rakenduste menüüde nimed võivad versiooni ja keele järgi erineda.

DevSpace on testitud ChatGPT-ga. Claude ja Gemini järgivad sama MCP-standardit, kuid pole DevSpace'iga veel testitud.

## Mida tehisintellekt teha saab

Tehisintellekt avab ühe teie projektikaustadest töökeskkonnana ja kasutab seejärel neid tööriistu:

| Tööriist | Mida see teeb |
|---|---|
| `open_workspace`, `open_default_workspace` | Avab projektikausta (ja loeb selle `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Loeb faile, kirjutab neid, muudab nende osi. |
| `mkdir`, `move`, `ls` | Loob kaustu, teisaldab või nimetab ümber, loetleb sisu. |
| `grep`, `glob` | Otsib sisust ja failinimedest. |
| `bash`, `bash_jobs` | Käivitab käske (vaikimisi PowerShell; cmd, pwsh või bash, kui valite), ka pikki taustal, mida saate aknast peatada. |

## Turvalisus

- **Salajane tee.** Avalik aadress lõpeb `/mcp/<secret>`-ga. Tunneli kaudu tulevad päringud ilma selleta saavad vastuseks `404`. See hoiab eemal võõrad, kes leiavad teie tunneliaadressi. Käsitlege kogu aadressi nagu parooli. Kui see lekib, klõpsake Seaded all nuppu **Genereeri uus** ja kleepige uus aadress tehisintellekti rakendusse.
- **Täielik ketta juurdepääs on vaikimisi.** Režiimis "Kogu arvuti" saab tehisintellekt lugeda ja kirjutada mistahes kausta teie ketastel, mitte ainult avatud projektis. Mandaatide hoidlad (SSH-võtmed, brauseri paroolid ja sarnased) ning DevSpace'i enda seaded on alati blokeeritud. Juurdepääsu piiramiseks valige **Loetletud kaustad** või **Ainult projekt**. Iga juurdepääs väljaspool projekti salvestatakse faili `.devspace-state\outside-access.log`.
- **Käsud töötavad teie nimel.** Tööriist `bash` käivitab käske teie Windowsi konto õigustega. Ühendage ainult usaldusväärsed tehisintellekti rakendused ja jälgige logi.
- **Ainult kohalik.** Kui `provider = 'off'`, ei ole väljastpoolt midagi kättesaadav; server kuulab aadressil `127.0.0.1`.

## Uuendused

**Seaded → Värskendused → Otsi värskendusi** vaatab selle hoidla [GitHubi väljaandeid](https://github.com/snakex21/devspace-go/releases). Kui "Kontrolli DevSpace'i käivitumisel (kuni üks kord päevas)" on sisse lülitatud (vaikimisi), kontrollib see kuni üks kord päevas ja ainult teatab; midagi ei paigaldata ilma teie klõpsuta.

**Laadi alla ja paigalda** laadib alla `devspace-gui.exe`, `devspace.exe` ja `SHA256SUMS` ning kontrollib mõlemat faili kontrollsummade järgi. Kui summa ei klapi, ei muutu midagi. Muidu DevSpace sulgub, asendab oma failid, jätab eelmised alles nimega `.old` ja käivitub uuesti. **Mis on uut** näitab väljalaske märkmeid. **Taasta eelmine versioon** taastab `.old`-failid.

Teie `devspace.toml` ja kaust `.devspace-state` uuendus ei mõjuta.

## Tõrkeotsing

| Probleem | Mida teha |
|---|---|
| "Port 7676 is in use" | Port on hõivatud mõne muu programmi poolt. Aken ütleb, milline; valige Seaded all teine port või sulgege teine programm. Kui see on teine DevSpace, kasutage Võta üle. |
| Tunnel ei käivitu | Vaadake logi (filter Ühendus). ngrok-i puhul: kas `ngrok.exe` on kaustas `tools`, kas authtoken on salvestatud, kas domeen on õige? DevSpace proovib siis järgmist tunnelit. |
| Tehisintellekti rakendus ei saa ühenduda | Kopeerige aadress uuesti (see peab lõppema teie salajase teega), kontrollige, et olek on "Töötab" ja tunnel näitab "ngrok — töötab". Juhusliku tunneli korral muutub aadress iga käivitamisega. |
| Aadress muutus pärast taaskäivitamist | Kasutage stabiilset tunnelit: ngrok koos staatilise domeeniga või püsiv Cloudflare'i aadress. |
| Seaded läksid valesti | Seaded → Taasta → Taasta vaikeseaded. Vana fail jääb alles nimega `devspace.toml.bak-...`. |
| DevSpace jooksis kokku | See käivitub ise uuesti ja näitab järgmisel korral lühikest aruannet. Täielik logi on kaustas `.devspace-state\logs`. |

## Ehitamine lähtekoodist

DevSpace 3 on kirjutatud keeles [Zig](https://ziglang.org) 0.15.2 ja tal ei ole teisi sõltuvusi.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` käivitab kaustast `tools\` kinnitatud kompilaatori (vt [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- ja vastupidavustestid asuvad kaustas `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ja [docs/RESILIENCE.md](../docs/RESILIENCE.md) kirjeldavad disaini ja testide tulemusi.

Versioonid enne 3.0 olid kirjutatud keeles Go. See kood on git-i ajaloos (silt või commit enne üleminekut); DevSpace 3 loeb vana faili `.devspace\config.json` ühe korra ja loob sellest faili `devspace.toml`.

Kaasasolevate osade litsentsid leiate failist [NOTICE.md](../NOTICE.md).
