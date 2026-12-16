# DevSpace

**Ħalli ChatGPT, Claude jew app ieħor tal-AI jaħdmu fil-proġetti fuq il-kompjuter tiegħek stess.**

DevSpace huwa server MCP lokali żgħir għal Windows (b'finestra), u għal Linux u macOS (programm ta' console, sperimentali). L-app tal-AI tiegħek tikkonnettja magħha permezz ta' tunnel pubbliku, u mbagħad tista' taqra, tfittex, teditja u tmexxi kodiċi fil-folders lokali tiegħek. Il-fajls jibqgħu fuq il-kompjuter tiegħek u ma jitgħabbew xejn f'servizz addizzjonali: DevSpace jiftaħ biss it-tunnel u jwieġeb it-talbiet tal-app tal-AI.

![Il-finestra ta' DevSpace, taħdem](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [lingwi oħra](../README.md)

## Kontenut

- [Bidu rapidu](#bidu-rapidu)
- [Linux u macOS (sperimentali)](#linux-u-macos-sperimentali)
- [Aġġornament minn DevSpace 2.x](#aġġornament-minn-devspace-2x)
- [Il-finestra](#il-finestra)
- [Impostazzjonijiet](#impostazzjonijiet)
- [It-tuneli u l-ordni tagħhom](#it-tuneli-u-l-ordni-tagħhom)
- [Konnessjoni ma' ChatGPT, Claude u Gemini](#konnessjoni-ma-chatgpt-claude-u-gemini)
- [X'jista' jagħmel l-AI](#xjista-jagħmel-l-ai)
- [Sigurtà](#sigurtà)
- [Aġġornamenti](#aġġornamenti)
- [Soluzzjoni ta' problemi](#soluzzjoni-ta-problemi)
- [Bini mis-sors](#bini-mis-sors)

## Bidu rapidu

1. Niżżel `devspace-gui.exe` minn [Releases](https://github.com/snakex21/devspace-go/releases) u poġġih f'folder tiegħu, pereżempju `C:\DevSpace`. `devspace.exe` huwa l-istess server mingħajr finestra, għal console.
2. Għal indirizz pubbliku stabbli, irreġistra kont ngrok bla ħlas fuq [ngrok](https://ngrok.com). Poġġi `ngrok.exe` f'folder `tools` ħdejn DevSpace, mexxi `ngrok config add-authtoken <your token>` darba, u ikkopja d-dominju statiku bla ħlas tiegħek (pereżempju `name.ngrok-free.app`) mid-dashboard ta' ngrok.
3. Ikklikkja darbtejn fuq `devspace-gui.exe`. Fl-ewwel tnedija, jikteb `devspace.toml` bil-kummenti ħdejh u jibda s-server u t-tunnel.
4. Fil-**Impostazzjonijiet**, żid il-folders tal-proġetti tiegħek u waħħal id-dominju ta' ngrok, imbagħad ikklikkja **Salva** u **Erġa' ibda**.
5. Ikklikkja **Ikopja** ħdejn "Indirizz tas-server MCP" u żid dak l-indirizz fl-app tal-AI tiegħek (ara [Konnessjoni](#konnessjoni-ma-chatgpt-claude-u-gemini)).

Ma hemm bżonn ta' installatur u lanqas ta' linja tal-kmand. Is-settings kollha jinsabu fil-finestra u f'`devspace.toml`; it-tnejn jibqgħu sinkronizzati.

## Linux u macOS (sperimentali)

Mill-verżjoni 3.1 kull rilaxx għandu wkoll pakketti għal console: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) u `devspace-macos-x64.tar.gz` (Intel). Huwa l-istess server bl-istess għodod u tuneli bħal `devspace.exe`, mingħajr finestra: is-settings jinsabu f'`devspace.toml`. Dawn il-pakketti jinbnew u jiġu ttestjati awtomatikament fuq GitHub, imma għadhom ftit użati fuq kompjuters veri, għalhekk irrapporta l-problemi.

1. Niżżel il-pakkett għas-sistema tiegħek u `SHA256SUMS` minn [Releases](https://github.com/snakex21/devspace-go/releases), iċċekkjah (`sha256sum -c SHA256SUMS --ignore-missing`, fuq macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) u estrah: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` u, jekk l-għodda tal-estrazzjoni tilfet il-modalità, `chmod +x devspace`. Fuq macOS il-programm mhuwiex notarizzat; jekk macOS jirrifjuta li jiftaħha, mexxi `xattr -d com.apple.quarantine devspace` (biss għal fajl li s-somma tiegħu ċċekkjajt).
3. Mexxi `./devspace`. Fl-ewwel tnedija jikteb `devspace.toml` bil-kummenti fil-folder `~/.config/devspace/` fuq Linux (`$XDG_CONFIG_HOME/devspace` jekk hu settjat) jew f'`~/Library/Application Support/DevSpace/` fuq macOS, bl-istat tiegħu f'`.devspace-state` ħdejh, u jibda s-server u t-tunnel. Għal setup portabbli, poġġi `devspace.toml` ħdejn il-programm: mbagħad jintuża dak il-folder. `--config FILE` jagħżel fajl ieħor.
4. Programmi tat-tunnel: installa `ngrok` jew `cloudflared` (fil-`PATH` tiegħek) jew poġġihom f'folder `tools` ħdejn il-programm jew ħdejn `devspace.toml`; pinggy juża `ssh` (OpenSSH).
5. Editja `devspace.toml` (folders tal-proġetti taħt `[workspaces]`, id-dominju ta' ngrok taħt `[tunnel.ngrok]`), imbagħad waqqaf DevSpace b'Ctrl+C u erġa' ibdih. Ikkopja l-indirizz tas-server MCP mill-kaxxa fil-console u żidu fl-app tal-AI tiegħek (ara [Konnessjoni](#konnessjoni-ma-chatgpt-claude-u-gemini)).

X'inhu differenti minn Windows:

- Il-għodda `bash` tmexxi l-shell tal-login tiegħek `bash -l` (jew `sh` jekk ma jkunx hemm bash); PowerShell 7 (`pwsh`) b'`shell = 'powershell'`.
- L-aċċess sħiħ jimblokka wkoll il-keychains u l-keyrings (`~/Library/Keychains`, `~/.local/share/keyrings`), il-profili tal-browser u l-folder tas-settings tad-DevSpace innifsu. `devspace.toml` u l-fajls tal-istat jistgħu jinqraw minnek biss.
- Meta kmand jitwaqqaf, jitwaqqaf miegħu dak kollu li beda, ħlief programmi li jħallu s-sessjoni tiegħu apposta (daemons, `setsid`).
- Ebda aġġornament awtomatiku: niżżel il-pakkett il-ġdid u ibdel il-programm.
- Il-bidu mas-sistema mhuwiex mibni fih. Jekk trid dan, uża servizz tal-utent systemd fuq Linux (`~/.config/systemd/user/devspace.service` b'`ExecStart=/path/to/devspace` u `Restart=on-failure`, imbagħad `systemctl --user enable --now devspace`) jew LaunchAgent b'`KeepAlive` fuq macOS.

## Aġġornament minn DevSpace 2.x

**DevSpace 3.0.0 kien għal Windows biss.** Mill-3.1 'il quddiem, Linux u macOS għandhom il-pakketti tal-console hawn fuq (sperimentali); tista' wkoll tibqa' tuża DevSpace 2.x hemm.

1. Agħlaq DevSpace 2.x.
2. Poġġi `devspace-gui.exe` (u `devspace.exe` jekk tuża console) fil-folder tad-DevSpace l-antik tiegħek, jew f'folder ġdid, u ikklikkja darbtejn fuq `devspace-gui.exe`.
3. **Waħħal l-indirizz il-ġdid fl-app tal-AI tiegħek.** DevSpace 2.x ma kellux triq sigrieta, għalhekk l-indirizz fl-app tal-AI tiegħek jispiċċa b'`/mcp` u ma jibqax jaħdem permezz tat-tunnel. Ikkopja l-**Indirizz tas-server MCP** il-ġdid mill-finestra (jispiċċa b'`/mcp/<secret>`) u ibdel l-indirizz il-qadim fl-app tal-AI: neħħi l-konnettur il-qadim u żid wieħed ġdid b'dan l-indirizz.

Is-settings tiegħek jinġarru: fl-ewwel tnedija, DevSpace 3 jaqra darba l-`.devspace\config.json` il-qadim (folders, port, modalità ta' aċċess, tunnel, dominju ta' ngrok) u jikteb `devspace.toml`. Il-folder `tools` (`ngrok.exe`, `cloudflared.exe`) jintuża bħal qabel. Jekk tuża indirizz Cloudflare permanenti, indirizzah lejn il-port il-ġdid tat-tunnel (ara [Tuneli](#it-tuneli-u-l-ordni-tagħhom)).

## Il-finestra

**Ħarsa ġenerali** juri:

- l-**Indirizz tas-server MCP**: l-indirizz pubbliku bit-triq sigrieta. Huwa moħbi sakemm tikklikkja **Uri**; **Ikopja** jikkopjah;
- it-**Tunnel** użat u l-istat tiegħu;
- il-**Indirizz lokali** (`http://127.0.0.1:7676/mcp`) u l-fajl tas-settings;
- **Ibda**, **Waqqaf** u **Erġa' ibda**, u **Kif nikkonnettja?**;
- il-**Log**: linja waħda għal kull sejħa ta' għodda li l-AI tagħmel (x'inhu, fejn, ir-riżultat u l-ħin), flimkien ma' messaġġi ta' konnessjoni u żbalji. Iffiltrah b'Kollox / Għodod / Konnessjoni / Żbalji, jew fittex fih.

![Kif tikkonnettja](../docs/img/en-help.png)

Jekk DevSpace ieħor diġà jaħdem fuq l-istess port (pereżempju l-verżjoni tal-console), il-finestra tgħid hekk u toffri **Ieħu kontroll** jew **Ara biss**.

DevSpace jista' jibda ma' Windows (shortcut fil-folder Startup) u jista' jgħix fl-area tan-notifiki. L-ikona tal-tray turi l-istat, u l-menu tagħha fih Uri, Ikopja l-indirizz, Erġa’ ibda u Oħroġ.

## Impostazzjonijiet

![Impostazzjonijiet](../docs/img/en-settings-dark.png)

| Taqsima | Dak li tistabbilixxi |
|---|---|
| Indirizz lokali | L-indirizz tal-ascolt (`127.0.0.1` = dan il-kompjuter biss, din hija l-għażla rrakkomandata) u l-port (default `7676`). |
| Fowlders | Il-folders tal-proġetti li l-AI tista' tiftaħ; l-ewwel wieħed huwa d-default. **Aċċess barra mill-proġett**: Il-kompjuter kollu (default), Fowlders elenkati, jew Il-proġett biss. |
| Dehra u lingwa | 47 lingwa (jew il-lingwa ta' Windows), it-tema Ċar, Skur jew Tas-sistema, kemm għandu jkun dettaljat il-log. |
| Ibda | Ibda s-server u t-tunnel meta tinfetaħ il-finestra (default mixgħul); ibda ma' Windows; żomm l-ikona fl-area tan-notifiki. |
| Tunnel | L-ordni tat-tuneli, id-dominju ta' ngrok u l-path ta' `ngrok.exe`, indirizz Cloudflare permanenti u t-token tiegħu, it-triq sigrieta. |
| Aġġornamenti | Iċċekkja għal aġġornamenti, u jekk għandux jiċċekkja meta jibda (mill-inqas darba kuljum). |
| Erġa' lura | **Erġa' lura l-impostazzjonijiet default**: il-fajl attwali jinżamm bħala `devspace.toml.bak-<data-ħin>`, u t-triq sigrieta tibqa' sakemm ma titlobx waħda ġdida. Kull taqsima għandha wkoll il-link **Erġa' lura d-default** tagħha stess. |

Il-bidliet jinħażnu b'**Salva**. Xi wħud minnhom (port, tunnel) jidħlu fis-seħħ wara **Erġa' ibda**; il-finestra tgħidlek meta.

## It-tuneli u l-ordni tagħhom

L-app tal-AI taħdem fil-cloud, għalhekk għandha bżonn indirizz HTTPS pubbliku li jwassal għall-kompjuter tiegħek. DevSpace jipprova t-tuneli mill-quċċata tal-lista u juża l-ewwel wieħed li jaħdem:

![L-ordni tat-tuneli](../docs/img/en-tunnels-dark.png)

| Tunnel | Indirizz | Dak li jeħtieġ |
|---|---|---|
| Indirizz Cloudflare permanenti | Hostname tiegħek stess, qatt ma jinbidel | Dominju fuq Cloudflare u token tat-tunnel minn Cloudflare Zero Trust; `cloudflared.exe` f'`tools`. F'Cloudflare, issettja s-servizz tat-tunnel għal `http://127.0.0.1:7677` (il-port lokali + 1). |
| **ngrok (irrakkomandat)** | Id-dominju statiku bla ħlas tiegħek, qatt ma jinbidel | Kont ngrok bla ħlas, `ngrok.exe` f'`tools`, l-authtoken salvat bi `ngrok config add-authtoken`, u d-dominju f'Impostazzjonijiet. |
| Tunnel Cloudflare mgħaġġel | Każwali, ġdid f'kull tnedija | `cloudflared.exe` f'`tools`. Ma jeħtieġx kont. |
| pinggy | Każwali, ġdid f'kull tnedija | `ssh.exe` (mibni f'Windows). Ma jeħtieġx kont; is-sessjonijiet bla ħlas għandhom limitu ta' ħin. |

L-indirizz stabbli huwa importanti: b'wieħed każwali, kull darba li terġa' tibda trid tilsaq indirizz ġdid fl-app tal-AI. Għalhekk ngrok b'dominju statiku bla ħlas huwa l-għażla rrakkomandata. Neħħi l-kaxxa biex taqbeż tunnel, uża l-vleġeġ biex tbiddel l-ordni, jew issettja `provider = 'off'` f'`devspace.toml` biex DevSpace jibqa' lokali biss.

Meta t-tunnel jinqata' (rqad, bidla fin-netwerk, limitu tal-fornitur), DevSpace jinnota dan u jerġa' jikkonnettja, u jmur għat-tunnel li jmiss jekk ikun meħtieġ.

## Konnessjoni ma' ChatGPT, Claude u Gemini

Ikkopja l-**Indirizz tas-server MCP** mill-finestra. Jidher bħal `https://name.ngrok-free.app/mcp/<secret>`. Żidu mal-app tal-AI tiegħek bħala server MCP remot. DevSpace juża t-trasport Streamable HTTP u ma jeħtieġx sinjatura (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ixgħel Developer mode, imbagħad Create → waħħal l-indirizz → Authentication: none.
- **Claude** (claude.ai jew app tad-desktop): Settings → Connectors → Add custom connector → waħħal l-indirizz.
- **Gemini**: Gemini CLI jikkonnettja ma' servers MCP (`"httpUrl"` fil-`settings.json` tiegħu). L-app tal-web ta' Gemini ma kellhiex konnetturi personalizzati meta nkiteb dan.

L-ismijiet tal-menus fl-apps tal-AI jistgħu jvarjaw skont il-verżjoni u l-lingwa.

DevSpace ġie ttestjat ma' ChatGPT. Claude u Gemini jsegwu l-istess standard MCP imma għadhom ma ġewx ittestjati ma' DevSpace.

## X'jista' jagħmel l-AI

L-AI tiftaħ wieħed mill-folders tal-proġetti tiegħek bħala spazju tax-xogħol, u mbagħad tuża dawn l-għodod:

| Għodda | Dak li tagħmel |
|---|---|
| `open_workspace`, `open_default_workspace` | Tiftaħ folder ta' proġett (u taqra l-`AGENTS.md` / `CLAUDE.md` tiegħu). |
| `read`, `write`, `edit` | Taqra fajls, tikteb fihom, tbiddel partijiet minnhom. |
| `mkdir`, `move`, `ls` | Toħloq folders, timxi jew terġa' ssemmi, tlissen. |
| `grep`, `glob` | Tfittex fil-kontenut u fl-ismijiet tal-fajls. |
| `bash`, `bash_jobs` | Tmexxi kmandi (PowerShell b'default; cmd, pwsh jew bash jekk tagħżel), anke twal, fil-background, li tista' twaqqaf mill-finestra. |

## Sigurtà

- **It-triq sigrieta.** L-indirizz pubbliku jispiċċa b'`/mcp/<secret>`. Talbiet permezz tat-tunnel mingħajrha jirċievu `404`. Din iżżomm lil barranin li jsibu l-indirizz tat-tunnel tiegħek milli jidħlu. Ittratta l-indirizz sħiħ bħal password. Jekk jitnixxa, ikklikkja **Oħloq ġdid** fil-Impostazzjonijiet u waħħal l-indirizz il-ġdid fl-app tal-AI.
- **Aċċess għad-disk kollu huwa d-default.** Bil-"Il-kompjuter kollu", l-AI tista' taqra u tikteb fi kwalunkwe folder fuq id-drives tiegħek, mhux biss fil-proġett miftuħ. Il-maħżen tal-kredenzjali (ċwievet SSH, passwords tal-browser u simili) u s-settings tad-DevSpace innifsu dejjem huma mblukkati. Biex tillimita l-aċċess, agħżel **Fowlders elenkati** jew **Il-proġett biss**. Kull aċċess barra l-proġett jiġi rreġistrat f'`.devspace-state\outside-access.log`. Dan ifisser ukoll li l-AI tista' tibdel il-programmi li DevSpace jibda (pereżempju `tools\ngrok.exe`) u tmexxi kmandi bid-drittijiet tal-kont tiegħek, għalhekk uża dan biss ma' apps tal-AI u chats li tafdahom.
- **It-traffiku tat-tunnel għandu port tiegħu.** It-tuneli jgħaddu t-traffiku għal port separat fuq `127.0.0.1` (il-port lokali + 1, default `7677`). Kull ħaġa li tasal hemm titqies bħala ġejja mill-internet u teħtieġ it-triq sigrieta, irrispettivament x'jgħidu l-headers tagħha. Il-port lokali jwieġeb biss lill-programmi ta' dan il-kompjuter; talbiet minn programmi tat-tunnel, b'headers ta' forwarding jew b'header `Host` ripetut, jiġu miċħuda jew jitqiesu remoti. Dan il-port qatt ma jiċċaqlaq waħdu: jekk ikun okkupat, DevSpace ma jibdiex u jsemmi l-programm li qed jużah. It-tieqa u l-konsole juru l-port tat-tunnel.
- **Is-sigrieti ta' DevSpace nfushom huma mblukkati.** `devspace.toml` u kull kopja tiegħu (pereżempju `devspace.toml.bak-...`), il-folder `.devspace-state` u `cloudflare-tunnel.json` ma jistgħux jinqraw jew jinbidlu permezz tal-għodod tal-fajls, f'kull folder u f'kull modalità ta' aċċess.
- **It-tqegħid tat-triq sigrieta għal barra** meta tunnel ikun issettjat jitlob konferma, u l-finestra turi twissija ħamra sakemm tibqa' mitfija.
- **Il-kmandi jitmexxew bħalek.** L-għodda `bash` tmexxi kmandi bid-drittijiet tal-kont Windows tiegħek. Ikkonnettja biss apps tal-AI li tafdahom, u sorvelja l-log.
- **Lokali biss.** B'`provider = 'off'`, ebda ħaġa ma tintlaħaq minn barra; is-server jisma' fuq `127.0.0.1`.

## Aġġornamenti

**Impostazzjonijiet → Aġġornamenti → Iċċekkja għal aġġornamenti** jiċċekkja l-[releases ta' GitHub](https://github.com/snakex21/devspace-go/releases) ta' dan ir-repożitorju. Bil-"Iċċekkja meta jibda DevSpace (l-aktar darba kuljum)" mixgħul (default), jiċċekkja mill-inqas darba kuljum u jgħid biss; ebda ħaġa ma titħaddem mingħajr il-klikk tiegħek.

**Niżżel u installa** jniżżel `devspace-gui.exe`, `devspace.exe` u `SHA256SUMS`, u jivverifikaż-żewġ fajls kontra s-somom tagħhom. Jekk xi suma ma taqbilx, ebda ħaġa ma tinbidel. Inkella, DevSpace jagħlaq ruħu, jissostitwixxi l-fajls tiegħu, iżomm dawk preċedenti bħala `.old` u jerġa' jibda. **X'inhu ġdid** juri n-noti tar-rilaxx. **Erġa' lura għall-verżjoni preċedenti** iġib lura l-fajls `.old`.

Il-`devspace.toml` tiegħek u l-folder `.devspace-state` ma jiġux affettwati minn aġġornament. Fuq Linux u macOS ma hemm l-ebda aġġornament awtomatiku: niżżel il-pakkett il-ġdid minn Releases.

## Soluzzjoni ta' problemi

| Problema | X'għandek tagħmel |
|---|---|
| "Port 7676 is in use" | Programm ieħor juża l-port. Il-finestra tgħid liema; agħżel port ieħor fil-Impostazzjonijiet, jew agħlaq il-programm l-ieħor. Jekk huwa DevSpace ieħor, uża Ieħu kontroll. |
| It-tunnel ma jibdiex | Iċċekkja l-log (filtru Konnessjoni). Għal ngrok: `ngrok.exe` hija f'`tools`, l-authtoken salvat, id-dominju korrett? DevSpace imbagħad jipprova t-tunnel li jmiss. |
| L-app tal-AI ma tistax tikkonnettja | Ikkopja mill-ġdid l-indirizz (irid jispiċċa bit-triq sigrieta tiegħek), iċċekkja li l-istat huwa "Qed jaħdem" u li t-tunnel juri "ngrok — qed jaħdem". B'tunnel każwali, l-indirizz jinbidel f'kull tnedija. |
| L-indirizz inbidel wara restart | Uża tunnel stabbli: ngrok b'dominju statiku, jew indirizz Cloudflare permanenti. |
| Is-settings marru ħażin | Impostazzjonijiet → Erġa' lura → Erġa' lura l-impostazzjonijiet default. Il-fajl qadim jibqa' bħala `devspace.toml.bak-...`. |
| DevSpace waqa' | Jerġa' jibda waħdu, u l-ħerġa li jmiss juri rapport qasir. Il-log sħiħ jinsab f'`.devspace-state\logs`. |

## Bini mis-sors

DevSpace 3 huwa miktub fil-[Zig](https://ziglang.org) 0.15.2 u m'għandux dipendenzi oħra.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` jmexxi l-compiler iffissat minn `tools\` (ara [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Il-GUI u t-testijiet tar-reżiljenza jinsabu f'`tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) u [docs/RESILIENCE.md](../docs/RESILIENCE.md) jiddeskrivu d-disinn u r-riżultati tat-testijiet.

Il-verżjonijiet qabel 3.0 inkitbu bil-Go. Dak il-kodiċi jinsab fl-istorja tal-git (it-tag jew il-commit qabel it-tibdil); DevSpace 3 jaqra darba l-`.devspace\config.json` qadim ta' dawk il-verżjonijiet u jikteb `devspace.toml` minnu.

Għal-liċenzji tal-partijiet inklużi, ara [NOTICE.md](../NOTICE.md).
