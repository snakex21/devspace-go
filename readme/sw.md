# DevSpace

**Ruhusu ChatGPT, Claude au programu nyingine ya AI ifanye kazi kwenye miradi iliyo kwenye kompyuta yako ya Windows.**

DevSpace ni seva ndogo ya MCP ya ndani kwa Windows. Programu yako ya AI inaiunganisha kupitia tuneli ya umma, na kisha inaweza kusoma, kutafuta, kuhariri na kuendesha msimbo katika folda zako za ndani. Faili zinabaki kwenye kompyuta yako, na hakuna kitu kinachopakiwa kwenye huduma nyingine: DevSpace hufungua tuneli tu na kujibu maombi ya programu ya AI.

![Dirisha la DevSpace, likiendesha](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [lugha nyingine](../README.md)

## Yaliyomo

- [Kuanza haraka](#kuanza-haraka)
- [Dirisha](#dirisha)
- [Mipangilio](#mipangilio)
- [Tuneli na mpangilio wake](#tuneli-na-mpangilio-wake)
- [Kuunganisha ChatGPT, Claude na Gemini](#kuunganisha-chatgpt-claude-na-gemini)
- [AI inaweza kufanya nini](#ai-inaweza-kufanya-nini)
- [Usalama](#usalama)
- [Masasisho](#masasisho)
- [Utatuzi wa matatizo](#utatuzi-wa-matatizo)
- [Kujenga kutoka msimbo wa chanzo](#kujenga-kutoka-msimbo-wa-chanzo)

## Kuanza haraka

1. Pakua `devspace-gui.exe` kutoka [Releases](https://github.com/snakex21/devspace-go/releases) na uweke kwenye folda yake, kwa mfano `C:\DevSpace`. `devspace.exe` ni seva ile ile bila dirisha, kwa koni.
2. Kwa anwani ya umma ya kudumu, pata akaunti ya bure kwenye [ngrok](https://ngrok.com). Weka `ngrok.exe` kwenye folda ya `tools` karibu na DevSpace, endesha `ngrok config add-authtoken <tokeni yako>` mara moja, kisha nakili kikoa chako cha bure kisichobadilika (kwa mfano `name.ngrok-free.app`) kutoka kwenye dashibodi ya ngrok.
3. Bofya mara mbili `devspace-gui.exe`. Mara ya kwanza kinaandika faili la `devspace.toml` lenye maoni karibu nacho, na kuanzisha seva na tuneli.
4. Katika **Mipangilio**, ongeza folda za miradi yako na ubandike kikoa cha ngrok, kisha bofya **Hifadhi** na **Anzisha upya**.
5. Bofya **Nakili** karibu na "Anwani ya seva ya MCP" na uongeze anwani hiyo kwenye programu yako ya AI (angalia [Kuunganisha](#kuunganisha-chatgpt-claude-na-gemini)).

Hakuna kisakinishi wala mstari wa amri unaohitajika. Mipangilio yote iko kwenye dirisha na kwenye `devspace.toml`; zote mbili zinabaki sawa.

## Dirisha

**Muhtasari** inaonyesha:

- **Anwani ya seva ya MCP**: anwani ya umma yenye njia ya siri. Imefichwa hadi ubofye **Onyesha**; **Nakili** inainakili;
- **Tuneli** inayotumika na hali yake;
- **Anwani ya ndani** (`http://127.0.0.1:7676/mcp`) na faili la mipangilio;
- **Anza**, **Simamisha** na **Anzisha upya**, pamoja na **Nitaunganishaje?**;
- **Kumbukumbu**: mstari mmoja kwa kila wito wa zana ambao AI inafanya (nini, wapi, matokeo na muda), pamoja na ujumbe wa muunganisho na hitilafu. Ichuje kwa Zote / Zana / Muunganisho / Hitilafu, au itafute.

![Jinsi ya kuunganisha](../docs/img/en-help.png)

Ikiwa DevSpace nyingine tayari inaendesha kwenye mlango uleule (kwa mfano toleo la koni), dirisha litasema hivyo na kutoa **Chukua** au **Tazama tu**.

DevSpace inaweza kuanza pamoja na Windows (njia ya mkato kwenye folda yako ya Startup) na inaweza kuishi kwenye eneo la arifa. Ikoni yake huonyesha hali, na menyu yake ina Onyesha, Nakili anwani, Anzisha upya na Toka.

## Mipangilio

![Mipangilio](../docs/img/en-settings-dark.png)

| Sehemu | Unachoweka |
|---|---|
| Anwani ya ndani | Anwani ya kusikiliza (`127.0.0.1` = kompyuta hii tu, inapendekezwa) na mlango (chaguo-msingi `7676`). |
| Folda | Folda za miradi ambazo AI inaruhusiwa kufungua; ya kwanza ndiyo chaguo-msingi. **Ufikiaji nje ya mradi**: Kompyuta nzima (chaguo-msingi), Folda zilizoorodheshwa au Mradi pekee. |
| Muonekano na lugha | Lugha 48 (au lugha ya Windows), mandhari Angavu, Giza au Mfumo, kiasi cha maelezo ya kumbukumbu. |
| Anza | Anzisha seva na tuneli dirisha linapofunguka (chaguo-msingi imewashwa); anza na Windows; weka ikoni kwenye eneo la arifa. |
| Tuneli | Mpangilio wa tuneli, kikoa cha ngrok na njia ya `ngrok.exe`, anwani ya kudumu ya Cloudflare na tokeni yake, njia ya siri. |
| Masasisho | Angalia masasisho, na kama kuangalia wakati wa kuanza (mara moja kwa siku au chini ya hapo). |
| Rejesha | **Rejesha mipangilio chaguo-msingi**: faili la sasa linahifadhiwa kama `devspace.toml.bak-<tarehe-saa>`, na njia ya siri inabaki isipokuwa uombe mpya. Kila sehemu pia ina kiungo chake **Rejesha chaguo-msingi**. |

Mabadiliko yanahifadhiwa kwa **Hifadhi**. Baadhi yake (mlango, tuneli) yanaanza kutumika baada ya **Anzisha upya**; dirisha linakujulisha.

## Tuneli na mpangilio wake

Programu ya AI inaendesha kwenye wingu, kwa hiyo inahitaji anwani ya umma ya HTTPS inayoelekea kwenye kompyuta yako. DevSpace hujaribu tuneli kuanzia juu ya orodha na kutumia ya kwanza inayofanya kazi:

![Mpangilio wa tuneli](../docs/img/en-tunnels-dark.png)

| Tuneli | Anwani | Inachohitaji |
|---|---|---|
| Anwani ya kudumu ya Cloudflare | Jina lako la mwenyeji, halibadiliki kamwe | Kikoa kwenye Cloudflare na tokeni ya tuneli kutoka Cloudflare Zero Trust; `cloudflared.exe` kwenye `tools`. |
| **ngrok (inapendekezwa)** | Kikoa chako cha bure kisichobadilika, hakibadiliki kamwe | Akaunti ya bure ya ngrok, `ngrok.exe` kwenye `tools`, authtoken iliyohifadhiwa kwa `ngrok config add-authtoken`, na kikoa kwenye **Mipangilio**. |
| Tuneli ya haraka ya Cloudflare | Ya nasibu, mpya kila inapoanza | `cloudflared.exe` kwenye `tools`. Hakuna akaunti. |
| pinggy | Ya nasibu, mpya kila inapoanza | `ssh.exe` (imejengwa ndani ya Windows). Hakuna akaunti; vipindi vya bure vina kikomo cha muda. |

Anwani thabiti ni muhimu: ukiwa na ya nasibu, lazima ubandike anwani mpya kwenye programu ya AI kila baada ya kuanzisha upya. Ndiyo maana ngrok yenye kikoa cha bure kisichobadilika ndiyo chaguo linalopendekezwa. Ondoa tiki kwenye tuneli ili kuiruka, tumia mishale kubadilisha mpangilio, au weka `provider = 'off'` kwenye `devspace.toml` ili DevSpace ibaki ya ndani tu.

Tuneli ikikatika (kulala, mabadiliko ya mtandao, kikomo cha mtoa huduma), DevSpace inatambua na kuunganisha tena, ikibadilisha hadi tuneli inayofuata ikihitajika.

## Kuunganisha ChatGPT, Claude na Gemini

Nakili **Anwani ya seva ya MCP** kutoka kwenye dirisha. Inaonekana kama `https://name.ngrok-free.app/mcp/<secret>`. Iongeze kwenye programu yako ya AI kama seva ya mbali ya MCP. DevSpace hutumia usafirishaji wa Streamable HTTP na haihitaji kuingia (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → washa Developer mode, kisha Create → bandika anwani → Authentication: none.
- **Claude** (claude.ai au programu ya eneo-kazi): Settings → Connectors → Add custom connector → bandika anwani.
- **Gemini**: Gemini CLI huunganisha kwenye seva za MCP (`"httpUrl"` kwenye `settings.json` yake). Programu ya wavuti ya Gemini haikuwa na viunganishi maalum wakati huu uliandikwa.

DevSpace imejaribiwa na ChatGPT. Claude na Gemini hufuata kiwango kilekile cha MCP lakini bado hazijajaribiwa na DevSpace.

Majina ya menyu kwenye programu za AI yanaweza kutofautiana kulingana na toleo na lugha.

## AI inaweza kufanya nini

AI hufungua mojawapo ya folda zako za miradi kama eneo la kazi, kisha hutumia zana hizi:

| Zana | Inachofanya |
|---|---|
| `open_workspace`, `open_default_workspace` | Hufungua folda ya mradi (na kusoma `AGENTS.md` / `CLAUDE.md` yake). |
| `read`, `write`, `edit` | Husoma faili, huandika ndani yake, hubadilisha sehemu zake. |
| `mkdir`, `move`, `ls` | Huunda folda, husogeza au kubadilisha jina, huorodhesha. |
| `grep`, `glob` | Hutafuta maudhui na majina ya faili. |
| `bash`, `bash_jobs` | Huendesha amri (PowerShell kwa chaguo-msingi; cmd, pwsh au bash ukichagua), pia ndefu chinichini, ambazo unaweza kuzisimamisha kutoka kwenye dirisha. |

## Usalama

- **Njia ya siri.** Anwani ya umma inaishia na `/mcp/<secret>`. Maombi kupitia tuneli bila hiyo hupata `404`. Hivyo wageni wanaopata anwani ya tuneli hawaingii. Chukulia anwani nzima kama nenosiri. Ikivuja, bofya **Tengeneza mpya** katika **Mipangilio** na ubandike anwani mpya kwenye programu ya AI.
- **Ufikiaji wa diski nzima ndio chaguo-msingi.** Ukiwa na "Kompyuta nzima", AI inaweza kusoma na kuandika folda yoyote kwenye diski zako, si mradi uliofunguliwa tu. Hifadhi za vitambulisho (funguo za SSH, nenosiri la kivinjari na kadhalika) na mipangilio ya DevSpace yenyewe huzuiwa kila wakati. Ili kupunguza ufikiaji, chagua **Folda zilizoorodheshwa** au **Mradi pekee**. Kila ufikiaji nje ya mradi unarekodiwa kwenye `.devspace-state\outside-access.log`.
- **Amri zinaendeshwa kama wewe.** Zana ya `bash` huendesha amri kwa haki za akaunti yako ya Windows. Unganisha tu programu za AI unazoziamini, na fuatilia kumbukumbu.
- **Ya ndani tu.** Ukiwa na `provider = 'off'`, hakuna kinachofikika kutoka nje; seva inasikiliza kwenye `127.0.0.1`.

## Masasisho

**Mipangilio → Masasisho → Angalia masasisho** huangalia [matoleo ya GitHub](https://github.com/snakex21/devspace-go/releases) ya hazina hii. Ukiwa na "Angalia DevSpace inapoanza (si zaidi ya mara moja kwa siku)" imewashwa (chaguo-msingi), huangalia mara moja kwa siku au chini ya hapo na inakueleza tu; hakuna kinachosakinishwa bila kubofya kwako.

**Pakua na usakinishe** hupakua `devspace-gui.exe`, `devspace.exe` na `SHA256SUMS` na kuthibitisha faili zote mbili dhidi ya jumla za ukaguzi. Jumla isipolingana, hakuna kinachobadilika. Kisha DevSpace hufunga, hubadilisha faili zake, huhifadhi zile za awali kama `.old` na kuanza tena. **Kipya ni nini** huonyesha maelezo ya toleo. **Rejesha toleo lililotangulia** hurejesha faili za `.old`.

Faili lako la `devspace.toml` na folda ya `.devspace-state` hazigusiwi na sasisho.

## Utatuzi wa matatizo

| Tatizo | Cha kufanya |
|---|---|
| "Port 7676 is in use" | Programu nyingine inatumia mlango. Dirisha linataja jina lake; chagua mlango mwingine katika **Mipangilio**, au funga programu hiyo nyingine. Ikiwa ni DevSpace nyingine, tumia Chukua. |
| Tuneli haianzi | Angalia kumbukumbu (kichujio Muunganisho). Kwa ngrok: je, `ngrok.exe` iko kwenye `tools`, je authtoken imehifadhiwa, je kikoa ni sahihi? DevSpace kisha hujaribu tuneli inayofuata. |
| Programu ya AI haiwezi kuunganisha | Nakili anwani tena (lazima iishie na njia yako ya siri), hakikisha hali ni "Inaendesha" na kwamba tuneli inaonyesha "ngrok — inafanya kazi". Ukiwa na tuneli ya nasibu, anwani hubadilika kila inapoanza. |
| Anwani ilibadilika baada ya kuanzisha upya | Tumia tuneli thabiti: ngrok yenye kikoa kisichobadilika au anwani ya kudumu ya Cloudflare. |
| Mipangilio iliharibika | **Mipangilio** → **Rejesha** → **Rejesha mipangilio chaguo-msingi**. Faili la zamani linabaki kama `devspace.toml.bak-...`. |
| DevSpace iliacha kufanya kazi | Inaanza tena yenyewe, na mara ijayo inaonyesha ripoti fupi. Kumbukumbu kamili iko kwenye `.devspace-state\logs`. |

## Kujenga kutoka msimbo wa chanzo

DevSpace 3 imeandikwa kwa [Zig](https://ziglang.org) 0.15.2 na haina utegemezi mwingine.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe na devspace.exe
zig.cmd build test                     # majaribio ya vitengo
zig.cmd build -Doptimize=ReleaseSafe   # ujenzi wa toleo
```

`zig.cmd` huendesha kikusanyaji kilichobandikwa kutoka `tools\` (angalia [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Majaribio ya GUI na ustahimilivu yako kwenye `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) na [docs/RESILIENCE.md](../docs/RESILIENCE.md) zinaeleza muundo na matokeo ya majaribio.

Matoleo kabla ya 3.0 yaliandikwa kwa Go. Msimbo huo uko kwenye historia ya git (tagi au commit kabla ya kubadilika); DevSpace 3 husoma mara moja `.devspace\config.json` ya zamani na kuandika `devspace.toml` kutoka humo.

Angalia [NOTICE.md](../NOTICE.md) kwa leseni za sehemu zilizojumuishwa.
