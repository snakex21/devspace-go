# DevSpace

[English](../README.md) · [Polski](pl.md) · [kitos kalbos](../README.md)

**Leiskite ChatGPT, Claude ar kitai AI programai dirbti jūsų kompiuteryje su Windows esančiuose projektuose.**

DevSpace yra nedidelis vietinis MCP serveris, skirtas Windows. Jūsų AI programa prisijungia prie jo per viešą tunelį ir tuomet gali skaityti, ieškoti, redaguoti ir vykdyti kodą jūsų vietiniuose aplankuose. Failai lieka jūsų kompiuteryje, o į jokią papildomą paslaugą nieko neįkeliama: DevSpace tik atidaro tunelį ir atsako į AI programos užklausas.

![DevSpace langas, veikiantis](../docs/img/en-overview-dark.png)

## Turinys

- [Greitas startas](#greitas-startas)
- [Langas](#langas)
- [Nustatymai](#nustatymai)
- [Tuneliai ir jų tvarka](#tuneliai-ir-jų-tvarka)
- [ChatGPT, Claude ir Gemini prijungimas](#chatgpt-claude-ir-gemini-prijungimas)
- [Ką gali AI](#ką-gali-ai)
- [Sauga](#sauga)
- [Atnaujinimai](#atnaujinimai)
- [Trikčių šalinimas](#trikčių-šalinimas)
- [Kūrimas iš šaltinio kodo](#kūrimas-iš-šaltinio-kodo)

## Greitas startas

1. Atsisiųskite `devspace-gui.exe` iš [Releases](https://github.com/snakex21/devspace-go/releases) ir įdėkite jį į atskirą aplanką, pavyzdžiui `C:\DevSpace`. `devspace.exe` yra tas pats serveris be lango, skirtas konsolei.
2. Norėdami gauti pastovų viešą adresą, susikurkite nemokamą [ngrok](https://ngrok.com) paskyrą. Įdėkite `ngrok.exe` į aplanką `tools`, esantį šalia DevSpace, vieną kartą paleiskite `ngrok config add-authtoken <your token>` ir iš ngrok valdymo skydelio nukopijuokite savo nemokamą statinį domeną (pavyzdžiui, `name.ngrok-free.app`).
3. Du kartus spustelėkite `devspace-gui.exe`. Pirmą kartą paleidus, šalia jo įrašomas komentarais pažymėtas `devspace.toml` failas, o serveris ir tunelis paleidžiami.
4. Skirtuke **Nustatymai** pridėkite savo projektų aplankus ir įklijuokite ngrok domeną, tada spustelėkite **Išsaugoti** ir **Paleisti iš naujo**.
5. Spustelėkite **Kopijuoti** šalia "MCP serverio adresas" ir įtraukite tą adresą į savo AI programą (žr. [Prijungimas](#chatgpt-claude-ir-gemini-prijungimas)).

Diegimo programos ir komandinės eilutės nereikia. Visi nustatymai yra lange ir `devspace.toml` faile; jie visada sinchronizuojami.

## Langas

**Apžvalga** rodo:

- **MCP serverio adresas**: viešą adresą su slaptu keliu. Jis paslėptas, kol nespustelėsite **Rodyti**; **Kopijuoti** jį nukopijuoja;
- naudojamą **Tunelis** ir jo būseną;
- **Vietinis adresas** (`http://127.0.0.1:7676/mcp`) ir nustatymų failą;
- **Paleisti**, **Sustabdyti** ir **Paleisti iš naujo**, bei **Kaip prisijungti?**;
- **Žurnalas**: po vieną eilutę kiekvienam AI atliktam įrankio iškvietimui (kas, kur, rezultatas ir laikas), taip pat ryšio pranešimus ir klaidas. Filtruokite jį su Visi / Įrankiai / Ryšys / Klaidos arba ieškokite jame.

![Kaip prisijungti](../docs/img/en-help.png)

Jei tame pačiame prievade jau veikia kitas DevSpace (pavyzdžiui, konsolės versija), langas tai praneša ir siūlo **Perimti** arba **Tik peržiūra**.

DevSpace gali startuoti kartu su Windows (nuoroda jūsų Startup aplanke) ir gali būti pranešimų srityje. Dėklo piktograma rodo būseną, o jos meniu yra Rodyti, Kopijuoti adresą, Paleisti iš naujo ir Išeiti.

## Nustatymai

![Nustatymai](../docs/img/en-settings-dark.png)

| Skyrius | Ką nustatote |
|---|---|
| Vietinis adresas | Klausymosi adresas (`127.0.0.1` = tik šis kompiuteris, rekomenduojama) ir prievadas (numatytasis `7676`). |
| Aplankai | Projektų aplankai, kuriuos AI gali atidaryti; pirmasis yra numatytasis. **Prieiga už projekto ribų**: Visas kompiuteris (numatytasis), Nurodyti aplankai arba Tik projektas. |
| Išvaizda ir kalba | 48 kalbos (arba Windows kalba), Šviesi, Tamsi arba Sistemos tema, žurnalo išsamumas. |
| Paleisti | Serverio ir tunelio paleidimas atidarius langą (numatytai įjungta); paleidimas kartu su Windows; piktogramos laikymas pranešimų srityje. |
| Tunelis | Tunelių tvarka, ngrok domenas ir `ngrok.exe` kelias, pastovus Cloudflare adresas ir jo žetonas, slaptas kelias. |
| Naujinimai | Tikrinti, ar yra naujinimų ir ar tikrinti paleidžiant (ne daugiau kaip kartą per dieną). |
| Atkurti | **Atkurti numatytuosius nustatymus**: dabartinis failas išsaugomas kaip `devspace.toml.bak-<date-time>`, o slaptas kelias lieka, nebent paprašysite naujo. Kiekviena skiltis taip pat turi savo nuorodą **Atkurti numatytuosius**. |

Pakeitimai išsaugomi su **Išsaugoti**. Kai kurie iš jų (prievadas, tunelis) įsigalioja po **Paleisti iš naujo**; langas praneš, kada tai reikia.

## Tuneliai ir jų tvarka

AI programa veikia debesyje, todėl jai reikia viešo HTTPS adreso, vedančio į jūsų kompiuterį. DevSpace bando tunelius nuo sąrašo viršaus ir naudoja pirmąjį veikiantį:

![Tunelių tvarka](../docs/img/en-tunnels-dark.png)

| Tunelis | Adresas | Ko reikia |
|---|---|---|
| Pastovus Cloudflare adresas | Jūsų pačių serverio vardas, niekada nesikeičia | Domenas Cloudflare ir tunelio žetonas iš Cloudflare Zero Trust; `cloudflared.exe` aplanke `tools`. |
| **ngrok (rekomenduojama)** | Jūsų nemokamas statinis domenas, niekada nesikeičia | Nemokama ngrok paskyra, `ngrok.exe` aplanke `tools`, authtoken, išsaugotas su `ngrok config add-authtoken`, ir domenas skiltyje Nustatymai. |
| Greitas Cloudflare tunelis | Atsitiktinis, kiekvieną kartą paleidus naujas | `cloudflared.exe` aplanke `tools`. Paskyros nereikia. |
| pinggy | Atsitiktinis, kiekvieną kartą paleidus naujas | `ssh.exe` (įdiegtas Windows). Paskyros nereikia; nemokamos sesijos ribojamos laiku. |

Stabilus adresas yra svarbus: su atsitiktiniu reikia po kiekvieno perkrovimo įklijuoti naują adresą į AI programą. Todėl rekomenduojamas ngrok su nemokamu statiniu domenu. Norėdami praleisti tunelį, nuimkite jo žymėjimą, rodyklėmis pakeiskite tvarką arba `devspace.toml` faile nustatykite `provider = 'off'`, kad DevSpace veiktų tik vietoje.

Kai tunelis nutrūksta (miegas, tinklo pakeitimas, paslaugos teikėjo riba), DevSpace tai pastebi ir prisijungia iš naujo, prireikus persijungdamas į kitą tunelį.

## ChatGPT, Claude ir Gemini prijungimas

Nukopijuokite **MCP serverio adresas** iš lango. Jis atrodo kaip `https://name.ngrok-free.app/mcp/<secret>`. Įtraukite jį į savo AI programą kaip nuotolinį MCP serverį. DevSpace naudoja Streamable HTTP transportą ir prisijungimo (OAuth) nereikalauja.

- **ChatGPT**: Settings → Apps & Connectors → Advanced → įjunkite Developer mode, tada Create → įklijuokite adresą → Authentication: none.
- **Claude** (claude.ai arba darbalaukio programa): Settings → Connectors → Add custom connector → įklijuokite adresą.
- **Gemini**: Gemini CLI jungiasi prie MCP serverių (`"httpUrl"` jo `settings.json` faile). Gemini žiniatinklio programoje šio aprašymo rašymo metu pasirinktinių jungiklių nebuvo.

Meniu pavadinimai AI programose gali skirtis priklausomai nuo versijos ir kalbos.

DevSpace išbandytas su ChatGPT. Claude ir Gemini laikosi to paties MCP standarto, bet su DevSpace dar nebuvo išbandyti.

## Ką gali AI

AI atidaro vieną iš jūsų projektų aplankų kaip darbo sritį, tada naudoja šiuos įrankius:

| Įrankis | Ką daro |
|---|---|
| `open_workspace`, `open_default_workspace` | Atidaro projekto aplanką (ir perskaito jo `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Skaito failus, rašo juos, keičia jų dalis. |
| `mkdir`, `move`, `ls` | Kuria aplankus, perkelia ar pervadina, išvardija. |
| `grep`, `glob` | Ieško turinyje ir failų pavadinimuose. |
| `bash`, `bash_jobs` | Vykdo komandas (pagal numatytuosius PowerShell; cmd, pwsh arba bash, jei pasirenkate), taip pat ilgas komandas fone, kurias galite sustabdyti iš lango. |

## Sauga

- **Slaptas kelias.** Viešas adresas baigiasi `/mcp/<secret>`. Užklausos per tunelį be jo gauna `404`. Tai apsaugo nuo svetimų žmonių, radusių jūsų tunelio adresą. Visą adresą laikykite slaptažodžiu. Jei jis nutekėjo, spustelėkite **Generuoti naują** skiltyje Nustatymai ir įklijuokite naują adresą į AI programą.
- **Visos disko prieigos numatytasis nustatymas.** Su "Visas kompiuteris" AI gali skaityti ir rašyti bet kuriame jūsų diskų aplanke, o ne tik atidarytame projekte. Prisijungimo duomenų saugyklos (SSH raktai, naršyklės slaptažodžiai ir panašūs) bei pačios DevSpace nustatymai visada užblokuoti. Norėdami apriboti prieigą, pasirinkite **Nurodyti aplankai** arba **Tik projektas**. Kiekviena prieiga už projekto ribų įrašoma į `.devspace-state\outside-access.log`.
- **Komandos vykdomos jūsų vardu.** Įrankis `bash` vykdo komandas su jūsų Windows paskyros teisėmis. Jungkite tik pasitikimas AI programas ir stebėkite žurnalą.
- **Tik vietoje.** Su `provider = 'off'` iš išorės nieko nepasiekiama; serveris klauso `127.0.0.1`.

## Atnaujinimai

**Nustatymai → Naujinimai → Tikrinti, ar yra naujinimų** tikrina šio saugyklos [GitHub leidimus](https://github.com/snakex21/devspace-go/releases). Įjungus "Tikrinti paleidžiant DevSpace (ne dažniau kaip kartą per dieną)" (numatytasis), tikrinama ne daugiau kaip kartą per dieną ir tik pranešama; be jūsų paspaudimo nieko neįdiegiama.

**Atsisiųsti ir įdiegti** atsisiunčia `devspace-gui.exe`, `devspace.exe` ir `SHA256SUMS` ir patikrina abu failus pagal sumas. Jei suma nesutampa, niekas nekeičiama. Kitu atveju DevSpace užsidaro, pakeičia savo failus, ankstesnius išsaugo kaip `.old` ir paleidžiamas iš naujo. **Kas naujo** rodo leidimo pastabas. **Atkurti ankstesnę versiją** grąžina `.old` failus.

Jūsų `devspace.toml` ir `.devspace-state` aplankas atnaujinimo metu nekeičiami.

## Trikčių šalinimas

| Problema | Ką daryti |
|---|---|
| "Port 7676 is in use" | Prievadą naudoja kita programa. Langas nurodo jos pavadinimą; pasirinkite kitą prievadą skiltyje Nustatymai arba uždarykite kitą programą. Jei tai kitas DevSpace, naudokite Perimti. |
| Tunelis nesipaleidžia | Patikrinkite žurnalą (filtras Ryšys). ngrok atveju: ar `ngrok.exe` yra aplanke `tools`, ar authtoken išsaugotas, ar domenas teisingas? Tuomet DevSpace bandys kitą tunelį. |
| AI programa negali prisijungti | Nukopijuokite adresą iš naujo (jis turi baigtis jūsų slaptu keliu), patikrinkite, ar būsena "Veikia", ir ar tunelis rodo "ngrok — veikia". Su atsitiktiniu tuneliu adresas keičiasi kiekvieną kartą paleidus. |
| Po perkrovimo adresas pasikeitė | Naudokite stabilų tunelį: ngrok su statiniu domenu arba pastovų Cloudflare adresą. |
| Nustatymai sugadinti | Nustatymai → Atkurti → Atkurti numatytuosius nustatymus. Senas failas lieka kaip `devspace.toml.bak-...`. |
| DevSpace užstrigo | Jis pats paleidžiamas iš naujo ir kitą kartą parodo trumpą ataskaitą. Pilnas žurnalas yra `.devspace-state\logs`. |

## Kūrimas iš šaltinio kodo

DevSpace 3 parašytas [Zig](https://ziglang.org) 0.15.2 kalba ir neturi kitų priklausomybių.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` paleidžia prisegtą kompiliatorių iš `tools\` (žr. [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI ir atsparumo testai yra `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ir [docs/RESILIENCE.md](../docs/RESILIENCE.md) aprašo dizainą ir testų rezultatus.

Versijos iki 3.0 buvo parašytos Go kalba. Tas kodas yra git istorijoje (žymoje arba commit prieš perėjimą); DevSpace 3 vieną kartą perskaito seną `.devspace\config.json` ir iš jo parašo `devspace.toml`.

Įtrauktų dalių licencijas rasite [NOTICE.md](../NOTICE.md).
