# DevSpace

**Ruhusu ChatGPT, Claude au programu nyingine ya AI ifanye kazi kwenye miradi ya kompyuta yako.**

DevSpace ni seva ndogo ya MCP ya ndani kwa Windows (yenye dirisha), na kwa Linux na macOS (programu ya koni, majaribio). Programu yako ya AI inaunganishwa nayo kupitia tuneli ya umma, kisha inaweza kusoma, kutafuta, kuhariri na kuendesha msimbo katika folda zako za ndani. Faili zinabaki kwenye kompyuta yako, na hakuna kinachopakiwa kwenye huduma ya ziada: DevSpace hufungua tuneli tu na kujibu maombi ya programu ya AI.

![Dirisha la DevSpace, likiendesha](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [lugha nyingine](../README.md)

## Yaliyomo

- [Kuanza haraka](#kuanza-haraka)
- [Linux na macOS (majaribio)](#linux-na-macos-majaribio)
- [Kuboresha kutoka DevSpace 2.x](#kuboresha-kutoka-devspace-2x)
- [Dirisha](#dirisha)
- [Mipangilio](#mipangilio)
- [Tuneli na mpangilio wake](#tuneli-na-mpangilio-wake)
- [Kuunganisha ChatGPT, Claude na Gemini](#kuunganisha-chatgpt-claude-na-gemini)
- [AI inaweza kufanya nini](#ai-inaweza-kufanya-nini)
- [Usalama](#usalama)
- [Masasisho](#masasisho)
- [Utatuzi wa matatizo](#utatuzi-wa-matatizo)
- [Kujenga kutoka msimbo chanzo](#kujenga-kutoka-msimbo-chanzo)

## Kuanza haraka

1. Pakua `devspace-gui.exe` kutoka [Releases](https://github.com/snakex21/devspace-go/releases) na uiweke kwenye folda yake, kwa mfano `C:\DevSpace`. `devspace.exe` ni seva ile ile bila dirisha, kwa koni.
2. Kwa anwani ya umma thabiti, pata akaunti ya bure ya [ngrok](https://ngrok.com). Weka `ngrok.exe` kwenye folda ya `tools` karibu na DevSpace, endesha `ngrok config add-authtoken <your token>` mara moja, kisha nakili kikoa chako cha bure kisichobadilika (kwa mfano `name.ngrok-free.app`) kutoka kwenye dashibodi ya ngrok.
3. Bofya mara mbili `devspace-gui.exe`. Kuanza kwa mara ya kwanza, huandika faili la `devspace.toml` lenye maoni karibu nalo na kuanzisha seva na tuneli.
4. Katika **Mipangilio**, ongeza folda za miradi yako na ubandike kikoa cha ngrok, kisha bofya **Hifadhi** na **Anzisha upya**.
5. Bofya **Nakili** karibu na "Anwani ya seva ya MCP" na uweke anwani hiyo kwenye programu yako ya AI (ona [Kuunganisha](#kuunganisha-chatgpt-claude-na-gemini)).

Hakuna kisakinishi wala mstari wa amri unaohitajika. Mipangilio yote iko kwenye dirisha na kwenye `devspace.toml`; zote mbili zinasawazishwa kila wakati.

## Linux na macOS (majaribio)

Tangu 3.1, kila toleo pia lina vifurushi vya koni: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) na `devspace-macos-x64.tar.gz` (Intel). Ni seva ile ile yenye zana na tuneli zile zile kama `devspace.exe`, bila dirisha: mipangilio iko kwenye `devspace.toml`. Vifurushi hivi hujengwa na kujaribiwa kiotomatiki kwenye GitHub, lakini bado havijatumiwa sana kwenye kompyuta halisi, kwa hiyo tafadhali ripoti matatizo.

1. Pakua kifurushi cha mfumo wako na `SHA256SUMS` kutoka [Releases](https://github.com/snakex21/devspace-go/releases), kikague (`sha256sum -c SHA256SUMS --ignore-missing`, kwenye macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) kisha kifungue: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` na, ikiwa zana yako ya kufungua imepoteza ruhusa, `chmod +x devspace`. Kwenye macOS programu haijathibitishwa (notarized); macOS ikikataa kuifungua, endesha `xattr -d com.apple.quarantine devspace` (kwa faili ambalo jumla yake umeikagua tu).
3. Endesha `./devspace`. Kuanza kwa mara ya kwanza huandika `devspace.toml` yenye maoni kwenye `~/.config/devspace/` kwenye Linux (au `$XDG_CONFIG_HOME/devspace` ikiwa imewekwa) au `~/Library/Application Support/DevSpace/` kwenye macOS, hali yake ikiwa kwenye `.devspace-state` karibu nayo, kisha huanzisha seva na tuneli. Kwa usanidi unaobebeka, weka `devspace.toml` karibu na programu: folda hiyo ndiyo itakayotumika. `--config FILE` huchagua faili jingine.
4. Programu za tuneli: sakinisha `ngrok` au `cloudflared` (kwenye `PATH` yako) au uziweke kwenye folda ya `tools` karibu na programu au karibu na `devspace.toml`; pinggy hutumia `ssh` (OpenSSH).
5. Hariri `devspace.toml` (folda za miradi chini ya `[workspaces]`, kikoa cha ngrok chini ya `[tunnel.ngrok]`), kisha simamisha DevSpace kwa Ctrl+C na uanze tena. Nakili anwani ya seva ya MCP kutoka kisanduku kwenye koni kwenye programu yako ya AI (ona [Kuunganisha](#kuunganisha-chatgpt-claude-na-gemini)).

Tofauti na Windows:

- Zana ya `bash` huendesha shell yako ya kuingia `bash -l` (au `sh` ikiwa hakuna bash); PowerShell 7 (`pwsh`) yenye `shell = 'powershell'`.
- Ufikiaji kamili pia huzuia keychains na keyrings (`~/Library/Keychains`, `~/.local/share/keyrings`), profaili za vivinjari na folda ya mipangilio ya DevSpace yenyewe. `devspace.toml` na faili za hali zinaweza kusomwa na wewe tu.
- Amri inapositishwa, kila kitu ilichoanzisha pia kinasitishwa, isipokuwa programu zinazoacha kikao chake kwa makusudi (daemons, `setsid`).
- Hakuna masasisho ya kiotomatiki: pakua kifurushi kipya na ubadilishe programu.
- Kuanza pamoja na mfumo hakujajengwa ndani. Ukitaka, tumia huduma ya mtumiaji ya systemd kwenye Linux (`~/.config/systemd/user/devspace.service` yenye `ExecStart=/path/to/devspace` na `Restart=on-failure`, kisha `systemctl --user enable --now devspace`) au LaunchAgent yenye `KeepAlive` kwenye macOS.

## Kuboresha kutoka DevSpace 2.x

**DevSpace 3.0.0 ilikuwa kwa Windows pekee.** Kuanzia 3.1, Linux na macOS zina vifurushi vya koni hapo juu (majaribio); unaweza pia kuendelea kutumia DevSpace 2.x kwenye mifumo hiyo.

1. Funga DevSpace 2.x.
2. Weka `devspace-gui.exe` (na `devspace.exe` ukitumia koni) kwenye folda ya DevSpace yako ya zamani, au kwenye folda mpya, kisha bofya mara mbili `devspace-gui.exe`.
3. **Bandika anwani mpya kwenye programu yako ya AI.** DevSpace 2.x haikuwa na njia ya siri, kwa hivyo anwani kwenye programu yako ya AI inaishia na `/mcp` na haitafanya kazi tena kupitia tuneli. Nakili **Anwani ya seva ya MCP** mpya kutoka dirishani (inaishia na `/mcp/<secret>`) na ubadilishe anwani ya zamani kwenye programu yako ya AI: ondoa kiunganishi cha zamani na uongeze kipya chenye anwani hii.

Mipangilio yako inahamia: kuanza kwa mara ya kwanza, DevSpace 3 husoma mara moja `.devspace\config.json` ya zamani (folda, mlango, hali ya ufikiaji, tuneli, kikoa cha ngrok) na kuandika `devspace.toml`. Folda ya `tools` (`ngrok.exe`, `cloudflared.exe`) hutumika kama awali. Ukitumia anwani ya kudumu ya Cloudflare, ielekeze kwenye mlango mpya wa tuneli (ona [Tuneli](#tuneli-na-mpangilio-wake)).

## Dirisha

**Muhtasari** inaonyesha:

- **Anwani ya seva ya MCP**: anwani ya umma yenye njia ya siri. Imefichwa hadi ubofye **Onyesha**; **Nakili** huinakili;
- **Tuneli** inayotumika na hali yake;
- **Anwani ya ndani** (`http://127.0.0.1:7676/mcp`) na faili la mipangilio;
- **Anza**, **Simamisha** na **Anzisha upya**, pamoja na **Nitaunganishaje?**;
- **Kumbukumbu**: mstari mmoja kwa kila wito wa zana ambao AI hufanya (nini, wapi, matokeo na muda), pamoja na ujumbe wa muunganisho na hitilafu. Ichuje kwa Zote / Zana / Muunganisho / Hitilafu, au itafute.

![Jinsi ya kuunganisha](../docs/img/en-help.png)

Ikiwa DevSpace nyingine tayari inaendesha kwenye mlango uleule (kwa mfano toleo la koni), dirisha linasema hivyo na kutoa **Chukua** au **Tazama tu**.

DevSpace inaweza kuanza pamoja na Windows (njia ya mkato kwenye folda ya Startup) na inaweza kuishi kwenye eneo la arifa. Ikoni ya eneo la arifa inaonyesha hali, na menyu yake ina Onyesha, Nakili anwani, Anzisha upya na Toka.

## Mipangilio

![Mipangilio](../docs/img/en-settings-dark.png)

| Sehemu | Unachoweka |
|---|---|
| Anwani ya ndani | Anwani ya kusikiliza (`127.0.0.1` = kompyuta hii tu, inapendekezwa) na mlango (chaguo-msingi `7676`). |
| Folda | Folda za miradi ambazo AI inaweza kufungua; ya kwanza ndiyo chaguo-msingi. **Ufikiaji nje ya mradi**: Kompyuta nzima (chaguo-msingi), Folda zilizoorodheshwa, au Mradi pekee. |
| Muonekano na lugha | Lugha 47 (au lugha ya Windows), mandhari ya Angavu, Giza au Mfumo, na kiwango cha maelezo ya jarida. |
| Anza | Anzisha seva na tuneli dirisha linapofunguka (chaguo-msingi imewashwa); anza na Windows; weka ikoni kwenye eneo la arifa. |
| Tuneli | Mpangilio wa tuneli, kikoa cha ngrok na njia ya `ngrok.exe`, anwani ya kudumu ya Cloudflare na tokeni yake, njia ya siri. |
| Masasisho | Angalia masasisho, na kama ikague wakati wa kuanza (si zaidi ya mara moja kwa siku). |
| Rejesha | **Rejesha mipangilio chaguo-msingi**: faili la sasa huhifadhiwa kama `devspace.toml.bak-<date-time>`, na njia ya siri hubaki isipokuwa uombe mpya. Kila sehemu pia ina kiungo chake **Rejesha chaguo-msingi**. |

Mabadiliko huhifadhiwa kwa **Hifadhi**. Baadhi yake (mlango, tuneli) hutumika baada ya **Anzisha upya**; dirisha litakuambia.

## Tuneli na mpangilio wake

Programu ya AI inaendeshwa wingu, kwa hivyo inahitaji anwani ya umma ya HTTPS inayoelekeza kwenye kompyuta yako. DevSpace hujaribu tuneli kuanzia juu ya orodha na kutumia ya kwanza inayofanya kazi:

![Mpangilio wa tuneli](../docs/img/en-tunnels-dark.png)

| Tuneli | Anwani | Inachohitaji |
|---|---|---|
| Anwani ya kudumu ya Cloudflare | Jina lako la mwenyeji, halibadiliki kamwe | Kikoa kwenye Cloudflare na tokeni ya tuneli kutoka Cloudflare Zero Trust; `cloudflared.exe` kwenye `tools`. Katika Cloudflare, weka huduma ya tuneli iwe `http://127.0.0.1:7677` (mlango wa ndani + 1). |
| **ngrok (inapendekezwa)** | Kikoa chako cha bure kisichobadilika, hakibadiliki kamwe | Akaunti ya bure ya ngrok, `ngrok.exe` kwenye `tools`, authtoken iliyohifadhiwa kwa `ngrok config add-authtoken`, na kikoa kwenye Mipangilio. |
| Tuneli ya haraka ya Cloudflare | Ya nasibu, mpya kila kuanza | `cloudflared.exe` kwenye `tools`. Hakuna akaunti. |
| pinggy | Ya nasibu, mpya kila kuanza | `ssh.exe` (imejengwa ndani ya Windows). Hakuna akaunti; vipindi vya bure vina kikomo cha muda. |

Anwani thabiti ni muhimu: ukiwa na ya nasibu, lazima ubandike anwani mpya kwenye programu yako ya AI baada ya kila kuanzisha upya. Ndiyo sababu ngrok yenye kikoa cha bure kisichobadilika inapendekezwa. Ondoa alama kwenye tuneli ili kuiruka, tumia mishale kubadilisha mpangilio, au weka `provider = 'off'` kwenye `devspace.toml` ili DevSpace ibaki ya ndani tu.

Tuneli inapokatika (usingizi, mabadiliko ya mtandao, kikomo cha mtoa huduma), DevSpace hugundua na kuunganisha tena, ikibadilisha hadi tuneli inayofuata ikihitajika.

## Kuunganisha ChatGPT, Claude na Gemini

Nakili **Anwani ya seva ya MCP** kutoka dirishani. Inaonekana hivi: `https://name.ngrok-free.app/mcp/<secret>`. Iongeze kwenye programu yako ya AI kama seva ya mbali ya MCP. DevSpace hutumia usafirishaji wa Streamable HTTP na haihitaji kuingia (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → washa Developer mode, kisha Create → bandika anwani → Authentication: none.
- **Claude** (claude.ai au programu ya eneo-kazi): Settings → Connectors → Add custom connector → bandika anwani.
- **Gemini**: Gemini CLI huunganisha kwenye seva za MCP (`"httpUrl"` kwenye `settings.json` yake). Programu ya wavuti ya Gemini haikuwa na viunganishi maalum wakati huu uliandikwa.

DevSpace imejaribiwa na ChatGPT. Claude na Gemini hufuata kiwango kilekile cha MCP lakini bado hazijajaribiwa na DevSpace.

Majina ya menyu katika programu za AI yanaweza kutofautiana kulingana na toleo na lugha.

## AI inaweza kufanya nini

AI hufungua mojawapo ya folda zako za miradi kama eneo la kazi kisha hutumia zana hizi:

| Zana | Inachofanya |
|---|---|
| `open_workspace`, `open_default_workspace` | Kufungua folda ya mradi (na kusoma `AGENTS.md` / `CLAUDE.md` yake). |
| `read`, `write`, `edit` | Kusoma faili, kuyaandika, kubadilisha sehemu zake. |
| `mkdir`, `move`, `ls` | Kuunda folda, kuhamisha au kubadilisha jina, kuorodhesha. |
| `grep`, `glob` | Kutafuta yaliyomo na majina ya faili. |
| `bash`, `bash_jobs` | Kuendesha amri (PowerShell kwa chaguo-msingi; cmd, pwsh au bash ukichagua), pamoja na ndefu chinichini, unazoweza kusimamisha kutoka dirishani. |

## Usalama

- **Njia ya siri.** Anwani ya umma inaishia na `/mcp/<secret>`. Maombi kupitia tuneli bila hiyo yanapata `404`. Hii huzuia wageni wanaopata anwani ya tuneli. Chukulia anwani nzima kama nenosiri. Ikivuja, bofya **Tengeneza mpya** katika Mipangilio na ubandike anwani mpya kwenye programu yako ya AI.
- **Ufikiaji wa diski nzima ndiyo chaguo-msingi.** Kwa "Kompyuta nzima", AI inaweza kusoma na kuandika folda yoyote kwenye diski zako, si mradi uliofunguliwa tu. Hifadhi za vitambulisho (funguo za SSH, nywila za kivinjari na kadhalika) na mipangilio ya DevSpace yenyewe huzuiwa kila wakati. Ili kupunguza ufikiaji, chagua **Folda zilizoorodheshwa** au **Mradi pekee**. Kila ufikiaji nje ya mradi hurekodiwa kwenye `.devspace-state\outside-access.log`. Pia inamaanisha AI inaweza kubadilisha programu ambazo DevSpace inaanzisha (kwa mfano `tools\ngrok.exe`) na kuendesha amri kwa haki za mtumiaji wako, kwa hiyo itumie tu na programu za AI na mazungumzo unayoyaamini.
- **Trafiki ya tuneli ina mlango wake.** Tuneli huelekeza kwenye mlango tofauti kwenye `127.0.0.1` (mlango wa ndani + 1, `7677` kwa chaguo-msingi). Kila kitu kinachofika hapo kinachukuliwa kama kinachotoka kwenye intaneti na kinahitaji njia ya siri, bila kujali vichwa vyake. Mlango wa ndani hujibu tu programu kwenye kompyuta hii; maombi kutoka programu za tuneli yenye vichwa vya usambazaji au yenye kichwa `Host` kinachorudiwa hukataliwa au kuchukuliwa kama ya mbali. Mlango huu haubadiliki wenyewe: ukiwa umechukuliwa, DevSpace haianzi na hutaja programu inayoutumia. Dirisha na koni zinaonyesha mlango wa tuneli.
- **Siri za DevSpace zenyewe zimezuiwa.** `devspace.toml` na kila nakala yake (kwa mfano `devspace.toml.bak-...`), folda ya `.devspace-state` na `cloudflare-tunnel.json` haviwezi kusomwa au kubadilishwa kupitia zana za faili, katika folda yoyote na hali yoyote ya ufikiaji.
- **Kuzima njia ya siri** ukiwa na tuneli iliyowekwa kunahitaji uthibitisho, na dirisha huonyesha onyo jekundu kwa muda wote inapobaki imezimwa.
- **Amri hutekelezwa kama wewe.** Zana ya `bash` huendesha amri kwa haki za akaunti yako ya Windows. Unganisha programu za AI unazoziamini tu, na uangalie jarida.
- **Ya ndani tu.** Kwa `provider = 'off'`, hakuna kinachofikika kutoka nje; seva inasikiliza `127.0.0.1`.

## Masasisho

**Mipangilio → Masasisho → Angalia masasisho** huangalia [matoleo ya GitHub](https://github.com/snakex21/devspace-go/releases) ya hifadhi hii. Kwa "Angalia DevSpace inapoanza (si zaidi ya mara moja kwa siku)" imewashwa (chaguo-msingi), huangalia si zaidi ya mara moja kwa siku na hukuambia tu; hakuna kinachosakinishwa bila bofya lako.

**Pakua na usakinishe** hupakua `devspace-gui.exe`, `devspace.exe` na `SHA256SUMS` na kukagua faili zote mbili dhidi ya jumla za ukaguzi. Jumla isipolingana, hakuna kinachobadilika. Kisha DevSpace hufunga, hubadilisha faili zake, huhifadhi za awali kama `.old` na kuanza tena. **Kipya ni nini** huonyesha maelezo ya toleo. **Rejesha toleo lililotangulia** hurejesha faili za `.old`.

`devspace.toml` yako na folda ya `.devspace-state` hazigusiwi na sasisho. Kwenye Linux na macOS hakuna sasisho la kiotomatiki: pakua kifurushi kipya kutoka Releases.

## Utatuzi wa matatizo

| Tatizo | Cha kufanya |
|---|---|
| "Port 7676 is in use" | Programu nyingine inatumia mlango. Dirisha linaitaja; chagua mlango mwingine katika Mipangilio, au funga programu nyingine. Ikiwa ni DevSpace nyingine, tumia Chukua. |
| Tuneli haianzi | Angalia jarida (kichujio Muunganisho). Kwa ngrok: je, `ngrok.exe` iko kwenye `tools`, authtoken imehifadhiwa, kikoa ni sahihi? DevSpace kisha hujaribu tuneli inayofuata. |
| Programu ya AI haiwezi kuunganisha | Nakili anwani tena (lazima iishe na njia yako ya siri), hakikisha hali ni "Inaendesha" na kwamba tuneli inaonyesha "ngrok — inafanya kazi". Ukiwa na tuneli ya nasibu anwani hubadilika kila kuanza. |
| Anwani ilibadilika baada ya kuanzisha upya | Tumia tuneli thabiti: ngrok yenye kikoa kisichobadilika, au anwani ya kudumu ya Cloudflare. |
| Mipangilio iliharibika | Mipangilio → Rejesha → Rejesha mipangilio chaguo-msingi. Faili la zamani linabaki kama `devspace.toml.bak-...`. |
| DevSpace iliporomoka | Huanza tena yenyewe na huonyesha ripoti fupi wakati ujao. Jarida kamili liko kwenye `.devspace-state\logs`. |

## Kujenga kutoka msimbo chanzo

DevSpace 3 imeandikwa kwa [Zig](https://ziglang.org) 0.15.2 na haina utegemezi mwingine.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` huendesha kikusanyaji kilichobandikwa kutoka `tools\` (ona [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Majaribio ya GUI na ustahimilivu yako kwenye `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) na [docs/RESILIENCE.md](../docs/RESILIENCE.md) yanaeleza muundo na matokeo ya majaribio.

Matoleo kabla ya 3.0 yaliandikwa kwa Go. Msimbo huo uko kwenye historia ya git (tagi au commit kabla ya kubadilisha); DevSpace 3 husoma mara moja `.devspace\config.json` yake ya zamani na kuandika `devspace.toml` kutoka humo.

Ona [NOTICE.md](../NOTICE.md) kwa leseni za sehemu zilizojumuishwa.
