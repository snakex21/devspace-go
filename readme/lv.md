# DevSpace

**Ļaujiet ChatGPT, Claude vai citai AI lietotnei strādāt jūsu pašu datora projektos.**

DevSpace ir neliels lokāls MCP serveris Windows videi (ar logu) un Linux un macOS videi (konsoles programma, eksperimentāli). Jūsu AI lietotne savienojas ar to caur publisku tuneli un pēc tam var lasīt, meklēt, rediģēt un palaist kodu jūsu lokālajās mapēs. Faili paliek jūsu datorā, un nekas netiek augšupielādēts papildu pakalpojumā: DevSpace tikai atver tuneli un atbild uz AI lietotnes pieprasījumiem.

![DevSpace logs, darbojas](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [citas valodas](../README.md)

## Saturs

- [Ātrais starts](#ātrais-starts)
- [Linux un macOS (eksperimentāli)](#linux-un-macos-eksperimentāli)
- [Jauninājums no DevSpace 2.x](#jauninājums-no-devspace-2x)
- [Logs](#logs)
- [Iestatījumi](#iestatījumi)
- [Tuneļi un to secība](#tuneļi-un-to-secība)
- [Savienojums ar ChatGPT, Claude un Gemini](#savienojums-ar-chatgpt-claude-un-gemini)
- [Ko AI var darīt](#ko-ai-var-darīt)
- [Drošība](#drošība)
- [Atjauninājumi](#atjauninājumi)
- [Problēmu novēršana](#problēmu-novēršana)
- [Būvēšana no pirmkoda](#būvēšana-no-pirmkoda)

## Ātrais starts

1. Lejupielādējiet `devspace-gui.exe` no [Releases](https://github.com/snakex21/devspace-go/releases) un ievietojiet to atsevišķā mapē, piemēram, `C:\DevSpace`. `devspace.exe` ir tas pats serveris bez loga, konsolei.
2. Lai iegūtu pastāvīgu publisku adresi, bezmaksas reģistrējieties [ngrok](https://ngrok.com). Ievietojiet `ngrok.exe` mapē `tools` blakus DevSpace, vienreiz palaidiet `ngrok config add-authtoken <your token>` un nokopējiet savu bezmaksas statisko domēnu (piemēram, `name.ngrok-free.app`) no ngrok vadības paneļa.
3. Divreiz noklikšķiniet uz `devspace-gui.exe`. Pirmajā palaišanas reizē tas blakus sev ieraksta komentētu `devspace.toml` un palaiž serveri un tuneli.
4. Sadaļā **Iestatījumi** pievienojiet savas projektu mapes un ievietojiet ngrok domēnu, pēc tam noklikšķiniet uz **Saglabāt** un **Restartēt**.
5. Noklikšķiniet uz **Kopēt** blakus "MCP servera adrese" un pievienojiet šo adresi savā AI lietotnē (skatiet [Savienojums](#savienojums-ar-chatgpt-claude-un-gemini)).

Instalētājs un komandrindas nav vajadzīgi. Visi iestatījumi atrodas logā un failā `devspace.toml`; abi paliek sinhronizēti.

## Linux un macOS (eksperimentāli)

Kopš 3.1 katram laidienam ir arī konsoles pakotnes: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) un `devspace-macos-x64.tar.gz` (Intel). Tas ir tas pats serveris ar tiem pašiem rīkiem un tuneļiem kā `devspace.exe`, tikai bez loga: iestatījumi atrodas `devspace.toml`. Šīs pakotnes GitHub tiek automātiski veidotas un testētas, bet īstos datoros tās vēl maz izmantotas, tāpēc lūdzu ziņojiet par problēmām.

1. Lejupielādējiet savai sistēmai paredzēto pakotni un `SHA256SUMS` no [Releases](https://github.com/snakex21/devspace-go/releases), pārbaudiet to (`sha256sum -c SHA256SUMS --ignore-missing`, macOS sistēmā `shasum -a 256 -c SHA256SUMS --ignore-missing`) un izpakojiet: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` un, ja izpakošanas rīks ir zaudējis failu režīmu, `chmod +x devspace`. macOS sistēmā programma nav notarizēta; ja macOS to neatver, palaidiet `xattr -d com.apple.quarantine devspace` (tikai failam, kura summu jūs pārbaudījāt).
3. Palaidiet `./devspace`. Pirmajā palaišanas reizē tas ieraksta komentētu `devspace.toml` mapē `~/.config/devspace/` Linux sistēmā (`$XDG_CONFIG_HOME/devspace`, ja tas ir iestatīts) vai mapē `~/Library/Application Support/DevSpace/` macOS sistēmā, ar stāvokli `.devspace-state` blakus tam, un palaiž serveri un tuneli. Pārnēsājamai iestatīšanai ievietojiet `devspace.toml` blakus programmai: tad tiek izmantota šī mape. `--config FILE` izvēlas citu failu.
4. Tuneļu programmas: instalējiet `ngrok` vai `cloudflared` (jūsu `PATH` mainīgajā) vai ievietojiet tās mapē `tools` blakus programmai vai blakus `devspace.toml`; pinggy izmanto `ssh` (OpenSSH).
5. Rediģējiet `devspace.toml` (projektu mapes sadaļā `[workspaces]`, ngrok domēnu sadaļā `[tunnel.ngrok]`), pēc tam apturiet DevSpace ar Ctrl+C un palaidiet to vēlreiz. Nokopējiet MCP servera adresi no konsoles rāmja savā AI lietotnē (skatiet [Savienojums](#savienojums-ar-chatgpt-claude-un-gemini)).

Kas atšķiras no Windows:

- Rīks `bash` palaiž jūsu pieteikšanās čaulu `bash -l` (vai `sh`, ja bash nav); PowerShell 7 (`pwsh`) ar `shell = 'powershell'`.
- Pilna piekļuve bloķē arī atslēgu saišķus un atslēgu gredzenus (`~/Library/Keychains`, `~/.local/share/keyrings`), pārlūkprogrammu profilus un DevSpace paša iestatījumu mapi. `devspace.toml` un stāvokļa faili ir lasāmi tikai jūsu lietotājam.
- Kad komanda tiek apturēta, arī viss, ko tā palaida, tiek apturēts, izņemot programmas, kas tīšām atstāj tās sesiju (demoni, `setsid`).
- Nav automātisku atjauninājumu: lejupielādējiet jauno pakotni un nomainiet programmu.
- Automātiska palaišana kopā ar sistēmu nav iebūvēta. Ja to vēlaties, Linux izmantojiet systemd lietotāja pakalpojumu (`~/.config/systemd/user/devspace.service` ar `ExecStart=/path/to/devspace` un `Restart=on-failure`, pēc tam `systemctl --user enable --now devspace`) vai macOS LaunchAgent ar `KeepAlive`.

## Jauninājums no DevSpace 2.x

**DevSpace 3.0.0 bija paredzēts tikai Windows.** Sākot ar 3.1, Linux un macOS ir augstāk aprakstītās konsoles pakotnes (eksperimentāli); arī tur varat turpināt lietot DevSpace 2.x.

1. Aizveriet DevSpace 2.x.
2. Ievietojiet `devspace-gui.exe` (un `devspace.exe`, ja izmantojat konsoli) vecā DevSpace mapē vai jaunā mapē un divreiz noklikšķiniet uz `devspace-gui.exe`.
3. **Ievietojiet jauno adresi savā AI lietotnē.** DevSpace 2.x nebija slepena ceļa, tāpēc adrese jūsu AI lietotnē beidzas ar `/mcp` un caur tuneli vairs nedarbosies. Nokopējiet jauno **MCP servera adrese** no loga (tas beidzas ar `/mcp/<secret>`) un aizstājiet veco adresi AI lietotnē: noņemiet veco savienotāju un pievienojiet jaunu ar šo adresi.

Jūsu iestatījumi tiek pārnesti: pirmajā palaišanas reizē DevSpace 3 vienreiz nolasa veco `.devspace\config.json` (mapes, portu, piekļuves režīmu, tuneli, ngrok domēnu) un ieraksta `devspace.toml`. Mape `tools` (`ngrok.exe`, `cloudflared.exe`) tiek izmantota kā iepriekš. Ja izmantojat pastāvīgu Cloudflare adresi, novirziet to uz jauno tuneļa portu (skatiet [Tuneļi](#tuneļi-un-to-secība)).

## Logs

**Pārskats** rāda:

- **MCP servera adrese**: publisko adresi ar slepeno ceļu. Tā ir paslēpta, līdz noklikšķiniet uz **Rādīt**; **Kopēt** to nokopē;
- izmantoto **Tunelis** un tā stāvokli;
- **Lokālā adrese** (`http://127.0.0.1:7676/mcp`) un iestatījumu failu;
- **Sākt**, **Apturēt** un **Restartēt**, kā arī **Kā pieslēgties?**;
- **Žurnāls**: pa vienai rindai katram AI rīka izsaukumam (kas, kur, rezultāts un laiks), kā arī savienojuma ziņojumus un kļūdas. Filtrējiet to ar Visi / Rīki / Savienojums / Kļūdas vai meklējiet tajā.

![Kā savienoties](../docs/img/en-help.png)

Ja tajā pašā portā jau darbojas cits DevSpace (piemēram, konsoles versija), logs to paziņo un piedāvā **Pārņemt** vai **Tikai skatīt**.

DevSpace var sākt kopā ar Windows (saīsne Startup mapē) un var atrasties paziņojumu apgabalā. Paplātes ikona rāda stāvokli, un tās izvēlnē ir Rādīt, Kopēt adresi, Restartēt un Iziet.

## Iestatījumi

![Iestatījumi](../docs/img/en-settings-dark.png)

| Sadaļa | Ko jūs iestatāt |
|---|---|
| Lokālā adrese | Klausīšanās adrese (`127.0.0.1` = tikai šis dators, ieteicams) un ports (noklusējums `7676`). |
| Mapes | Projektu mapes, ko AI drīkst atvērt; pirmā ir noklusējuma. **Piekļuve ārpus projekta**: Viss dators (noklusējums), Norādītās mapes vai Tikai projekts. |
| Izskats un valoda | 47 valodas (vai Windows valoda), Gaišs, Tumšs vai Sistēmas motīvs, žurnāla detalizācijas līmenis. |
| Sākt | Palaist serveri un tuneli, atverot logu (noklusējums ieslēgts); palaist kopā ar Windows; paturēt ikonu paziņojumu apgabalā. |
| Tunelis | Tuneļu secība, ngrok domēns un `ngrok.exe` ceļš, pastāvīga Cloudflare adrese un tās žetons, slepenais ceļš. |
| Atjauninājumi | Pārbaudīt atjauninājumus un vai pārbaudīt palaišanas laikā (ne vairāk kā vienreiz dienā). |
| Atjaunot | **Atjaunot noklusējuma iestatījumus**: pašreizējais fails tiek saglabāts kā `devspace.toml.bak-<datums-laiks>`, un slepenais ceļš paliek, ja vien nepieprasāt jaunu. Katrai sadaļai ir arī savs **Atjaunot noklusējumus** links. |

Izmaiņas saglabājas ar **Saglabāt**. Dažas no tām (ports, tunelis) stājas spēkā pēc **Restartēt**; logs jums pateiks, kad tas nepieciešams.

## Tuneļi un to secība

AI lietotne darbojas mākonī, tāpēc tai nepieciešama publiska HTTPS adrese, kas ved uz jūsu datoru. DevSpace izmēģina tuneļus no saraksta augšas un izmanto pirmo, kas darbojas:

![Tuneļu secība](../docs/img/en-tunnels-dark.png)

| Tunelis | Adrese | Kas nepieciešams |
|---|---|---|
| Pastāvīga Cloudflare adrese | Jūsu pašu hosta nosaukums, nekad nemainās | Domēns Cloudflare un tuneļa žetons no Cloudflare Zero Trust; `cloudflared.exe` mapē `tools`. Cloudflare iestatiet tuneļa pakalpojumu uz `http://127.0.0.1:7677` (lokālais ports + 1). |
| **ngrok (ieteicams)** | Jūsu bezmaksas statiskais domēns, nekad nemainās | Bezmaksas ngrok konts, `ngrok.exe` mapē `tools`, authtoken, kas saglabāts ar `ngrok config add-authtoken`, un domēns sadaļā Iestatījumi. |
| Ātrais Cloudflare tunelis | Nejaušs, katrā palaišanas reizē jauns | `cloudflared.exe` mapē `tools`. Konts nav vajadzīgs. |
| pinggy | Nejaušs, katrā palaišanas reizē jauns | `ssh.exe` (iebūvēts Windows). Konts nav vajadzīgs; bezmaksas sesijām ir laika ierobežojums. |

Stabila adrese ir svarīga: ar nejaušu adresi pēc katras restartēšanas jums jāievieto jauna adrese AI lietotnē. Tāpēc ieteicams ngrok ar bezmaksas pastāvīgu domēnu. Lai izlaistu tuneli, noņemiet atzīmi, bultiņām mainiet secību vai failā `devspace.toml` iestatiet `provider = 'off'`, lai DevSpace darbotos tikai lokāli.

Kad tunelis pārtrūkst (miegs, tīkla maiņa, pakalpojumu sniedzēja ierobežojums), DevSpace to pamana un atkal savienojas, vajadzības gadījumā pārejot uz nākamo tuneli.

## Savienojums ar ChatGPT, Claude un Gemini

Nokopējiet **MCP servera adrese** no loga. Tas izskatās šādi: `https://name.ngrok-free.app/mcp/<secret>`. Pievienojiet to AI lietotnei kā attālu MCP serveri. DevSpace izmanto Streamable HTTP transportu un nepieprasa pierakstīšanos (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ieslēdziet Developer mode, pēc tam Create → ievietojiet adresi → Authentication: none.
- **Claude** (claude.ai vai darbvirsmas lietotne): Settings → Connectors → Add custom connector → ievietojiet adresi.
- **Gemini**: Gemini CLI savienojas ar MCP serveriem (`"httpUrl"` tā `settings.json`). Gemini tīmekļa lietotnei šī ceļveža rakstīšanas brīdī nebija pielāgotu savienotāju.

Izvēlņu nosaukumi AI lietotnēs var atšķirties atkarībā no versijas un valodas.

DevSpace ir pārbaudīts ar ChatGPT. Claude un Gemini ievēro to pašu MCP standartu, bet vēl nav pārbaudīti ar DevSpace.

## Ko AI var darīt

AI atver vienu no jūsu projektu mapēm kā darba vietu un pēc tam izmanto šos rīkus:

| Rīks | Ko tas dara |
|---|---|
| `open_workspace`, `open_default_workspace` | Atver projekta mapi (un nolasa tās `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lasa failus, raksta tos, maina to daļas. |
| `mkdir`, `move`, `ls` | Izveido mapes, pārvieto vai pārdēvē, uzskaita. |
| `grep`, `glob` | Meklē saturu un failu nosaukumus. |
| `bash`, `bash_jobs` | Palaiž komandas (pēc noklusējuma PowerShell; var izvēlēties cmd, pwsh vai bash), arī garas komandas fonā, ko var apturēt no loga. |

## Drošība

- **Slepenais ceļš.** Publiskā adrese beidzas ar `/mcp/<secret>`. Pieprasījumi caur tuneli bez tā saņem `404`. Tas neļauj svešiniekiem, kas atrod jūsu tuneļa adresi, piekļūt. Ar pilnu adresi rīkojieties kā ar paroli. Ja tā ir noplūdusi, sadaļā Iestatījumi noklikšķiniet uz **Ģenerēt jaunu** un ievietojiet jauno adresi AI lietotnē.
- **Piekļuve visam diskam ir noklusējums.** Ar "Viss dators" AI var lasīt un rakstīt jebkurā jūsu disku mapē, ne tikai atvērtajā projektā. Akreditācijas datu glabātuves (SSH atslēgas, pārlūkprogrammu paroles un tamlīdzīgi) un pats DevSpace iestatījumi vienmēr ir bloķēti. Lai ierobežotu piekļuvi, izvēlieties **Norādītās mapes** vai **Tikai projekts**. Katra piekļuve ārpus projekta tiek ierakstīta failā `.devspace-state\outside-access.log`. Tas arī nozīmē, ka AI var mainīt programmas, ko DevSpace palaiž (piemēram, `tools\ngrok.exe`), un izpildīt komandas ar jūsu lietotāja tiesībām, tāpēc izmantojiet to tikai ar AI lietotnēm un čatiem, kuriem uzticaties.
- **Tuneļa trafikam ir savs ports.** Tuneļi pārsūta uz atsevišķu portu `127.0.0.1` (lokālais ports + 1, noklusējums `7677`). Viss, kas tur ierodas, tiek uzskatīts par nākušu no interneta un prasa slepeno ceļu, neatkarīgi no tā, ko saka tā galvenes. Lokālais ports atbild tikai šī datora programmām; pieprasījumi no tuneļa programmām ar pārsūtīšanas galvenēm vai ar atkārtotu `Host` galveni tiek noraidīti vai uzskatīti par attāliem. Šis ports nekad pats nepārvietojas: ja tas ir aizņemts, DevSpace nesāk darbu un nosauc programmu, kas to izmanto. Logā un konsolē redzams tuneļa ports.
- **DevSpace paša noslēpumi ir bloķēti.** `devspace.toml` un visas tā kopijas (piemēram, `devspace.toml.bak-...`), mape `.devspace-state` un `cloudflare-tunnel.json` nevar tikt lasīti vai mainīti ar failu rīkiem, jebkurā mapē un jebkurā piekļuves režīmā.
- **Slepenā ceļa izslēgšana**, ja ir iestatīts tunelis, prasa apstiprinājumu, un logs rāda sarkanu brīdinājumu, kamēr tas ir izslēgts.
- **Komandas tiek izpildītas jūsu vārdā.** Rīks `bash` palaiž komandas ar jūsu Windows konta tiesībām. Savienojiet tikai AI lietotnes, kurām uzticaties, un sekojiet žurnālam.
- **Tikai lokāli.** Ar `provider = 'off'` no ārpuses nekas nav sasniedzams; serveris klausās `127.0.0.1`.

## Atjauninājumi

**Iestatījumi → Atjauninājumi → Pārbaudīt atjauninājumus** pārbauda šī repozitorija [GitHub laidienus](https://github.com/snakex21/devspace-go/releases). Ja "Pārbaudīt, startējot DevSpace (ne vairāk kā reizi dienā)" ir ieslēgts (noklusējums), pārbaude notiek ne vairāk kā vienreiz dienā, un tā tikai informē; bez jūsu klikšķa nekas netiek instalēts.

**Lejupielādēt un instalēt** lejupielādē `devspace-gui.exe`, `devspace.exe` un `SHA256SUMS` un pārbauda abus failus pēc kontrolsummām. Ja summa nesakrīt, nekas nemainās. Pretējā gadījumā DevSpace aizveras, nomaina savus failus, iepriekšējos saglabā kā `.old` un atkal startē. **Kas jauns** rāda laidiena piezīmes. **Atjaunot iepriekšējo versiju** atjauno `.old` failus.

Atjaunināšana neskar jūsu `devspace.toml` un mapi `.devspace-state`. Linux un macOS sistēmās nav automātiskas atjaunināšanas: lejupielādējiet jauno pakotni no GitHub laidieniem.

## Problēmu novēršana

| Problēma | Ko darīt |
|---|---|
| "Port 7676 is in use" | Portu izmanto cita programma. Logs norāda tās nosaukumu; izvēlieties citu portu sadaļā Iestatījumi vai aizveriet citu programmu. Ja tas ir cits DevSpace, izmantojiet Pārņemt. |
| Tunelis nesākas | Pārbaudiet žurnālu (filtrs Savienojums). ngrok gadījumā: vai `ngrok.exe` ir mapē `tools`, vai authtoken ir saglabāts, vai domēns ir pareizs? DevSpace tad mēģina nākamo tuneli. |
| AI lietotne nevar savienoties | Vēlreiz nokopējiet adresi (tai jābeidzas ar jūsu slepeno ceļu), pārbaudiet, vai stāvoklis ir "Darbojas" un vai tunelis rāda "ngrok — darbojas". Ar nejaušu tuneli adrese mainās katrā palaišanas reizē. |
| Pēc restartēšanas adrese ir mainījusies | Izmantojiet stabilu tuneli: ngrok ar statisku domēnu vai pastāvīgu Cloudflare adresi. |
| Iestatījumi ir sabojāti | Iestatījumi → Atjaunot → Atjaunot noklusējuma iestatījumus. Vecais fails paliek kā `devspace.toml.bak-...`. |
| DevSpace avarēja | Tas pats atkal sāk darbu un nākamreiz parāda īsu ziņojumu. Pilns žurnāls atrodas `.devspace-state\logs`. |

## Būvēšana no pirmkoda

DevSpace 3 ir rakstīts ar [Zig](https://ziglang.org) 0.15.2 un nav citu atkarību.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` palaiž piesaistīto kompilatoru no `tools\` (skatiet [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI un noturības testi atrodas `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) un [docs/RESILIENCE.md](../docs/RESILIENCE.md) apraksta dizainu un testu rezultātus.

Versijas pirms 3.0 bija rakstītas Go valodā. Šis kods ir git vēsturē (tagā vai commit pirms pārejas); DevSpace 3 vienreiz nolasa šo versiju veco `.devspace\config.json` un no tā ieraksta `devspace.toml`.

Par iekļauto daļu licencēm skatiet [NOTICE.md](../NOTICE.md).
