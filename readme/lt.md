# DevSpace

**Leiskite ChatGPT, Claude ar kitai DI programai dirbti jūsų asmeninio kompiuterio projektuose.**

DevSpace yra nedidelis vietinis MCP serveris, skirtas Windows (su langu), o Linux ir macOS (konsolinė programa, eksperimentaliai). Jūsų DI programa prisijungia prie jo per viešąjį tunelį ir tada gali skaityti, ieškoti, redaguoti bei vykdyti kodą jūsų vietiniuose aplankuose. Failai lieka jūsų kompiuteryje, ir niekas nesiunčiama į papildomą paslaugą: DevSpace tik atveria tunelį ir atsako į DI programos užklausas.

![DevSpace langas, veikiantis](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [kitos kalbos](../README.md)

## Turinys

- [Greita pradžia](#greita-pradžia)
- [Linux ir macOS (eksperimentaliai)](#linux-ir-macos-eksperimentaliai)
- [Atnaujinimas iš DevSpace 2.x](#atnaujinimas-iš-devspace-2x)
- [Langas](#langas)
- [Nustatymai](#nustatymai)
- [Tuneliai ir jų tvarka](#tuneliai-ir-jų-tvarka)
- [ChatGPT, Claude ir Gemini prijungimas](#chatgpt-claude-ir-gemini-prijungimas)
- [Ką gali DI](#ką-gali-di)
- [Saugumas](#saugumas)
- [Atnaujinimai](#atnaujinimai)
- [Trikčių šalinimas](#trikčių-šalinimas)
- [Kūrimas iš šaltinio kodo](#kūrimas-iš-šaltinio-kodo)

## Greita pradžia

1. Atsisiųskite `devspace-gui.exe` iš [Releases](https://github.com/snakex21/devspace-go/releases) ir įdėkite jį į atskirą aplanką, pavyzdžiui `C:\DevSpace`. `devspace.exe` yra tas pats serveris be lango, skirtas konsolei.
2. Norėdami nuolatinio viešojo adreso, nemokamai užsiregistruokite [ngrok](https://ngrok.com). Įdėkite `ngrok.exe` į aplanką `tools`, esantį šalia DevSpace, vieną kartą paleiskite `ngrok config add-authtoken <your token>` ir nukopijuokite savo nemokamą pastovų domeną (pavyzdžiui, `name.ngrok-free.app`) iš ngrok valdymo skydelio.
3. Du kartus spustelėkite `devspace-gui.exe`. Pirmą kartą paleidus, šalia jo bus įrašytas komentarais pažymėtas `devspace.toml` ir paleisti serveris bei tunelis.
4. Skiltyje **Nustatymai** pridėkite savo projektų aplankus ir įklijuokite ngrok domeną, tada spustelėkite **Išsaugoti** ir **Paleisti iš naujo**.
5. Spustelėkite **Kopijuoti** šalia "MCP serverio adresas" ir pridėkite tą adresą į savo DI programą (žr. [Prijungimas](#chatgpt-claude-ir-gemini-prijungimas)).

Diegimo programa ar komandinė eilutė nereikalinga. Visi nustatymai yra lange ir faile `devspace.toml`; jie visada sinchronizuojami.

## Linux ir macOS (eksperimentaliai)

Nuo 3.1 versijos kiekvienas leidimas turi ir konsolinių paketų: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) ir `devspace-macos-x64.tar.gz` (Intel). Tai tas pats serveris su tais pačiais įrankiais ir tuneliais kaip `devspace.exe`, tik be lango: nustatymai yra `devspace.toml` faile. Šie paketai automatiškai sukuriami ir išbandomi GitHub, bet realiuose kompiuteriuose dar mažai naudoti, todėl apie problemas praneškite.

1. Atsisiųskite paketą savo sistemai ir `SHA256SUMS` iš [Releases](https://github.com/snakex21/devspace-go/releases), patikrinkite sumą (`sha256sum -c SHA256SUMS --ignore-missing`, macOS – `shasum -a 256 -c SHA256SUMS --ignore-missing`) ir išskleiskite: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` ir, jei išskleidimo įrankis neišsaugojo leidimų, `chmod +x devspace`. macOS programa nėra notarizuota; jei macOS neleidžia jos atidaryti, paleiskite `xattr -d com.apple.quarantine devspace` (tik failui, kurio sumą patikrinote).
3. Paleiskite `./devspace`. Pirmą kartą paleidus, Linux sistemoje `~/.config/devspace/` (arba `$XDG_CONFIG_HOME/devspace`, jei nustatyta), o macOS sistemoje `~/Library/Application Support/DevSpace/` bus įrašytas komentarais pažymėtas `devspace.toml`, jo būsena – `.devspace-state` šalia jo, ir paleisti serveris bei tunelis. Jei norite portatyvios sąrankos, padėkite `devspace.toml` šalia programos: tada naudojamas tas aplankas. `--config FILE` pasirenka kitą failą.
4. Tunelių programos: įdiekite `ngrok` arba `cloudflared` (kad jos būtų jūsų `PATH`) arba įdėkite jas į aplanką `tools`, esantį šalia programos ar šalia `devspace.toml`; pinggy naudoja `ssh` (OpenSSH).
5. Redaguokite `devspace.toml` (projektų aplankai skiltyje `[workspaces]`, ngrok domenas skiltyje `[tunnel.ngrok]`), tada sustabdykite DevSpace klavišais Ctrl+C ir paleiskite iš naujo. Nukopijuokite MCP serverio adresą iš konsolės rėmelio į savo DI programą (žr. [Prijungimas](#chatgpt-claude-ir-gemini-prijungimas)).

Kuo skiriasi nuo Windows:

- Įrankis `bash` vykdo jūsų prisijungimo apvalkalą `bash -l` (arba `sh`, jei bash nėra); PowerShell 7 (`pwsh`) naudojamas su `shell = 'powershell'`.
- Prieiga prie viso disko taip pat blokuoja raktų saugyklas (`~/Library/Keychains`, `~/.local/share/keyrings`), naršyklių profilius ir paties DevSpace nustatymų aplanką. `devspace.toml` ir būsenos failus gali skaityti tik jūsų paskyra.
- Kai komanda sustabdoma, sustabdoma viskas, ką ji paleido, išskyrus programas, kurios tyčia palieka jos sesiją (demonus, `setsid`).
- Automatinių atnaujinimų nėra: atsisiųskite naują paketą ir pakeiskite programą.
- Paleidimas kartu su sistema nėra integruotas. Jei jo norite, Linux sistemoje naudokite systemd vartotojo tarnybą (`~/.config/systemd/user/devspace.service` su `ExecStart=/path/to/devspace` ir `Restart=on-failure`, tada `systemctl --user enable --now devspace`), o macOS – LaunchAgent su `KeepAlive`.

## Atnaujinimas iš DevSpace 2.x

**DevSpace 3.0.0 buvo skirta tik Windows.** Nuo 3.1 versijos Linux ir macOS turi aukščiau aprašytus konsolinius paketus (eksperimentaliai); ten taip pat galite toliau naudoti DevSpace 2.x.

1. Uždarykite DevSpace 2.x.
2. Įdėkite `devspace-gui.exe` (ir `devspace.exe`, jei naudojate konsolę) į senojo DevSpace aplanką arba į naują aplanką ir du kartus spustelėkite `devspace-gui.exe`.
3. **Įklijuokite naują adresą į savo DI programą.** DevSpace 2.x neturėjo slapto kelio, todėl jūsų DI programos adresas baigiasi `/mcp` ir per tunelį nebeveiks. Nukopijuokite naują **MCP serverio adresas** iš lango (jis baigiasi `/mcp/<secret>`) ir pakeiskite seną adresą DI programoje: pašalinkite seną jungtį ir pridėkite naują su šiuo adresu.

Jūsų nustatymai perkeliami: pirmą kartą paleidus DevSpace 3 vieną kartą perskaito seną failą `.devspace\config.json` (aplankus, prievadą, prieigos režimą, tunelį, ngrok domeną) ir įrašo `devspace.toml`. Aplankas `tools` (`ngrok.exe`, `cloudflared.exe`) naudojamas kaip anksčiau. Jei naudojate nuolatinį Cloudflare adresą, nukreipkite jį į naują tunelio prievadą (žr. [Tuneliai](#tuneliai-ir-jų-tvarka)).

## Langas

**Apžvalga** rodo:

- **MCP serverio adresas**: viešąjį adresą su slaptu keliu. Jis paslėptas, kol nespustelėsite **Rodyti**; **Kopijuoti** jį nukopijuoja;
- naudojamą **Tunelis** ir jo būseną;
- **Vietinis adresas** (`http://127.0.0.1:7676/mcp`) ir nustatymų failą;
- **Paleisti**, **Sustabdyti** ir **Paleisti iš naujo**, taip pat **Kaip prisijungti?**;
- **Žurnalas**: po vieną eilutę kiekvienam DI įrankio kvietimui (kas, kur, rezultatas ir laikas), taip pat ryšio pranešimus ir klaidas. Filtruokite jį su Visi / Įrankiai / Ryšys / Klaidos arba ieškokite jame.

![Kaip prisijungti](../docs/img/en-help.png)

Jei tame pačiame prievade jau veikia kitas DevSpace (pavyzdžiui, konsolės versija), langas tai praneša ir siūlo **Perimti** arba **Tik peržiūra**.

DevSpace gali pasileisti kartu su Windows (nuoroda Startup aplanke) ir gali gyventi pranešimų srityje. Dėklo piktograma rodo būseną, o jos meniu yra Rodyti, Kopijuoti adresą, Paleisti iš naujo ir Išeiti.

## Nustatymai

![Nustatymai](../docs/img/en-settings-dark.png)

| Skyrius | Ką nustatote |
|---|---|
| Vietinis adresas | Klausymo adresas (`127.0.0.1` = tik šis kompiuteris, rekomenduojama) ir prievadas (numatytasis `7676`). |
| Aplankai | Projektų aplankai, kuriuos DI gali atverti; pirmasis yra numatytasis. **Prieiga už projekto ribų**: Visas kompiuteris (numatytasis), Nurodyti aplankai arba Tik projektas. |
| Išvaizda ir kalba | 47 kalbos (arba Windows kalba), Šviesi, Tamsi arba Sistemos tema, žurnalo detalumas. |
| Paleisti | Paleisti serverį ir tunelį atidarius langą (numatytasis įjungta); paleisti kartu su Windows; laikyti piktogramą pranešimų srityje. |
| Tunelis | Tunelių tvarka, ngrok domenas ir `ngrok.exe` kelias, nuolatinis Cloudflare adresas ir jo žetonas, slaptas kelias. |
| Naujinimai | Tikrinti, ar yra naujinimų ir ar tikrinti paleidžiant (daugiausia kartą per dieną). |
| Atkurti | **Atkurti numatytuosius nustatymus**: dabartinis failas išsaugomas kaip `devspace.toml.bak-<data-laikas>`, o slaptas kelias lieka, nebent paprašysite naujo. Kiekviena skiltis taip pat turi savo **Atkurti numatytuosius** nuorodą. |

Pakeitimai išsaugomi su **Išsaugoti**. Kai kurie iš jų (prievadas, tunelis) įsigalioja po **Paleisti iš naujo**; langas praneš, kada tai reikia padaryti.

## Tuneliai ir jų tvarka

DI programa veikia debesyje, todėl jai reikia viešojo HTTPS adreso, vedančio į jūsų kompiuterį. DevSpace bando tunelius nuo sąrašo viršaus ir naudoja pirmąjį veikiantį:

![Tunelių tvarka](../docs/img/en-tunnels-dark.png)

| Tunelis | Adresas | Ko reikia |
|---|---|---|
| Nuolatinis Cloudflare adresas | Jūsų hostname, niekada nesikeičia | Domenas Cloudflare ir tunelio žetonas iš Cloudflare Zero Trust; `cloudflared.exe` aplanke `tools`. Cloudflare nustatykite tunelio paslaugą į `http://127.0.0.1:7677` (vietinis prievadas + 1). |
| **ngrok (rekomenduojama)** | Jūsų nemokamas pastovus domenas, niekada nesikeičia | Nemokama ngrok paskyra, `ngrok.exe` aplanke `tools`, authtoken, išsaugotas su `ngrok config add-authtoken`, ir domenas skiltyje Nustatymai. |
| Greitas Cloudflare tunelis | Atsitiktinis, kiekvieną kartą paleidžiant naujas | `cloudflared.exe` aplanke `tools`. Paskyros nereikia. |
| pinggy | Atsitiktinis, kiekvieną kartą paleidžiant naujas | `ssh.exe` (įdiegtas Windows). Paskyros nereikia; nemokamos sesijos ribotos laiku. |

Stabilus adresas svarbus: su atsitiktiniu adresu po kiekvieno paleidimo iš naujo turite įklijuoti naują adresą į DI programą. Todėl rekomenduojamas ngrok su nemokamu pastoviu domenu. Norėdami praleisti tunelį, nuimkite jo žymą, rodyklėmis pakeiskite tvarką arba faile `devspace.toml` nustatykite `provider = 'off'`, kad DevSpace veiktų tik vietoje.

Kai tunelis nutrūksta (miegas, tinklo pakeitimas, teikėjo riba), DevSpace tai pastebi ir prisijungia iš naujo, prireikus pereidamas prie kito tunelio.

## ChatGPT, Claude ir Gemini prijungimas

Nukopijuokite **MCP serverio adresas** iš lango. Jis atrodo taip: `https://name.ngrok-free.app/mcp/<secret>`. Pridėkite jį prie DI programos kaip nuotolinį MCP serverį. DevSpace naudoja Streamable HTTP transportą ir neprašo prisijungimo (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → įjunkite Developer mode, tada Create → įklijuokite adresą → Authentication: none.
- **Claude** (claude.ai arba darbalaukio programa): Settings → Connectors → Add custom connector → įklijuokite adresą.
- **Gemini**: Gemini CLI jungiasi prie MCP serverių (`"httpUrl"` jo `settings.json`). Gemini žiniatinklio programoje, kai buvo rašomas šis vadovas, nebuvo pasirinktinių jungčių.

Meniu pavadinimai DI programose gali skirtis priklausomai nuo versijos ir kalbos.

DevSpace išbandytas su ChatGPT. Claude ir Gemini laikosi to paties MCP standarto, bet dar nebuvo išbandyti su DevSpace.

## Ką gali DI

DI atveria vieną iš jūsų projektų aplankų kaip darbo erdvę, tada naudoja šiuos įrankius:

| Įrankis | Ką daro |
|---|---|
| `open_workspace`, `open_default_workspace` | Atveria projekto aplanką (ir perskaito jo `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Skaito failus, rašo juos, keičia jų dalis. |
| `mkdir`, `move`, `ls` | Kuria aplankus, perkelia ar pervadina, išvardija. |
| `grep`, `glob` | Ieško turinio ir failų pavadinimų. |
| `bash`, `bash_jobs` | Vykdo komandas (pagal numatytuosius PowerShell; galima pasirinkti cmd, pwsh ar bash), taip pat ilgas komandas fone, kurias galite sustabdyti iš lango. |

## Saugumas

- **Slaptas kelias.** Viešasis adresas baigiasi `/mcp/<secret>`. Užklausos per tunelį be jo gauna `404`. Tai apsaugo nuo svetimų žmonių, radusių jūsų tunelio adresą. Su pilnu adresu elkitės kaip su slaptažodžiu. Jei jis nutekėjo, skiltyje Nustatymai spustelėkite **Generuoti naują** ir įklijuokite naują adresą į DI programą.
- **Prieiga prie viso disko yra numatytoji.** Režime "Visas kompiuteris" DI gali skaityti ir rašyti bet kuriame jūsų diskų aplanke, ne tik atidarytame projekte. Įgaliojimų saugyklos (SSH raktai, naršyklių slaptažodžiai ir panašiai) bei paties DevSpace nustatymai visada užblokuoti. Norėdami apriboti prieigą, pasirinkite **Nurodyti aplankai** arba **Tik projektas**. Kiekviena prieiga už projekto ribų įrašoma į `.devspace-state\outside-access.log`. Tai taip pat reiškia, kad DI gali pakeisti programas, kurias DevSpace paleidžia (pavyzdžiui, `tools\ngrok.exe`), ir vykdyti komandas su jūsų paskyros teisėmis, todėl naudokite tai tik su DI programomis ir pokalbiais, kuriais pasitikite.
- **Tunelio srautas turi atskirą prievadą.** Tuneliai persiunčia į atskirą prievadą `127.0.0.1` (vietinis prievadas + 1, numatytasis `7677`). Viskas, kas ten atkeliauja, laikoma atkeliavusia iš interneto ir reikalauja slapto kelio, nepaisant antraščių turinio. Vietinis prievadas atsako tik šio kompiuterio programoms; tunelių programų užklausos su persiuntimo antraštėmis arba su pasikartojančia `Host` antraštę atmetamos arba laikomos nuotolinėmis. Šis prievadas niekada pats nesikeičia: jei jis užimtas, DevSpace nepasileidžia ir nurodo programą, kuri jį naudoja. Lange ir konsolėje rodomas tunelio prievadas.
- **DevSpace savieji slaptumai užblokuoti.** `devspace.toml` ir visos jo kopijos (pavyzdžiui, `devspace.toml.bak-...`), aplankas `.devspace-state` ir `cloudflare-tunnel.json` negali būti skaitomi ar keičiami failų įrankiais, bet kuriame aplanke ir bet kuriuo prieigos režimu.
- **Slapto kelio išjungimas**, kai tunelis nustatytas, reikalauja patvirtinimo, o langas rodo raudoną įspėjimą, kol jis išjungtas.
- **Komandos vykdomos jūsų vardu.** Įrankis `bash` vykdo komandas su jūsų Windows paskyros teisėmis. Prijunkite tik DI programas, kuriomis pasitikite, ir stebėkite žurnalą.
- **Tik vietoje.** Su `provider = 'off'` iš išorės nieko nepasiekiama; serveris klauso `127.0.0.1`.

## Atnaujinimai

**Nustatymai → Naujinimai → Tikrinti, ar yra naujinimų** tikrina šio saugyklos [GitHub leidimus](https://github.com/snakex21/devspace-go/releases). Kai "Tikrinti paleidžiant DevSpace (ne dažniau kaip kartą per dieną)" įjungta (numatytasis), tikrinama daugiausia kartą per dieną ir tik pranešama; nieko neįdiegiama be jūsų paspaudimo.

**Atsisiųsti ir įdiegti** atsisiunčia `devspace-gui.exe`, `devspace.exe` ir `SHA256SUMS` bei patikrina abu failus pagal kontrolines sumas. Jei suma nesutampa, nieko nekeičiama. Kitaip DevSpace užsidaro, pakeičia savo failus, senus išsaugo kaip `.old` ir paleidžiamas iš naujo. **Kas naujo** rodo leidimo pastabas. **Atkurti ankstesnę versiją** grąžina `.old` failus.

Atnaujinimas neliečia jūsų `devspace.toml` ir aplanko `.devspace-state`. Linux ir macOS sistemose automatinio atnaujinimo nėra: atsisiųskite naują paketą iš Releases.

## Trikčių šalinimas

| Problema | Ką daryti |
|---|---|
| "Port 7676 is in use" | Prievadą naudoja kita programa. Langas nurodo jos pavadinimą; pasirinkite kitą prievadą skiltyje Nustatymai arba uždarykite kitą programą. Jei tai kitas DevSpace, naudokite Perimti. |
| Tunelis nepaleidžiamas | Patikrinkite žurnalą (filtras Ryšys). ngrok atveju: ar `ngrok.exe` yra aplanke `tools`, ar authtoken išsaugotas, ar domenas teisingas? Tada DevSpace bando kitą tunelį. |
| DI programa negali prisijungti | Nukopijuokite adresą iš naujo (jis turi baigtis jūsų slaptu keliu), patikrinkite, ar būsena "Veikia", ir ar tunelis rodo "ngrok — veikia". Su atsitiktiniu tuneliu adresas keičiasi kiekvieną kartą paleidus. |
| Po paleidimo iš naujo adresas pasikeitė | Naudokite stabilų tunelį: ngrok su pastoviu domenu arba nuolatinį Cloudflare adresą. |
| Nustatymai sugadinti | Nustatymai → Atkurti → Atkurti numatytuosius nustatymus. Senas failas išlieka kaip `devspace.toml.bak-...`. |
| DevSpace sugedo | Jis pats paleidžiamas iš naujo ir kitą kartą parodo trumpą ataskaitą. Pilnas žurnalas yra `.devspace-state\logs`. |

## Kūrimas iš šaltinio kodo

DevSpace 3 parašytas [Zig](https://ziglang.org) 0.15.2 versija ir neturi kitų priklausomybių.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` paleidžia fiksuotą kompiliatorių iš `tools\` (žr. [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI ir atsparumo testai yra `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ir [docs/RESILIENCE.md](../docs/RESILIENCE.md) aprašo dizainą ir testų rezultatus.

Versijos iki 3.0 buvo parašytos Go kalba. Tas kodas yra git istorijoje (žyma arba commit prieš perėjimą); DevSpace 3 vieną kartą perskaito tų versijų seną `.devspace\config.json` ir iš jo įrašo `devspace.toml`.

Apie įtrauktų dalių licencijas žr. [NOTICE.md](../NOTICE.md).
