# DevSpace

**Lig do ChatGPT, do Claude nó d'aon aip AI eile oibriú i dtionscadail ar do ríomhaire féin le Windows.**

Is freastalaí áitiúil MCP beag do Windows é DevSpace. Nascann d'aip AI leis trí thollán poiblí, agus ansin is féidir léi cód a léamh, a chuardach, a chur in eagar agus a rith i bhfillteáin áitiúla. Fanann na comhaid ar do ríomhaire agus ní uaslódáiltear aon rud chuig seirbhís bhreise: ní oscaileann DevSpace ach an tollán agus freagraíonn sé iarratais na haipe AI.

![Fuinneog DevSpace ag rith](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [teangacha eile](../README.md)

## Clár ábhair

- [Tús tapa](#tús-tapa)
- [An fhuinneog](#an-fhuinneog)
- [Socruithe](#socruithe)
- [Tolláin agus a n-ord](#tolláin-agus-a-n-ord)
- [Ceangal le ChatGPT, Claude agus Gemini](#ceangal-le-chatgpt-claude-agus-gemini)
- [Cad is féidir leis an AI a dhéanamh](#cad-is-féidir-leis-an-ai-a-dhéanamh)
- [Slándáil](#slándáil)
- [Nuashonruithe](#nuashonruithe)
- [Fabhtcheartú](#fabhtcheartú)
- [Tógáil ó fhoinse](#tógáil-ó-fhoinse)

## Tús tapa

1. Íoslódáil `devspace-gui.exe` ó [Releases](https://github.com/snakex21/devspace-go/releases) agus cuir é ina fhillteán féin, mar shampla `C:\DevSpace`. Is é `devspace.exe` an freastalaí céanna gan fhuinneog, do chonsól.
2. Le seoladh poiblí seasmhach, cruthaigh cuntas saor in aisce [ngrok](https://ngrok.com). Cuir `ngrok.exe` i bhfillteán `tools` in aice le DevSpace, rith `ngrok config add-authtoken <do tocen>` uair amháin, agus cóipeáil d'fhearann statach saor in aisce (mar shampla `name.ngrok-free.app`) ó dhaisbhord ngrok.
3. Déan cliceáil dhúbailte ar `devspace-gui.exe`. Ar an gcéad tús scríobhann sé `devspace.toml` tráchtaithe in aice leis féin agus tosaíonn sé an freastalaí agus an tollán.
4. Sa chluaisín **Socruithe**, cuir do fhillteáin thionscadal leis agus greamaigh an fearann ngrok, agus cliceáil ansin **Sábháil** agus **Atosaigh**.
5. Cliceáil **Cóipeáil** in aice le "Seoladh freastalaí MCP" agus cuir an seoladh sin le d'aip AI (féach [Ceangal](#ceangal-le-chatgpt-claude-agus-gemini)).

Ní gá suiteálaí ná líne ordaithe. Tá na socruithe go léir sa fhuinneog agus i `devspace.toml`; fanann an dá cheann sioncronaithe.

## An fhuinneog

Taispeánann **Forbhreathnú**:

- an **Seoladh freastalaí MCP**: an seoladh poiblí leis an gcosán rúnda. Tá sé i bhfolach go dtí go gcliceálann tú ar **Taispeáin**; cóipeálann **Cóipeáil** é;
- an **Tonnán** in úsáid agus a stádas;
- an **Seoladh áitiúil** (`http://127.0.0.1:7676/mcp`) agus an comhad socruithe;
- **Tosaigh**, **Stop** agus **Atosaigh**, agus **Conas ceangal?**;
- an **Logchomhad**: líne amháin do gach glao uirlise a dhéanann an AI (cad, cá, an toradh agus an t-am), chomh maith le teachtaireachtaí nasc agus earráidí. Scagaigh é le Uile / Uirlisí / Nasc / Earráidí, nó cuardaigh ann é.

![Conas nascadh](../docs/img/en-help.png)

Má tá DevSpace eile ag rith cheana ar an bport céanna (mar shampla an leagan consóil), deir an fhuinneog é agus tairgeann sí **Glac an smacht** nó **Amharc amháin**.

Is féidir le DevSpace tosú leis na Windows (aicearra sa fhillteán Startup) agus fanacht sa limistéar fógraí. Taispeánann an deilbhín sa limistéar an stádas, agus tá Taispeáin, Cóipeáil an seoladh, Atosaigh agus Scoir ina roghchlár.

## Socruithe

![Socruithe](../docs/img/en-settings-dark.png)

| Alt | Cad a shocraíonn tú |
|---|---|
| Seoladh áitiúil | Seoladh éisteachta (`127.0.0.1` = an ríomhaire seo amháin, molta) agus port (réamhshocrú `7676`). |
| Fillteáin | Fillteáin thionscadal ar féidir leis an AI iad a oscailt; is é an chéad cheann an réamhshocrú. **Rochtain lasmuigh den tionscadal**: An ríomhaire iomlán (réamhshocrú), Fillteáin liostaithe nó An tionscadal amháin. |
| Cuma agus teanga | 48 teanga (nó teanga Windows), téama Geal, Dorcha nó An córas, cé chomh mionsonraithe is atá an logchomhad. |
| Tosaigh | Freastalaí agus tollán a thosú nuair a osclaítear an fhuinneog (ar siúl de réir réamhshocraithe); tosú leis na Windows; an deilbhín a choinneáil sa limistéar fógraí. |
| Tonnán | Ord na dtollán, an fearann ngrok agus cosán `ngrok.exe`, seoladh buan Cloudflare agus a tocen, an cosán rúnda. |
| Nuashonruithe | Seiceáil le haghaidh nuashonruithe, agus an seiceáiltear ag tús (uaireanta amháin in aghaidh an lae ar a mhéad). |
| Athchóirigh | **Athchóirigh na réamhshocruithe**: coinnítear an comhad reatha mar `devspace.toml.bak-<dáta-am>`; fanann an cosán rúnda mura n-iarrann tú ceann nua. Tá nasc **Athchóirigh na réamhshocruithe** ag gach alt freisin. |

Sábháiltear athruithe le **Sábháil**. Éifeachtaíonn cuid acu (port, tollán) tar éis **Atosaigh**; insíonn an fhuinneog duit cathain.

## Tolláin agus a n-ord

Ritheann an aip AI sa scamall, mar sin tá seoladh poiblí HTTPS de dhíth uirthi a threoraíonn chuig do ríomhaire. Triaileann DevSpace na tolláin ó bharr an liosta agus úsáideann sé an chéad cheann a oibríonn:

![Ord na dtollán](../docs/img/en-tunnels-dark.png)

| Tollán | Seoladh | Cad is gá |
|---|---|---|
| Seoladh buan Cloudflare | D'ainm óstach féin, ní athraíonn sé riamh | Fearann ar Cloudflare agus tocen tollán ó Cloudflare Zero Trust; `cloudflared.exe` i `tools`. |
| **ngrok (molta)** | Do fhearann statach saor in aisce, ní athraíonn sé riamh | Cuntas saor in aisce ngrok, `ngrok.exe` i `tools`, an authtoken sábháilte le `ngrok config add-authtoken`, agus an fearann in Socruithe. |
| Tollán tapa Cloudflare | Randamach, nua ag gach tús | `cloudflared.exe` i `tools`. Gan chuntas. |
| pinggy | Randamach, nua ag gach tús | `ssh.exe` (ionchuimsithe i Windows). Gan chuntas; tá srianta ama ar sheisiúin saora in aisce. |

Tá seoladh seasmhach tábhachtach: le seoladh randamach caithfidh tú an seoladh nua a ghreamú in d'aip AI tar éis gach atosaithe. Sin an fáth gurb é ngrok le fearann statach saor in aisce an rogha molta. Chun tollán a sheachaint, bain an tic de; chun an t-ord a athrú úsáid na saigheada; nó socraigh `provider = 'off'` i `devspace.toml` ionas go mbeidh DevSpace áitiúil amháin.

Nuair a thiteann an tollán (codladh, athrú líonra, teorainn an soláthraí), braitheann DevSpace air agus athnascann sé, ag dul chuig an tollán eile más gá.

## Ceangal le ChatGPT, Claude agus Gemini

Cóipeáil an **Seoladh freastalaí MCP** ón fhuinneog. Breathnaíonn sé mar seo: `https://name.ngrok-free.app/mcp/<secret>`. Cuir le d'aip AI mar fhreastalaí MCP cianda é. Úsáideann DevSpace iompar Streamable HTTP agus ní theastaíonn logáil isteach uaidh (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → cas Developer mode air, ansin Create → greamaigh an seoladh → Authentication: none.
- **Claude** (claude.ai nó an aip deisce): Settings → Connectors → Add custom connector → greamaigh an seoladh.
- **Gemini**: nascann Gemini CLI le freastalaithe MCP (`"httpUrl"` ina `settings.json`). Ní raibh connectors saincheaptha ag aip ghréasáin Gemini nuair a scríobhadh é seo.

Is féidir go dtiocfadh athrú ar ainmneacha na roghchlár sna haipeanna AI de réir leagain agus teanga.

Tá DevSpace tástáilte le ChatGPT. Leanann Claude agus Gemini an caighdeán MCP céanna, ach níor tástáladh fós iad le DevSpace.

## Cad is féidir leis an AI a dhéanamh

Oscaileann an AI fillteán amháin de do thionscadail mar spás oibre, agus ansin úsáideann sé na huirlisí seo:

| Uirlis | Cad a dhéanann sí |
|---|---|
| `open_workspace`, `open_default_workspace` | Fillteán tionscadail a oscailt (agus a `AGENTS.md` / `CLAUDE.md` a léamh). |
| `read`, `write`, `edit` | Comhaid a léamh, a scríobh, codanna díobh a athrú. |
| `mkdir`, `move`, `ls` | Fillteáin a chruthú, a bhogadh nó a athainmniú, a liostáil. |
| `grep`, `glob` | Cuardach a dhéanamh i ábhar agus in ainmneacha comhad. |
| `bash`, `bash_jobs` | Orduithe a rith (PowerShell de réir réamhshocraithe; cmd, pwsh nó bash más mian leat), fiú fada sa chúlra, ar féidir leat iad a stopadh ón bhfuinneog. |

## Slándáil

- **An cosán rúnda.** Críochnaíonn an seoladh poiblí le `/mcp/<secret>`. Faigheann iarratais tríd an tollán gan é freagra `404`. Coinníonn sé sin strainséirí as cumas ar an seoladh tollán a aimsiú. Caith leis an seoladh iomlán mar phasfhocal. Má sceitheann sé, cliceáil **Gin nua** in Socruithe agus greamaigh an seoladh nua in d'aip AI.
- **Is é rochtain iomlán ar an diosca an réamhshocrú.** Le "An ríomhaire iomlán" is féidir leis an AI aon fhillteán ar do thiomáint a léamh agus a scríobh, ní hamháin an tionscadal oscailte. Coinnítear an t-ascnamh rúnda (eochracha SSH, pasfhocail brabhsálaí agus cosúil leo) agus socruithe féin DevSpace faoi ghlas i gcónaí. Chun rochtain a theorannú, roghnaigh **Fillteáin liostaithe** nó **An tionscadal amháin**. Taifeadtar gach rochtain lasmuigh den tionscadal i `.devspace-state\outside-access.log`.
- **Ritheann orduithe mar tú féin.** Ritheann an uirlis `bash` orduithe le cearta do chuntais Windows. Ceangail aipeanna AI a bhfuil muinín agat astu amháin, agus cuir faoi deara an logchomhad.
- **Áitiúil amháin.** Le `provider = 'off'` níl aon rud inrochtana ón taobh amuigh; éisteann an freastalaí ag `127.0.0.1`.

## Nuashonruithe

Breathnaíonn **Socruithe → Nuashonruithe → Seiceáil le haghaidh nuashonruithe** ar [eisiúintí GitHub](https://github.com/snakex21/devspace-go/releases) an stóras seo. Le "Seiceáil nuair a thosaíonn DevSpace (uaireanta amháin in aghaidh an lae ar a mhéad)" ar siúl (an réamhshocrú), seiceálann sé uaireanta amháin in aghaidh an lae ar a mhéad agus ní inseann sé ach duit; ní shuiltear aon rud gan do chlic.

Íoslódálann **Íoslódáil agus suiteáil** `devspace-gui.exe`, `devspace.exe` agus `SHA256SUMS`, agus seiceálann sé an dá chomhad i gcoinne na suimeanna. Mura bhfuil suim ag teacht leis, ní athraíonn aon rud. Seachas sin, dúnann DevSpace, cuireann a chuid comhad in ionad na seanchomhad, coinníonn na cinn roimhe mar `.old`, agus atosaíonn sé. Taispeánann **Cad atá nua** nótaí na heisiúna. Cuireann **Athchóirigh an leagan roimhe** na comhaid `.old` ar ais.

Ní théann nuashonrú i bhfeidhm ar do `devspace.toml` ná ar an bhfillteán `.devspace-state`.

## Fabhtcheartú

| Fadhb | Cad atá le déanamh |
|---|---|
| "Port 7676 is in use" | Tá clár eile ag úsáid an phoirt. Ainmníonn an fhuinneog é; roghnaigh port eile in Socruithe, nó dún an clár eile. Más DevSpace eile é, úsáid Glac an smacht. |
| Ní thosaíonn an tollán | Seiceáil an logchomhad (scagaire Nasc). Maidir le ngrok: an bhfuil `ngrok.exe` i `tools`, an bhfuil an authtoken sábháilte, an bhfuil an fearann ceart? Triailfidh DevSpace an chéad tollán eile ansin. |
| Ní féidir leis an aip AI nascadh | Cóipeáil an seoladh arís (caithfidh sé críochnú le do chosán rúnda), seiceáil go bhfuil an stádas "Ag rith" agus go dtaispeánann an tollán "ngrok — ag obair". Le tollán randamach athraíonn an seoladh ag gach tús. |
| D'athraigh an seoladh tar éis atosaithe | Úsáid tollán seasmhach: ngrok le fearann statach, nó seoladh buan Cloudflare. |
| Chuaigh na socruithe amú | Socruithe → Athchóirigh → Athchóirigh na réamhshocruithe. Fanann an seanchomhad mar `devspace.toml.bak-...`. |
| Thit DevSpace | Atosaíonn sé leis féin agus taispeánann sé tuarascáil ghearr an chéad uair eile. Tá an logchomhad iomlán i `.devspace-state\logs`. |

## Tógáil ó fhoinse

Scríobhadh DevSpace 3 i [Zig](https://ziglang.org) 0.15.2 agus níl aon spleáchais eile aige.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

Ritheann `zig.cmd` an tiomsaitheoir pinn ó `tools\` (féach [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Tá na tástálacha GUI agus athléimneachta i `tests\`; cuireann [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) agus [docs/RESILIENCE.md](../docs/RESILIENCE.md) an dearadh agus torthaí na dtástálacha síos.

Scríobhadh leaganacha roimh 3.0 i Go. Tá an cód sin i stair git (clib nó commit roimh an athrú); léann DevSpace 3 an seanchomhad `.devspace\config.json` uair amháin agus cruthaíonn `devspace.toml` as.

Féach [NOTICE.md](../NOTICE.md) le haghaidh ceadanna na gcodanna ar a dtugtar.
