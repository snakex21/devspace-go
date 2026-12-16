# DevSpace

[English](../README.md) · [Polski](pl.md) · [lingwi oħra](../README.md)

**Ħalli lil ChatGPT, Claude jew app ieħor tal-AI jaħdmu fil-proġetti fuq il-kompjuter Windows tiegħek.**

DevSpace huwa server MCP lokali żgħir għal Windows. L-app tal-AI tiegħek tgħaqqad ruħha miegħu permezz ta' taħt pubbliku u mbagħad tista' taqra, tfittex, tedita u taħdem il-kodiċi fil-folders lokali tiegħek. Il-fajls jibqgħu fuq il-kompjuter tiegħek, u xejn ma jitgħabba f'servizz addizzjonali: DevSpace jiftaħ biss it-taħt u jwieġeb it-talbiet tal-app tal-AI.

![Il-finestra tad-DevSpace, qed taħdem](../docs/img/en-overview-dark.png)

## Kontenut

- [Bidu rapidu](#bidu-rapidu)
- [Il-finestra](#il-finestra)
- [Impostazzjonijiet](#impostazzjonijiet)
- [Tuneli u l-ordni tagħhom](#tuneli-u-l-ordni-tagħhom)
- [Tqabbid ChatGPT, Claude u Gemini](#tqabbid-chatgpt-claude-u-gemini)
- [X'jista' jagħmel l-AI](#xjista-jagħmel-l-ai)
- [Sigurtà](#sigurtà)
- [Aġġornamenti](#aġġornamenti)
- [Soluzzjoni ta' problemi](#soluzzjoni-ta-problemi)
- [Bini mill-kodiċi sors](#bini-mill-kodiċi-sors)

## Bidu rapidu

1. Niżżel `devspace-gui.exe` minn [Releases](https://github.com/snakex21/devspace-go/releases) u poġġih f'folder tiegħu stess, pereżempju `C:\DevSpace`. `devspace.exe` huwa l-istess server mingħajr finestra, għall-konsolla.
2. Għal indirizz pubbliku stabbli, ikseb kont b'xejn ta' [ngrok](https://ngrok.com). Poġġi `ngrok.exe` f'folder `tools` ħdejn DevSpace, mexxi `ngrok config add-authtoken <your token>` darba, u ikkopja d-dominju statiku b'xejn tiegħek (pereżempju `name.ngrok-free.app`) mid-dashboard ta' ngrok.
3. Ikklikkja darbtejn fuq `devspace-gui.exe`. Fl-ewwel bidu, jikteb fajl `devspace.toml` bil-kummenti ħdejh u jibda s-server u t-taħt.
4. Fil-**Impostazzjonijiet**, żid il-folders tal-proġetti tiegħek u waħħal id-dominju ta' ngrok, mbagħad ikklikkja **Salva** u **Erġa' ibda**.
5. Ikklikkja **Ikopja** ħdejn "Indirizz tas-server MCP" u żid dak l-indirizz fl-app tal-AI tiegħek (ara [Tqabbid](#tqabbid-chatgpt-claude-u-gemini)).

Ma hemm bżonn ta' l-ebda installatur u l-ebda linja tal-kmand. Is-settings kollha jinsabu fil-finestra u fil-fajl `devspace.toml`; it-tnejn jibqgħu sinkronizzati.

## Il-finestra

**Ħarsa ġenerali** juri:

- **Indirizz tas-server MCP**: l-indirizz pubbliku bil-mogħdija sigrieta. Huwa moħbi sakemm ikklikkja **Uri**; **Ikopja** jikkopjah;
- **Tunnel** li qed jintuża u l-istat tiegħu;
- **Indirizz lokali** (`http://127.0.0.1:7676/mcp`) u l-fajl tas-settings;
- **Ibda**, **Waqqaf** u **Erġa' ibda**, u **Kif nikkonnettja?**;
- **Log**: linja waħda għal kull sejħa ta' għodda li l-AI tagħmel (x'inhu, fejn, ir-riżultat u l-ħin), flimkien ma' messaġġi ta' konnessjoni u żbalji. Iffiltrah b'Kollox / Għodod / Konnessjoni / Żbalji, jew fittex fih.

![Kif tgħaqqad](../docs/img/en-help.png)

Jekk DevSpace ieħor diġà qed jaħdem fuq l-istess port (pereżempju l-verżjoni tal-konsolla), il-finestra tgħid dan u toffri **Ieħu kontroll** jew **Ara biss**.

DevSpace jista' jibda ma' Windows (shortcut fil-folder Startup tiegħek) u jista' jgħix fl-area tan-notifikazzjonijiet. L-ikona fil-tray turi l-istat, u l-menu tagħha għandu Uri, Ikopja l-indirizz, Erġa’ ibda u Oħroġ.

## Impostazzjonijiet

![Settings](../docs/img/en-settings-dark.png)

| Taqsima | Dak li tistabbilixxi |
|---|---|
| Indirizz lokali | L-indirizz tas-smigħ (`127.0.0.1` = dan il-kompjuter biss, irrakkomandat) u l-port (default `7676`). |
| Fowlders | Il-folders tal-proġetti li l-AI tista' tiftaħ; l-ewwel wieħed huwa d-default. **Aċċess barra mill-proġett**: Il-kompjuter kollu (default), Fowlders elenkati, jew Il-proġett biss. |
| Dehra u lingwa | 48 lingwa (jew il-lingwa ta' Windows), it-tema Ċar, Skur jew Tas-sistema, u kemm hu dettaljat il-log. |
| Ibda | Ibda s-server u t-taħt meta tiftaħ il-finestra (default mixgħul); ibda ma' Windows; żomm l-ikona fl-area tan-notifikazzjonijiet. |
| Tunnel | L-ordni tat-tuneli, id-dominju ta' ngrok u l-mogħdija ta' `ngrok.exe`, indirizz Cloudflare permanenti u t-token tiegħu, il-mogħdija sigrieta. |
| Aġġornamenti | Iċċekkja għal aġġornamenti, u jekk jiċċekkjax meta jibda (għal mill-inqas darba kuljum). |
| Erġa' lura | **Erġa' lura l-impostazzjonijiet default**: il-fajl attwali jinżamm bħala `devspace.toml.bak-<date-time>`, u l-mogħdija sigrieta tibqa' sakemm ma titlobx waħda ġdida. Kull taqsima għandha wkoll il-link **Erġa' lura d-default** tagħha stess. |

Il-bidliet jiġu salvati b'**Salva**. Xi wħud minnhom (port, taħt) japplikaw wara **Erġa' ibda**; il-finestra tgħidlek meta.

## Tuneli u l-ordni tagħhom

L-app tal-AI taħdem fuq il-cloud, għalhekk teħtieġ indirizz HTTPS pubbliku li jwassal għall-kompjuter tiegħek. DevSpace jipprova t-tuneli mill-quċċata tal-lista u juża l-ewwel wieħed li jaħdem:

![L-ordni tat-tuneli](../docs/img/en-tunnels-dark.png)

| Tunnel | Indirizz | Dak li jeħtieġ |
|---|---|---|
| Indirizz Cloudflare permanenti | L-hostname tiegħek stess, qatt ma jinbidel | Dominju fuq Cloudflare u token tat-tunnel minn Cloudflare Zero Trust; `cloudflared.exe` f'`tools`. |
| **ngrok (irrakkomandat)** | Id-dominju statiku b'xejn tiegħek, qatt ma jinbidel | Kont ngrok b'xejn, `ngrok.exe` f'`tools`, l-authtoken salvat b'`ngrok config add-authtoken`, u d-dominju fil-Impostazzjonijiet. |
| Tunnel Cloudflare mgħaġġel | Każwali, ġdid f'kull bidu | `cloudflared.exe` f'`tools`. Ebda kont. |
| pinggy | Każwali, ġdid f'kull bidu | `ssh.exe` (mibni f'Windows). Ebda kont; is-sessjonijiet b'xejn għandhom limitu ta' ħin. |

L-indirizz stabbli huwa importanti: b'wieħed każwali, trid tqiegħed l-indirizz il-ġdid fl-app tal-AI wara kull restart. Għalhekk ngrok bi dominju statiku b'xejn huwa l-għażla rrakkomandata. Neħħi l-kaxxa biex taqbeż tunnel, uża l-vleġeġ biex tbiddel l-ordni, jew issettja `provider = 'off'` fil-`devspace.toml` biex iż-żamm DevSpace lokali biss.

Meta t-tunnel jinqata' (rqad, bidla fin-netwerk, il-limitu tal-fornitur), DevSpace jinnota dan u jerġa' jgħaqqad, u jmur għat-tunnel li jmiss jekk ikun meħtieġ.

## Tqabbid ChatGPT, Claude u Gemini

Ikkopja l-**Indirizz tas-server MCP** mill-finestra. Jidher bħal `https://name.ngrok-free.app/mcp/<secret>`. Żidu mal-app tal-AI tiegħek bħala server MCP remot. DevSpace juża t-trasport Streamable HTTP u ma jeħtieġx sign-in (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ixgħel Developer mode, mbagħad Create → waħħal l-indirizz → Authentication: none.
- **Claude** (claude.ai jew l-app tad-desktop): Settings → Connectors → Add custom connector → waħħal l-indirizz.
- **Gemini**: il-Gemini CLI jgħaqqad ma' servers tal-MCP (`"httpUrl"` fil-fajl `settings.json` tiegħu). L-app tal-web ta' Gemini ma kellhiex konnettorji personalizzati meta nkiteb dan.

L-ismijiet tal-menus fl-apps tal-AI jistgħu jvarjaw skont il-verżjoni u l-lingwa.

DevSpace ġie ttestjat ma' ChatGPT. Claude u Gemini jsegwu l-istess standard tal-MCP iżda għadhom ma ġewx ittestjati ma' DevSpace.

## X'jista' jagħmel l-AI

L-AI tiftaħ wieħed mill-folders tal-proġetti tiegħek bħala workspace, u mbagħad tuża dawn l-għodod:

| Għodda | X'tagħmel |
|---|---|
| `open_workspace`, `open_default_workspace` | Tiftaħ folder ta' proġett (u taqra l-`AGENTS.md` / `CLAUDE.md` tiegħu). |
| `read`, `write`, `edit` | Taqra fajls, tikitibhom, tbiddel partijiet minnhom. |
| `mkdir`, `move`, `ls` | Toħloq folders, tmexxi jew tibdel l-isem, tlisti. |
| `grep`, `glob` | Tfittex fil-kontenut u fl-ismijiet tal-fajls. |
| `bash`, `bash_jobs` | Tmexxi kmandi (PowerShell b'default; cmd, pwsh jew bash jekk tagħżel), anke dawk twal fil-background, li tista' twaqqaf mill-finestra. |

## Sigurtà

- **Il-mogħdija sigrieta.** L-indirizz pubbliku jispiċċa b'`/mcp/<secret>`. Talbiet permezz tat-tunnel mingħajrha jirċievu `404`. Din iżżomm lil barranin li jsibu l-indirizz tat-tunnel tiegħek 'il barra. Ittratta l-indirizz kollu bħala password. Jekk jitxerred, ikklikkja **Oħloq ġdid** fil-Impostazzjonijiet u waħħal l-indirizz il-ġdid fl-app tal-AI tiegħek.
- **L-aċċess għad-disk kollu huwa d-default.** Bi "Il-kompjuter kollu", l-AI tista' taqra u tikteb kwalunkwe folder fuq id-drives tiegħek, mhux biss il-proġett miftuħ. Il-maħżen tal-kredenzjali (SSH keys, passwords tal-browser u simili) u s-settings stess ta' DevSpace dejjem huma mblukkati. Biex tillimita l-aċċess, agħżel **Fowlders elenkati** jew **Il-proġett biss**. Kull aċċess barra mill-proġett jiġi rreġistrat f'`.devspace-state\outside-access.log`.
- **Il-kmandi jitmexxew bismek.** L-għodda `bash` tmexxi kmandi bid-drittijiet tal-kont Windows tiegħek. Ikkonnettja biss apps tal-AI li tafdahom, u ara l-log.
- **Lokali biss.** B'`provider = 'off'`, xejn ma jintlaħaq minn barra; is-server jisma' fuq `127.0.0.1`.

## Aġġornamenti

**Impostazzjonijiet → Aġġornamenti → Iċċekkja għal aġġornamenti** iħares lejn il-[GitHub releases](https://github.com/snakex21/devspace-go/releases) ta' dan ir-repożitorju. Bi "Iċċekkja meta jibda DevSpace (l-aktar darba kuljum)" mixgħul (default), jara għal mill-inqas darba kuljum u jgħid biss; xejn ma jitqiegħed mingħajr il-klikk tiegħek.

**Niżżel u installa** jniżżel `devspace-gui.exe`, `devspace.exe` u `SHA256SUMS`, u jivverifikaż-żewġ fajls kontra s-sums. Jekk sum ma jaqbilx, xejn ma jinbidel. Imbagħad DevSpace jagħlaq, jissostitwixxi l-fajls tiegħu, iżomm dawk preċedenti bħala `.old` u jerġa' jibda. **X'inhu ġdid** juri n-noti tar-rilaxx. **Erġa' lura għall-verżjoni preċedenti** iġib lura l-fajls `.old`.

Il-`devspace.toml` tiegħek u l-folder `.devspace-state` ma jiġux ittuċċati mill-aġġornament.

## Soluzzjoni ta' problemi

| Problema | X'għandek tagħmel |
|---|---|
| "Port 7676 is in use" | Programm ieħor juża l-port. Il-finestra tismihi; agħżel port ieħor fil-Impostazzjonijiet, jew agħlaq il-programm l-ieħor. Jekk huwa DevSpace ieħor, uża Ieħu kontroll. |
| It-taħt ma jibdiex | Iċċekkja l-log (filtru Konnessjoni). Għal ngrok: `ngrok.exe` hux f'`tools`, l-authtoken hux salvat, id-dominju hux korrett? DevSpace imbagħad jipprova t-tunnel li jmiss. |
| L-app tal-AI ma tistax tgħaqqad | Ikkopja mill-ġdid l-indirizz (irid jispiċċa bil-mogħdija sigrieta tiegħek), iċċekkja li l-istat huwa "Qed jaħdem", u li t-tunnel juri "ngrok — qed jaħdem". B'tunnel każwali, l-indirizz jinbidel f'kull bidu. |
| L-indirizz inbidel wara restart | Uża tunnel stabbli: ngrok b'dominju statiku, jew indirizz Cloudflare permanenti. |
| Is-settings marru ħażin | Impostazzjonijiet → Erġa' lura → Erġa' lura l-impostazzjonijiet default. Il-fajl il-qadim jibqa' bħala `devspace.toml.bak-...`. |
| DevSpace waqa' | Jerġa' jibda waħdu, u l-ħin li jmiss juri rapport qasir. Il-log sħiħ jinsab f'`.devspace-state\logs`. |

## Bini mill-kodiċi sors

DevSpace 3 huwa miktub f'[Zig](https://ziglang.org) 0.15.2 u m'għandux dipendenzi oħra.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` imexxi l-kompilatur ippinnjat minn `tools\` (ara [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). It-testijiet tal-GUI u tar-reżiljenza jinsabu f'`tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) u [docs/RESILIENCE.md](../docs/RESILIENCE.md) jiddeskrivu d-disinn u r-riżultati tat-testijiet.

Il-verżjonijiet ta' qabel 3.0 kienu miktuba f'Go. Dak il-kodiċi jinsab fl-istorja tal-git (tag jew commit ta' qabel it-tibdil); DevSpace 3 jaqra darba l-fajl qadim `.devspace\config.json` u jikteb minnu `devspace.toml`.

Ara [NOTICE.md](../NOTICE.md) għal-liċenzji tal-partijiet inklużi.
