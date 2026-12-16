# DevSpace

[English](../README.md) · [Polski](pl.md) · [citas valodas](../README.md)

**Ļaujiet ChatGPT, Claude vai citai AI lietotnei strādāt jūsu Windows datorā esošajos projektos.**

DevSpace ir neliels lokāls MCP serveris operētājsistēmai Windows. Jūsu AI lietotne savienojas ar to caur publisku tuneli un pēc tam var lasīt, meklēt, rediģēt un palaist kodu jūsu lokālajās mapēs. Faili paliek jūsu datorā, un nekas netiek augšupielādēts citā pakalpojumā: DevSpace tikai atver tuneli un atbild uz AI lietotnes pieprasījumiem.

![DevSpace logs, darbojas](../docs/img/en-overview-dark.png)

## Saturs

- [Ātrais starts](#ātrais-starts)
- [Logs](#logs)
- [Iestatījumi](#iestatījumi)
- [Tuneļi un to secība](#tuneļi-un-to-secība)
- [ChatGPT, Claude un Gemini savienošana](#chatgpt-claude-un-gemini-savienošana)
- [Ko AI var darīt](#ko-ai-var-darīt)
- [Drošība](#drošība)
- [Atjauninājumi](#atjauninājumi)
- [Problēmu novēršana](#problēmu-novēršana)
- [Būvēšana no pirmkoda](#būvēšana-no-pirmkoda)

## Ātrais starts

1. Lejupielādējiet `devspace-gui.exe` no [Releases](https://github.com/snakex21/devspace-go/releases) un ievietojiet to atsevišķā mapē, piemēram, `C:\DevSpace`. `devspace.exe` ir tas pats serveris bez loga, konsolei.
2. Lai iegūtu pastāvīgu publisku adresi, izveidojiet bezmaksas [ngrok](https://ngrok.com) kontu. Ievietojiet `ngrok.exe` mapē `tools` blakus DevSpace, vienreiz palaidiet `ngrok config add-authtoken <your token>` un no ngrok vadības paneļa nokopējiet savu bezmaksas statisko domēnu (piemēram, `name.ngrok-free.app`).
3. Divreiz noklikšķiniet uz `devspace-gui.exe`. Pirmajā palaišanas reizē tas blakus ieraksta `devspace.toml` ar komentāriem un palaiž serveri un tuneli.
4. Cilnē **Iestatījumi** pievienojiet savas projektu mapes un ievietojiet ngrok domēnu, pēc tam noklikšķiniet uz **Saglabāt** un **Restartēt**.
5. Noklikšķiniet uz **Kopēt** blakus "MCP servera adrese" un pievienojiet šo adresi savā AI lietotnē (skat. [Savienošana](#chatgpt-claude-un-gemini-savienošana)).

Instalētājs un komandrinda nav vajadzīgi. Visi iestatījumi atrodas logā un failā `devspace.toml`; abi vienmēr ir sinhronizēti.

## Logs

**Pārskats** parāda:

- **MCP servera adrese**: publisko adresi ar slepeno ceļu. Tā ir paslēpta, līdz noklikšķiniet uz **Rādīt**; **Kopēt** to nokopē;
- izmantoto **Tunelis** un tā stāvokli;
- **Lokālā adrese** (`http://127.0.0.1:7676/mcp`) un iestatījumu failu;
- **Sākt**, **Apturēt** un **Restartēt**, kā arī **Kā pieslēgties?**;
- **Žurnāls**: pa vienai rindai katram AI veiktajam rīka izsaukumam (kas, kur, rezultāts un laiks), kā arī savienojuma ziņojumi un kļūdas. Filtrējiet to ar Visi / Rīki / Savienojums / Kļūdas vai meklējiet tajā.

![Kā savienoties](../docs/img/en-help.png)

Ja tajā pašā portā jau darbojas cits DevSpace (piemēram, konsoles versija), logs to paziņo un piedāvā **Pārņemt** vai **Tikai skatīt**.

DevSpace var startēt kopā ar Windows (saīsne jūsu Startup mapē) un var atrasties paziņojumu apgabalā. Paplātes ikona rāda stāvokli, un tās izvēlnē ir Rādīt, Kopēt adresi, Restartēt un Iziet.

## Iestatījumi

![Iestatījumi](../docs/img/en-settings-dark.png)

| Sadaļa | Ko jūs iestatāt |
|---|---|
| Lokālā adrese | Klausīšanās adrese (`127.0.0.1` = tikai šis dators, ieteicams) un ports (noklusējums `7676`). |
| Mapes | Projektu mapes, ko AI drīkst atvērt; pirmā ir noklusējuma. **Piekļuve ārpus projekta**: Viss dators (noklusējums), Norādītās mapes vai Tikai projekts. |
| Izskats un valoda | 48 valodas (vai Windows valoda), Gaišs, Tumšs vai Sistēmas motīvs un žurnāla detalizācijas līmenis. |
| Sākt | Servera un tuneļa palaišana, atverot logu (noklusējumā ieslēgts); palaišana kopā ar Windows; ikonas turēšana paziņojumu apgabalā. |
| Tunelis | Tuneļu secība, ngrok domēns un `ngrok.exe` ceļš, pastāvīga Cloudflare adrese un tās marķieris, slepenais ceļš. |
| Atjauninājumi | Pārbaudīt atjauninājumus un vai pārbaudīt palaižot (ne vairāk kā reizi dienā). |
| Atjaunot | **Atjaunot noklusējuma iestatījumus**: pašreizējais fails tiek saglabāts kā `devspace.toml.bak-<date-time>`, un slepenais ceļš paliek, ja vien nelūdzat jaunu. Katrai sadaļai ir arī sava saite **Atjaunot noklusējumus**. |

Izmaiņas saglabā ar **Saglabāt**. Dažas no tām (ports, tunelis) stājas spēkā pēc **Restartēt**; logs jums pateiks, kad tas ir vajadzīgs.

## Tuneļi un to secība

AI lietotne darbojas mākonī, tāpēc tai ir vajadzīga publiska HTTPS adrese, kas ved uz jūsu datoru. DevSpace izmēģina tuneļus no saraksta augšas un izmanto pirmo, kas darbojas:

![Tuneļu secība](../docs/img/en-tunnels-dark.png)

| Tunelis | Adrese | Kas nepieciešams |
|---|---|---|
| Pastāvīga Cloudflare adrese | Jūsu pašu resursdatora nosaukums, nekad nemainās | Domēns Cloudflare un tuneļa marķieris no Cloudflare Zero Trust; `cloudflared.exe` mapē `tools`. |
| **ngrok (ieteicams)** | Jūsu bezmaksas statiskais domēns, nekad nemainās | Bezmaksas ngrok konts, `ngrok.exe` mapē `tools`, authtoken, kas saglabāts ar `ngrok config add-authtoken`, un domēns cilnē Iestatījumi. |
| Ātrais Cloudflare tunelis | Nejaušs, katrā palaišanā jauns | `cloudflared.exe` mapē `tools`. Konts nav vajadzīgs. |
| pinggy | Nejaušs, katrā palaišanā jauns | `ssh.exe` (iebūvēts operētājsistēmā Windows). Konts nav vajadzīgs; bezmaksas sesijām ir laika ierobežojums. |

Stabila adrese ir svarīga: ar nejaušu adresi pēc katras restartēšanas jaunā adrese AI lietotnē ir jāievieto no jauna. Tāpēc ieteicamā izvēle ir ngrok ar bezmaksas statisko domēnu. Lai izlaistu tuneli, noņemiet atzīmi, bultiņām mainiet secību vai failā `devspace.toml` iestatiet `provider = 'off'`, lai DevSpace darbotos tikai lokāli.

Kad tunelis pārtrūkst (miegs, tīkla maiņa, pakalpojumu sniedzēja ierobežojums), DevSpace to pamana un atkal savienojas, vajadzības gadījumā pārslēdzoties uz nākamo tuneli.

## ChatGPT, Claude un Gemini savienošana

Nokopējiet **MCP servera adrese** no loga. Tā izskatās kā `https://name.ngrok-free.app/mcp/<secret>`. Pievienojiet to savai AI lietotnei kā attālu MCP serveri. DevSpace izmanto Streamable HTTP transportu un nepieprasa pierakstīšanos (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ieslēdziet Developer mode, pēc tam Create → ievietojiet adresi → Authentication: none.
- **Claude** (claude.ai vai darbvirsmas lietotne): Settings → Connectors → Add custom connector → ievietojiet adresi.
- **Gemini**: Gemini CLI savienojas ar MCP serveriem (`"httpUrl"` tā `settings.json` failā). Gemini tīmekļa lietotnē šī apraksta rakstīšanas laikā pielāgotu savienotāju nebija.

Izvēlņu nosaukumi AI lietotnēs var atšķirties atkarībā no versijas un valodas.

DevSpace ir pārbaudīts ar ChatGPT. Claude un Gemini ievēro to pašu MCP standartu, bet ar DevSpace vēl nav pārbaudīti.

## Ko AI var darīt

AI atver vienu no jūsu projektu mapēm kā darba vidi un pēc tam izmanto šos rīkus:

| Rīks | Ko tas dara |
|---|---|
| `open_workspace`, `open_default_workspace` | Atver projekta mapi (un nolasa tās `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Nolasa failus, raksta tos, maina to daļas. |
| `mkdir`, `move`, `ls` | Izveido mapes, pārvieto vai pārdēvē, uzskaita. |
| `grep`, `glob` | Meklē saturā un failu nosaukumos. |
| `bash`, `bash_jobs` | Palaiž komandas (pēc noklusējuma PowerShell; cmd, pwsh vai bash, ja izvēlaties), arī garas komandas fonā, ko var apturēt no loga. |

## Drošība

- **Slepenais ceļš.** Publiskā adrese beidzas ar `/mcp/<secret>`. Pieprasījumi caur tuneli bez tā saņem `404`. Tas attur svešus cilvēkus, kuri atrod jūsu tuneļa adresi. Ar pilnu adresi rīkojieties kā ar paroli. Ja tā noplūst, noklikšķiniet uz **Ģenerēt jaunu** cilnē Iestatījumi un ievietojiet jauno adresi AI lietotnē.
- **Piekļuve visam diskam ir noklusējums.** Ar "Viss dators" AI var lasīt un rakstīt jebkurā mapē jūsu diskos, ne tikai atvērtajā projektā. Akreditācijas datu glabātuves (SSH atslēgas, pārlūka paroles un tamlīdzīgi) un paša DevSpace iestatījumi vienmēr ir bloķēti. Lai ierobežotu piekļuvi, izvēlieties **Norādītās mapes** vai **Tikai projekts**. Katra piekļuve ārpus projekta tiek ierakstīta `.devspace-state\outside-access.log`.
- **Komandas tiek izpildītas jūsu vārdā.** `bash` rīks palaiž komandas ar jūsu Windows konta tiesībām. Savienojiet tikai AI lietotnes, kurām uzticaties, un uzraugiet žurnālu.
- **Tikai lokāli.** Ar `provider = 'off'` no ārpuses nekas nav sasniedzams; serveris klausās uz `127.0.0.1`.

## Atjauninājumi

**Iestatījumi → Atjauninājumi → Pārbaudīt atjauninājumus** pārbauda šī repozitorija [GitHub laidienus](https://github.com/snakex21/devspace-go/releases). Ar ieslēgtu "Pārbaudīt, startējot DevSpace (ne vairāk kā reizi dienā)" (noklusējums) pārbaude notiek ne vairāk kā reizi dienā, un tā tikai paziņo; bez jūsu klikšķa nekas netiek instalēts.

**Lejupielādēt un instalēt** lejupielādē `devspace-gui.exe`, `devspace.exe` un `SHA256SUMS` un pārbauda abus failus pret kontrolsummām. Ja kontrolsumma nesakrīt, nekas nemainās. Pretējā gadījumā DevSpace aizveras, nomaina savus failus, iepriekšējos saglabā kā `.old` un restartējas. **Kas jauns** parāda laidiena piezīmes. **Atjaunot iepriekšējo versiju** atjauno `.old` failus.

Jūsu `devspace.toml` un mape `.devspace-state` atjauninājums neskar.

## Problēmu novēršana

| Problēma | Ko darīt |
|---|---|
| "Port 7676 is in use" | Portu izmanto cita programma. Logs norāda tās nosaukumu; cilnē Iestatījumi izvēlieties citu portu vai aizveriet otru programmu. Ja tas ir cits DevSpace, izmantojiet Pārņemt. |
| Tunelis nesākas | Pārbaudiet žurnālu (filtrs Savienojums). ngrok gadījumā: vai `ngrok.exe` ir mapē `tools`, vai authtoken ir saglabāts, vai domēns ir pareizs? Tad DevSpace izmēģina nākamo tuneli. |
| AI lietotne nevar savienoties | Nokopējiet adresi vēlreiz (tai jābeidzas ar jūsu slepeno ceļu), pārbaudiet, vai stāvoklis ir "Darbojas", un vai tunelis rāda "ngrok — darbojas". Ar nejaušu tuneli adrese mainās katrā palaišanā. |
| Pēc restartēšanas adrese mainījās | Izmantojiet stabilu tuneli: ngrok ar statisko domēnu vai pastāvīgu Cloudflare adresi. |
| Iestatījumi ir sabojāti | Iestatījumi → Atjaunot → Atjaunot noklusējuma iestatījumus. Vecais fails paliek kā `devspace.toml.bak-...`. |
| DevSpace avarēja | Tas pats restartējas un nākamreiz parāda īsu pārskatu. Pilnais žurnāls atrodas `.devspace-state\logs`. |

## Būvēšana no pirmkoda

DevSpace 3 ir rakstīts valodā [Zig](https://ziglang.org) 0.15.2, un tam nav citu atkarību.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` palaiž piespraustu kompilatoru no `tools\` (skat. [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI un noturības testi atrodas `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) un [docs/RESILIENCE.md](../docs/RESILIENCE.md) apraksta dizainu un testu rezultātus.

Versijas pirms 3.0 bija rakstītas Go valodā. Šis kods ir git vēsturē (tags vai commit pirms pārejas); DevSpace 3 vienreiz nolasa veco failu `.devspace\config.json` un no tā ieraksta `devspace.toml`.

Par iekļautajām daļām licences skatiet [NOTICE.md](../NOTICE.md).
