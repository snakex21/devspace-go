# DevSpace

**Lig do ChatGPT, do Claude nó d'aip AI eile oibriú i dtionscadail ar do ríomhaire féin.**

Is freastalaí beag áitiúil MCP do Windows é DevSpace (le fuinneog), agus do Linux agus macOS (clár consóil, turgnamhach). Nascann d'aip AI leis trí thollán poiblí, agus ansin is féidir léi cód i bhfillteáin áitiúla a léamh, a chuardach, a chur in eagar agus a rith. Fanann na comhaid ar do ríomhaire, agus ní uaslódáiltear aon rud chuig seirbhís bhreise: ní osclaíonn DevSpace ach an tollán agus freagraíonn sé iarrataí na haipe AI.

![Fuinneog DevSpace, ag rith](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Teangacha eile](../README.md)

## Clár an ábhair

- [Tosú tapa](#tosú-tapa)
- [Linux agus macOS (turgnamhach)](#linux-agus-macos-turgnamhach)
- [Uasghrádú ó DevSpace 2.x](#uasghrádú-ó-devspace-2x)
- [An fhuinneog](#an-fhuinneog)
- [Socruithe](#socruithe)
- [Tolláin agus a n-ordú](#tolláin-agus-a-n-ordú)
- [ChatGPT, Claude agus Gemini a nascadh](#chatgpt-claude-agus-gemini-a-nascadh)
- [Cad is féidir leis an AI a dhéanamh](#cad-is-féidir-leis-an-ai-a-dhéanamh)
- [Slándáil](#slándáil)
- [Nuashonruithe](#nuashonruithe)
- [Fabhtcheartú](#fabhtcheartú)
- [Tógáil ó fhoinsefhoinse](#tógáil-ó-fhoinsefhoinse)

## Tosú tapa

1. Íosluchtaigh `devspace-gui.exe` ó [Releases](https://github.com/snakex21/devspace-go/releases) agus cuir é i bhfillteán dá chuid féin, mar shampla `C:\DevSpace`. Is é an freastalaí céanna gan fhuinneog é `devspace.exe`, do chonsól.
2. Le seoladh poiblí seasmhach a fháil, faigh cuntas saor in aisce ar [ngrok](https://ngrok.com). Cuir `ngrok.exe` i bhfillteán `tools` in aice le DevSpace, rith `ngrok config add-authtoken <your token>` uair amháin agus cóipeáil d'fhearann statach saor in aisce (mar shampla `name.ngrok-free.app`) ó dhaisbhord ngrok.
3. Déan cliceáil dhúbailte ar `devspace-gui.exe`. Ar an gcéad tosú scríobhann sé `devspace.toml` tráchtaithe in aice leis féin agus tosaíonn sé an freastalaí agus an tollán.
4. Faoi **Socruithe**, cuir do fhillteáin tionscadal leis agus greamaigh fearann ngrok, agus cliceáil ansin **Sábháil** agus **Atosaigh**.
5. Cliceáil **Cóipeáil** in aice le "Seoladh freastalaí MCP" agus cuir an seoladh sin le d'aip AI (féach [Nascadh](#chatgpt-claude-agus-gemini-a-nascadh)).

Ní gá suiteálaí ná líne ordaithe. Tá na socruithe go léir sa fhuinneog agus in `devspace.toml`; fanann an dá cheann sioncronaithe.

## Linux agus macOS (turgnamhach)

Ó 3.1 i leith, tá pacáistí consóil ag gach eisiúint freisin: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) agus `devspace-macos-x64.tar.gz` (Intel). Is é an freastalaí céanna é, leis na huirlisí agus na tolláin chéanna is atá ag `devspace.exe`, gan fhuinneog ach: tá na socruithe in `devspace.toml`. Tógtar agus déantar tástáil ar na pacáistí seo go huathoibríoch ar GitHub, ach níor úsáideadh go forleathan ar ríomhairí fíor iad go fóill, mar sin tuairiscigh fadhbanna, le do thoil.

1. Íosluchtaigh an pacáiste don chóras atá agat agus `SHA256SUMS` ó [Releases](https://github.com/snakex21/devspace-go/releases), seiceáil iad (`sha256sum -c SHA256SUMS --ignore-missing`, ar macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) agus díphacáil é: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` agus, mura bhfuil na ceadanna ag an uirlis díphacála, `chmod +x devspace`. Ar macOS níl an clár notarized; mura n-osclaíonn macOS é, rith `xattr -d com.apple.quarantine devspace` (don chomhad a bhfuil a suim seiceáilte agat amháin).
3. Rith `./devspace`. Ar an gcéad tosú scríobhann sé `devspace.toml` tráchtaithe i `~/.config/devspace/` ar Linux (`$XDG_CONFIG_HOME/devspace` más socraithe) nó i `~/Library/Application Support/DevSpace/` ar macOS, agus a stádas i `.devspace-state` in aice leis, agus tosaíonn sé an freastalaí agus an tollán. Le suiteáil iniciailte, cuir `devspace.toml` in aice leis an gclár: ansin úsáidtear an fillteán sin. `--config FILE` roghnaíonn comhad eile.
4. Cláir tollán: suiteáil `ngrok` nó `cloudflared` (i do `PATH`) nó cuir i bhfillteán `tools` iad in aice leis an gclár nó le `devspace.toml`; úsáideann pinggy `ssh` (OpenSSH).
5. Cuir `devspace.toml` in eagar (fillteáin tionscadal faoi `[workspaces]`, fearann ngrok faoi `[tunnel.ngrok]`), ansin stop DevSpace le Ctrl+C agus tosaigh arís é. Cóipeáil seoladh an fhreastalaí MCP ón mbosca sa chonsól isteach in d'aip AI (féach [Nascadh](#chatgpt-claude-agus-gemini-a-nascadh)).

Cad atá difriúil ó Windows:

- Ritheann uirlis `bash` do shell logála isteach `bash -l` (nó `sh` mura bhfuil bash ann); PowerShell 7 (`pwsh`) le `shell = 'powershell'`.
- Blocálann rochtain iomlán na keychains agus na keyrings (`~/Library/Keychains`, `~/.local/share/keyrings`), próifílí brabhsálaí agus fillteán socruithe DevSpace féin freisin. Is tusa amháin a bhfuil cead léite agat do `devspace.toml` agus do na comhaid stádais.
- Nuair a stopfar ordú, stopfar gach rud a thosaigh sé freisin, ach amháin cláir a fhágann a seisiún d'aon ghnó (daemons, `setsid`).
- Gan nuashonruithe uathoibríocha: íosluchtaigh an pacáiste nua agus cuir an clár in ionad an tseanchláir.
- Níl tosú leis an gcóras ionsuite. Más mian leat, úsáid seirbhís úsáideora systemd ar Linux (`~/.config/systemd/user/devspace.service` le `ExecStart=/path/to/devspace` agus `Restart=on-failure`, ansin `systemctl --user enable --now devspace`) nó LaunchAgent le `KeepAlive` ar macOS.

## Uasghrádú ó DevSpace 2.x

**Is do Windows amháin a bhí DevSpace 3.0.0.** Ó 3.1 i leith, tá na pacáistí consóil thuas ag Linux agus macOS (turgnamhach); is féidir leat DevSpace 2.x a úsáid ansin fós freisin.

1. Dún DevSpace 2.x.
2. Cuir `devspace-gui.exe` (agus `devspace.exe` más úsáid consóil a bhaineann leat) i bhfillteán do sheanDevSpace, nó i bhfillteán nua, agus déan cliceáil dhúbailte ar `devspace-gui.exe`.
3. **Greamaigh an seoladh nua in d'aip AI.** Ní raibh cosán rúnda ag DevSpace 2.x, mar sin críochnaíonn an seoladh in d'aip AI le `/mcp` agus ní oibreoidh sé tríd an tollán a thuilleadh. Cóipeáil an **Seoladh freastalaí MCP** nua ón bhfuinneog (críochnaíonn sé le `/mcp/<secret>`) agus cuir in ionad an tseoladh shean in d'aip AI é: bain an seans nascaire sean agus cuir ceann nua leis an seoladh seo.

Iompraítear do shocruithe: ar a chéad tosú léann DevSpace 3 an seanchomhad `.devspace\config.json` uair amháin (fillteáin, calafort, mód rochtana, tollán, fearann ngrok) agus scríobhann sé `devspace.toml`. Úsáidtear an fillteán `tools` (`ngrok.exe`, `cloudflared.exe`) mar a bhí roimhe seo. Má úsáideann tú seoladh buan Cloudflare, cuir ar an gcalafort nua tollán é (féach [Tolláin](#tolláin-agus-a-n-ordú)).

## An fhuinneog

Taispeánann **Forbhreathnú**:

- an **Seoladh freastalaí MCP**: an seoladh poiblí leis an gcosán rúnda. Tá sé i bhfolach go dtí go gcliceálann tú **Taispeáin**; cóipeálann **Cóipeáil** é;
- an **Tonnán** atá in úsáid agus a stádas;
- an **Seoladh áitiúil** (`http://127.0.0.1:7676/mcp`) agus an comhad socruithe;
- **Tosaigh**, **Stop** agus **Atosaigh**, agus **Conas ceangal?**;
- an **Logchomhad**: líne amháin do gach glao uirlise a dhéanann an AI (cad, cá, an toradh agus an t-am), chomh maith le teachtaireachtaí nasctha agus earráidí. Scagaigh é le Uile / Uirlisí / Nasc / Earráidí, nó cuardaigh ann é.

![Conas nascadh](../docs/img/en-help.png)

Má tá DevSpace eile ag rith cheana ar an gcalafort céanna (mar shampla an leagan consóil), deir an fhuinneog é agus tairgeann sí **Glac an smacht** nó **Amharc amháin**.

Is féidir le DevSpace tosú le Windows (gearrbhealach i d'fhillteán Startup) agus is féidir leis fanacht sa limistéar fógraí. Taispeánann an deilbhín sa tráidire an stádas, agus tá Taispeáin, Cóipeáil an seoladh, Atosaigh agus Scoir ina roghchlár.

## Socruithe

![Socruithe](../docs/img/en-settings-dark.png)

| Rannán | Cad a shocraíonn tú |
|---|---|
| Seoladh áitiúil | Seoladh éisteachta (`127.0.0.1` = an ríomhaire seo amháin, molta) agus calafort (réamhshocrú `7676`). |
| Fillteáin | Fillteáin tionscadal a bhfuil cead ag an AI iad a oscailt; is é an chéad cheann an réamhshocrú. **Rochtain lasmuigh den tionscadal**: An ríomhaire iomlán (réamhshocrú), Fillteáin liostaithe, nó An tionscadal amháin. |
| Cuma agus teanga | 47 teanga (nó teanga Windows), téama Geal, Dorcha nó An córas, agus cé chomh mionsonraithe is atá an logchomhad. |
| Tosaigh | Freastalaí agus tollán a thosú nuair a osclaítear an fhuinneog (ar siúl de réir réamhshocraithe); tosú le Windows; an deilbhín a choimeád sa limistéar fógraí. |
| Tonnán | Ord na dtollán, fearann ngrok agus cosán `ngrok.exe`, seoladh buan Cloudflare agus a chomhartha, an cosán rúnda. |
| Nuashonruithe | Seiceáil le haghaidh nuashonruithe, agus an ndéanfar seiceáil ar thosú (uaireanta amháin in aghaidh an lae ar a mhéid). |
| Athchóirigh | **Athchóirigh na réamhshocruithe**: coinnítear an comhad reatha mar `devspace.toml.bak-<date-time>`, agus fanann an cosán rúnda mura n-iarrann tú ceann nua. Tá nasc **Athchóirigh na réamhshocruithe** ag gach rannán freisin. |

Sábhálann tú athruithe le **Sábháil**. Tagann cuid acu (calafort, tollán) i bhfeidhm tar éis **Atosaigh**; insíonn an fhuinneog duit cathain.

## Tolláin agus a n-ordú

Ritheann an aip AI sa scamall, mar sin teastaíonn seoladh poiblí HTTPS uaithi a threoraíonn chuig do ríomhaire. Triaileann DevSpace na tollán ó bharr an liosta agus úsáideann sé an chéad cheann a oibríonn:

![Ord na dtollán](../docs/img/en-tunnels-dark.png)

| Tollán | Seoladh | Cad atá ag teastáil |
|---|---|---|
| Seoladh buan Cloudflare | D'ainm óstach féin, ní athraíonn sé go deo | Fearann ar Cloudflare agus comhartha tollán ó Cloudflare Zero Trust; `cloudflared.exe` in `tools`. In Cloudflare, socraigh seirbhís an tollána go `http://127.0.0.1:7677` (an calafort áitiúil + 1). |
| **ngrok (molta)** | D'fhearann statach saor in aisce, ní athraíonn sé go deo | Cuntas saor in aisce ngrok, `ngrok.exe` in `tools`, an authtoken a sábháiltear le `ngrok config add-authtoken`, agus an fearann faoi **Socruithe**. |
| Tollán Cloudflare tapa | Randamach, nua gach tosú | `cloudflared.exe` in `tools`. Gan cuntas. |
| pinggy | Randamach, nua gach tosú | `ssh.exe` (ionsuite i Windows). Gan cuntas; tá teorainn ama ar sheisiúin saor in aisce. |

Tá seoladh seasmhach tábhachtach: le seoladh randamach caithfidh tú an seoladh nua a ghreamú in d'aip AI tar éis gach atosaithe. Sin é an fáth gurb é ngrok le fearann statach saor in aisce an rogha molta. Díthicigh tollán chun é a scipeáil, úsáid na saigheada chun an t-ord a athrú, nó socraigh `provider = 'off'` in `devspace.toml` chun DevSpace a choinneáil go háitiúil amháin.

Nuair a théann an tollán ar lár (codladh, athrú líonra, teorainn an soláthraí), braitheann DevSpace air agus nascann sé arís, ag dul ar ais chuig an gcéad tollán eile más gá.

## ChatGPT, Claude agus Gemini a nascadh

Cóipeáil an **Seoladh freastalaí MCP** ón bhfuinneog. Tá an chuma seo air: `https://name.ngrok-free.app/mcp/<secret>`. Cuir leis d'aip AI é mar fhreastalaí MCP cianda. Úsáideann DevSpace an iompar Streamable HTTP agus ní gá sínithe isteach (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → cas ar Developer mode, ansin Create → greamaigh an seoladh → Authentication: none.
- **Claude** (claude.ai nó an aip deisce): Settings → Connectors → Add custom connector → greamaigh an seoladh.
- **Gemini**: nascann Gemini CLI le freastalaithe MCP (`"httpUrl"` ina `settings.json`). Ní raibh nascóirí saincheaptha ag aip ghréasáin Gemini nuair a scríobhadh seo.

Féadfaidh ainmneacha na roghchlár sna haipeanna AI difríocht a dhéanamh de réir leagain agus teanga.

Tástáladh DevSpace le ChatGPT. Leanann Claude agus Gemini an caighdeán MCP céanna, ach níor tástáladh iad le DevSpace fós.

## Cad is féidir leis an AI a dhéanamh

Oscaileann an AI fillteán tionscadail amháin mar spás oibre agus ansin úsáideann sé na huirlisí seo:

| Uirlis | Cad a dhéanann sí |
|---|---|
| `open_workspace`, `open_default_workspace` | Oscaileann fillteán tionscadail (agus léann a `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Léann comhaid, scríobhann iad, athraíonn codanna díobh. |
| `mkdir`, `move`, `ls` | Cruthaíonn fillteáin, bogann nó athainmníonn, liostaíonn. |
| `grep`, `glob` | Cuardaíonn in ábhar agus in ainmneacha comhad. |
| `bash`, `bash_jobs` | Rithfidh ordaithe (PowerShell de réir réamhshocraithe; cmd, pwsh nó bash mura roghnaíonn tú iad), freisin ordaithe fada sa chúlra, ar féidir leat iad a stopadh ón bhfuinneog. |

## Slándáil

- **An cosán rúnda.** Críochnaíonn an seoladh poiblí le `/mcp/<secret>`. Freagraíonn iarrataí tríd an tollán gan é le `404`. Coinníonn sé sin strainséirí a aimsíonn seoladh do thollán amach. Caith leis an seoladh iomlán mar phasfhocal. Má sceitheann sé, cliceáil **Gin nua** i Socruithe agus greamaigh an seoladh nua in d'aip AI.
- **Is é rochtain iomlán ar an diosca an réamhshocrú.** Leis an "An ríomhaire iomlán", is féidir leis an AI aon fhillteán ar do thiomántáin a léamh agus a scríobh, ní hamháin an tionscadal oscailte. Bíonn stórais dearbhán (eochracha SSH, pasfhocail brabhsálaí agus mar sin de) agus socruithe DevSpace féin bactha i gcónaí. Chun rochtain a theorannú, roghnaigh **Fillteáin liostaithe** nó **An tionscadal amháin**. Taifeadtar gach rochtain lasmuigh den tionscadal i `.devspace-state\outside-access.log`. Ciallaíonn sé freisin gur féidir leis an AI na cláir a thosaíonn DevSpace a athrú (mar shampla `tools\ngrok.exe`) agus orduithe a rith le do chearta úsáideora, mar sin úsáid é ach le haipeanna agus comhráite AI a bhfuil muinín agat astu.
- **Tá calafort ar leith ag trácht an tollán.** Seolann tolláin chuig calafort ar leith ar `127.0.0.1` (an calafort áitiúil + 1, `7677` de réir réamhshocraithe). Meastar gach rud a shroicheann ansin a bheith ag teacht ón idirlíon agus éilíonn sé an cosán rúnda, is cuma cad iad a cheanntásca. Freagraíonn an calafort áitiúil do chláir ar an ríomhaire seo amháin; diúltaítear d'iarrataí ó chláir tollána, nó le ceanntásca seolta nó ceanntásca `Host` arís, nó meastar iad a bheith cianda. Ní bhogann an calafort seo go deo ina aonar: má tá sé faoi ghlas, ní thosaíonn DevSpace agus ainmníonn sé an clár a úsáideann é. Taispeánann an fhuinneog agus an consól calafort an tuillte.
- **Tá rúndaíocht DevSpace féin bactha.** Ní féidir `devspace.toml` agus gach cóip de (mar shampla `devspace.toml.bak-...`), fillteán `.devspace-state` agus `cloudflare-tunnel.json` a léamh ná a athrú le huirlisí comhad, in aon fhillteán agus in aon mhód rochtana.
- **Cas as an cosán rúnda** nuair atá tollán cumraithe iarrann sé deimhniú, agus taispeánann an fhuinneog rabhadh dearg fad is a fhanann sé as.
- **Ritheann orduithe mar tú féin.** Ritheann an uirlis `bash` orduithe le cearta do chuntais Windows. Nasc aipeanna AI a bhfuil muinín agat astu amháin, agus déan faire ar an log.
- **Áitiúil amháin.** Le `provider = 'off'`, níl aon rud inrochtana ón taobh amuigh; éisteann an freastalaí ar `127.0.0.1`.

## Nuashonruithe

**Socruithe → Nuashonruithe → Seiceáil le haghaidh nuashonruithe** breathnaíonn sé ar [eisiúintí GitHub](https://github.com/snakex21/devspace-go/releases) an stór seo. Le "Seiceáil nuair a thosaíonn DevSpace (uaireanta amháin in aghaidh an lae ar a mhéad)" ar siúl (réamhshocrú), seiceálann sé uaireanta amháin in aghaidh an lae ar a mhéid agus ní insíonn sé duit ach é; ní shuiteáiltear rud ar bith gan do chliceáil.

Íoslódálann **Íoslódáil agus suiteáil** `devspace-gui.exe`, `devspace.exe` agus `SHA256SUMS`, agus seiceálann sé an dá chomhad in aghaidh na suimeanna seiceála. Mura gcomhoiriúnaíonn suim ar bith, ní athraíonn rud ar bith. Ansin dúnann DevSpace, cuireann a chomhaid in ionad na seanchomhad, coinníonn na cinn roimhe mar `.old` agus atosaíonn sé. Taispeánann **Cad atá nua** nótaí na heisiúna. Cuireann **Athchóirigh an leagan roimhe** na comhaid `.old` ar ais.

Ní théann nuashonrú i bhfeidhm ar do `devspace.toml` ná ar an bhfillteán `.devspace-state`. Ar Linux agus macOS níl nuashonrú uathoibríoch ann: íosluchtaigh an pacáiste nua ó Releases.

## Fabhtcheartú

| Fadhb | Cad atá le déanamh |
|---|---|
| "Port 7676 is in use" | Tá clár eile ag úsáid an chalafoirt. Ainmníonn an fhuinneog é; roghnaigh calafort eile i Socruithe, nó dún an clár eile. Má tá DevSpace eile ann, úsáid Glac an smacht. |
| Ní thosaíonn an tollán | Seiceáil an log (scagaire Nasc). Maidir le ngrok: an bhfuil `ngrok.exe` in `tools`, an bhfuil an authtoken sábháilte, an bhfuil an fearann ceart? Ansin triaileann DevSpace an chéad tollán eile. |
| Ní féidir leis an aip AI nascadh | Cóipeáil an seoladh arís (caithfidh sé críochnú le do chosán rúnda), seiceáil go bhfuil an stádas "Ag rith" agus go dtaispeánann an tollán "ngrok — ag obair". Le tollán randamach athraíonn an seoladh gach tosú. |
| Athraigh an seoladh tar éis atosaithe | Úsáid tollán seasmhach: ngrok le fearann statach, nó seoladh buan Cloudflare. |
| Chuaigh na socruithe amú | Socruithe → Athchóirigh → Athchóirigh na réamhshocruithe. Fanann an seanchomhad mar `devspace.toml.bak-...`. |
| Thit DevSpace | Atosaíonn sé é féin agus taispeánann sé tuarascáil ghearr an chéad uair eile. Tá an log iomlán in `.devspace-state\logs`. |

## Tógáil ó fhoinsefhoinse

Tá DevSpace 3 scríofa i [Zig](https://ziglang.org) 0.15.2 agus níl aon spleáchais eile aige.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

Ritheann `zig.cmd` an tiomsaitheoir pinnte ó `tools\` (féach [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Tá na tástálacha GUI agus athléimneachta in `tests\`; cuireann [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) agus [docs/RESILIENCE.md](../docs/RESILIENCE.md) síos ar an dearadh agus ar thorthaí na dtástálacha.

Scríobhadh leaganacha roimh 3.0 i Go. Tá an cód sin i stair git (clib nó tiomantas roimh an athrú); léann DevSpace 3 an seanchomhad `.devspace\config.json` uair amháin agus scríobhann `devspace.toml` as.

Féach [NOTICE.md](../NOTICE.md) le haghaidh ceadanna na gcodanna gaolmhara.
