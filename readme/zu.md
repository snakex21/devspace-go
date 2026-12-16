# DevSpace

**Vumela i-ChatGPT, i-Claude noma olunye uhlelo lwe-AI ukuthi lusebenze kumaphrojekthi akho ekhompyutheni yakho.**

I-DevSpace iyisevha encane yasendaweni ye-MCP ye-Windows (enewindi), nowe-Linux nowe-macOS (uhlelo lwekhonsoli, ekuhlolweni). Uhlelo lwakho lwe-AI luxhuma kuyo ngomhubhe womphakathi (tunnel) bese lungafunda, lusesha, luhlele futhi lusebenzise ikhodi emafolda akho asendaweni. Amafayela ahlala ekhompyutheni yakho, futhi akukho okulayishwa kusevisi eyengeziwe: i-DevSpace ivula umhubhe kuphela futhi iphendula izicelo zohlelo lwe-AI.

![Iwindi le-DevSpace, lisebenza](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [eminye imilimi](../README.md)

## Okuqukethwe

- [Ukuqala ngokushesha](#ukuqala-ngokushesha)
- [I-Linux ne-macOS (ekuhlolweni)](#i-linux-ne-macos-ekuhlolweni)
- [Ukuthuthukisa kusuka ku-DevSpace 2.x](#ukuthuthukisa-kusuka-ku-devspace-2x)
- [Iwindi](#iwindi)
- [Izilungiselelo](#izilungiselelo)
- [Imihubhe nokulandelana kwayo](#imihubhe-nokulandelana-kwayo)
- [Ukuxhuma i-ChatGPT, i-Claude ne-Gemini](#ukuxhuma-i-chatgpt-i-claude-ne-gemini)
- [Yini i-AI engayenza](#yini-i-ai-engayenza)
- [Ukuphepha](#ukuphepha)
- [Izibuyekezo](#izibuyekezo)
- [Ukuxazulula izinkinga](#ukuxazulula-izinkinga)
- [Ukwakha kusuka emthonjeni wekhodi](#ukwakha-kusuka-emthonjeni-wekhodi)

## Ukuqala ngokushesha

1. Landa i-`devspace-gui.exe` kusuka ku-[Releases](https://github.com/snakex21/devspace-go/releases) uyibeke efolda yayo siqu, isibonelo `C:\DevSpace`. I-`devspace.exe` iyisevha efanayo ngaphandle kwewindi, yekhonsoli.
2. Ukuze uthole ikheli lomphakathi elizinzile, thola i-akhawunti yasimahla ye-[ngrok](https://ngrok.com). Beka i-`ngrok.exe` kwifolda ye-`tools` eduze ne-DevSpace, uqalise i-`ngrok config add-authtoken <your token>` kanye, bese ukopisha isizinda sakho sasimahla esimile (isibonelo `name.ngrok-free.app`) kudeshibhodi ye-ngrok.
3. Chofoza kabili i-`devspace-gui.exe`. Ekuqaleni, ibhala i-`devspace.toml` enezimvo eduze kwayo bese iqalisa isevha nomhubhe.
4. Ku-**Izilungiselelo**, engeza amafolda amaphrojekthi akho bese unamathisela isizinda se-ngrok, bese uchofoza **Gcina** no-**Qala kabusha**.
5. Chofoza **Kopisha** eduze kwe-"Ikheli leseva ye-MCP" bese wengeza leli kheli kuhlelo lwakho lwe-AI (bheka [Ukuxhuma](#ukuxhuma-i-chatgpt-i-claude-ne-gemini)).

Akudingeki isifakeli noma umugqa womyalo. Zonke izilungiselelo zisewindini nasku-`devspace.toml`; zombili ziyahambisana njalo.

## I-Linux ne-macOS (ekuhlolweni)

Kusukela ku-3.1 yonke inguqulo inamaphakheji ekhonsoli: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) kanye `devspace-macos-x64.tar.gz` (Intel). Iyisevha efanayo enamathuluzi nemihubhe efanayo ne-`devspace.exe`, ngaphandle kwewindi: izilungiselelo zisku-`devspace.toml`. Lawa maphakheji akhiwa futhi ahlolwa ngokuzenzekelayo ku-GitHub, kodwa asasetshenziswa kancane emishinini yangempela, ngakho sicela ubike izinkinga.

1. Landa iphakheji yesistimu yakho ne-`SHA256SUMS` kusuka ku-[Releases](https://github.com/snakex21/devspace-go/releases), uyihlole (`sha256sum -c SHA256SUMS --ignore-missing`, ku-macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) bese uyikhipha: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` futhi, uma isisetshenziswa sakho sokukhipha silahlekelwe yimodi, `chmod +x devspace`. Ku-macOS uhlelo alugunyaziwe (notarized); uma i-macOS inqaba ukulivula, sebenzisa `xattr -d com.apple.quarantine devspace` (kuphela kwifayela ohlole isamba salo).
3. Qalisa `./devspace`. Ekuqaleni ibhala i-`devspace.toml` enezimvo ku-`~/.config/devspace/` ku-Linux (noma `$XDG_CONFIG_HOME/devspace` uma kusethiwe) noma ku-`~/Library/Application Support/DevSpace/` ku-macOS, isimo sayo sisefolda ye-`.devspace-state` eseduze, bese iqalisa isevha nomhubhe. Ukuze usethe okungathuthwa, beka i-`devspace.toml` eduze nohlelo: lowo folda uyosetshenziswa. I-`--config FILE` ikhetha enye ifayela.
4. Izinhlelo zomhubhe: faka i-`ngrok` noma i-`cloudflared` (kwi-`PATH` yakho) noma uzibeke efolda ye-`tools` eduze nohlelo noma eduze ne-`devspace.toml`; i-pinggy isebenzisa i-`ssh` (OpenSSH).
5. Hlela i-`devspace.toml` (amafolda amaphrojekthi ngaphansi kwe-`[workspaces]`, isizinda se-ngrok ngaphansi kwe-`[tunnel.ngrok]`), bese umisa i-DevSpace nge-Ctrl+C uphinde uyiqalise. Kopisha ikheli leseva ye-MCP kubhokisi ekhonsoli uliyengeze kuhlelo lwakho lwe-AI (bheka [Ukuxhuma](#ukuxhuma-i-chatgpt-i-claude-ne-gemini)).

Umehluko kuWindows:

- Ithuluzi le-`bash` liqalisa i-login shell yakho `bash -l` (noma i-`sh` uma kungekho bash); i-PowerShell 7 (`pwsh`) nge-`shell = 'powershell'`.
- Ukufinyelela okuphelele futhi kuvimba ama-keychain namakhiye (`~/Library/Keychains`, `~/.local/share/keyrings`), amaphrofayli esiphequluli nefolda yezilungiselelo ze-DevSpace. I-`devspace.toml` namafayela esimo ayafundeka nguwe kuphela.
- Uma umyalo umiswa, konke esawuqalisayo nakho kuyamiswa, ngaphandle kwezinhlelo ezishiya useshini waso ngamabomu (ama-daemon, i-`setsid`).
- Akukho sibuyekezo esizenzakalelayo: landa iphakheji entsha ushintshe uhlelo.
- Ukuqala kanye nesistimu akukhona okwakhelwe ngaphakathi. Uma ukudinga, sebenzisa isevisi yomsebenzisi we-systemd ku-Linux (i-`~/.config/systemd/user/devspace.service` enale `ExecStart=/path/to/devspace` ne-`Restart=on-failure`, bese `systemctl --user enable --now devspace`) noma i-LaunchAgent enale `KeepAlive` ku-macOS.

## Ukuthuthukisa kusuka ku-DevSpace 2.x

**I-DevSpace 3.0.0 yayi-Windows kuphela.** Kusukela ku-3.1, i-Linux ne-macOS zinamaphakheji ekhonsoli angenhla (ekuhlolweni); ungaqhubeka usebenzisa i-DevSpace 2.x kulezo zinhlelo.

1. Vala i-DevSpace 2.x.
2. Beka i-`devspace-gui.exe` (kanye ne-`devspace.exe` uma usebenzisa ikhonsoli) efolda ye-DevSpace yakudala, noma kwefolda entsha, bese uchofoza kabili i-`devspace-gui.exe`.
3. **Namathisela ikheli elisha kuhlelo lwakho lwe-AI.** I-DevSpace 2.x yayingenayo indlela eyimfihlo, ngakho ikheli kuhlelo lwakho lwe-AI liphela nge-`/mcp` futhi ngeke lisasebenza ngomhubhe. Kopisha i-**Ikheli leseva ye-MCP** entsha ewindini (iphela nge-`/mcp/<secret>`) bese ushintsha ikheli elidala kuhlelo lwe-AI: susa isixhumi esidala bese wengeza esisha ngaleli kheli.

Izilungiselelo zakho ziyahamba: ekuqaleni, i-DevSpace 3 ifunda kanye i-`.devspace\config.json` endala (amafolda, iphoti, imodi yokufinyelela, umhubhe, isizinda se-ngrok) bese ibhala i-`devspace.toml`. Ifolda ye-`tools` (`ngrok.exe`, `cloudflared.exe`) isasetshenziswa njengakuqala. Uma usebenzisa ikheli elisihlala njalo le-Cloudflare, lishayele eposhini elisha lomhubhe (bheka [Imihubhe](#imihubhe-nokulandelana-kwayo)).

## Iwindi

I-**Ukubuka konke** ibonisa:

- I-**Ikheli leseva ye-MCP**: ikheli lomphakathi nendlela eyimfihlo. Icashile kuze kube yilapho uchofoza i-**Bonisa**; i-**Kopisha** iyikopisha;
- i-**Ithaneli** esetshenzisiwe kanye nesimo sayo;
- i-**Ikheli lasendaweni** (`http://127.0.0.1:7676/mcp`) nefayela lezilungiselelo;
- i-**Qala**, i-**Misa** kanye ne-**Qala kabusha**, nakanye ne-**Ngixhuma kanjani?**;
- i-**Irekhodi**: umugqa oyedwa ngokubizwa ngakunye kwesixhobo i-AI elenzayo (yini, kuphi, umphumela nesikhathi), kanye nemilayezo yokuxhuma namaphutha. Yihlunge nge-Konke / Amathuluzi / Uxhumo / Amaphutha, noma uyisese.

![Indlela yokuxhuma](../docs/img/en-help.png)

Uma i-DevSpace yesinye isivele isebenza eposhini elifanayo (isibonelo inguqulo yekhonsoli), iwindi liyakutshela futhi linikeze i-**Thatha** noma i-**Bona kuphela**.

I-DevSpace ingaqala kanye ne-Windows (isinqamuleli kwifolda ye-Startup) futhi ingahlala esifundeni sezaziso. Isithonjana sesifundo sezaziso sibonisa isimo, nemenyu yaso inamathemba Bonisa, Kopisha ikheli, Qala kabusha kanye ne-Phuma.

## Izilungiselelo

![Izilungiselelo](../docs/img/en-settings-dark.png)

| Isigaba | Yini oyisethayo |
|---|---|
| Ikheli lasendaweni | Ikheli lokulalela (`127.0.0.1` = le khompyutha kuphela, kuyanconywa) kanye nephoti (okuzenzekelayo `7676`). |
| Amafolda | Amafolda amaphrojekthi i-AI engawavula; eyokuqala iyeyokuzenzekelayo. **Ukufinyelela ngaphandle kwephrojekthi**: Wonke umshini (okuzenzekelayo), Amafolda akhethiwe, noma Iphrojekthi kuphela. |
| Ukubukeka nolimi | Izilimi ezingu-47 (noma ulimi lwe-Windows), itimu Elikhanyayo, Elimnyama noma Isistimu, nokuthi ijenali inemininingwane kangakanani. |
| Qala | Qalisa isevha nomhubhe uma iwindi livulwa (okuvulekile ngokuzenzekelayo); qalisa ne-Windows; gcina isithonjana esifundeni sezaziso. |
| Ithaneli | Ukulandelana kwemihubhe, isizinda se-ngrok kanye nendlela ye-`ngrok.exe`, ikheli elisihlala njalo le-Cloudflare nethokheni yalo, indlela eyimfihlo. |
| Izibuyekezo | Hlola izibuyekezo, nokuthi ihlole yini ekuqaleni (okuncane kakhulu kanye ngosuku). |
| Buyisela | **Buyisela izilungiselelo ezizenzakalelayo**: ifayela lamanje ligcinwa njenge-`devspace.toml.bak-<date-time>`, futhi indlela eyimfihlo ihlala uma ungacelanga elisha. Isigaba ngasinye sinesixhumanisi saso se-**Buyisela okuzenzakalelayo**. |

Izinguquko zigcinwa nge-**Gcina**. Ezinye zazo (iphoti, umhubhe) zisebenza ngemva kwe-**Qala kabusha**; iwindi liyakutshela.

## Imihubhe nokulandelana kwayo

Uhlelo lwe-AI lusebenza efwini, ngakho ludinga ikheli lomphakathi le-HTTPS elibheka ekhompyutheni yakho. I-DevSpace izama imihubhe ukusuka phezulu kohlu futhi isebenzise yokuqala esebenzayo:

![Ukulandelana kwemihubhe](../docs/img/en-tunnels-dark.png)

| Umhubhe | Ikheli | Okudingekayo |
|---|---|---|
| Ikheli elisihlala njalo le-Cloudflare | Igama lakho lomphathi siqu, alishintshi nanini | Isizinda ku-Cloudflare nethokheni yomhubhe ku-Cloudflare Zero Trust; i-`cloudflared.exe` kwi-`tools`. Ku-Cloudflare, setha isevisi yomhubhe ibe yi-`http://127.0.0.1:7677` (iphoti yasendaweni + 1). |
| **ngrok (kuyanconywa)** | Isizinda sakho sasimahla esimile, alishintshi nanini | I-akhawunti yasimahla ye-ngrok, i-`ngrok.exe` kwi-`tools`, i-authtoken elondolozwe nge-`ngrok config add-authtoken`, nesizinda ku-Izilungiselelo. |
| Umhubhe we-Cloudflare osheshayo | Ngokungahleliwe, omusha ekuqalisweni ngakunye | I-`cloudflared.exe` kwi-`tools`. Akudingeki i-akhawunti. |
| pinggy | Ngokungahleliwe, omusha ekuqalisweni ngakunye | I-`ssh.exe` (ikhona ku-Windows). Akudingeki i-akhawunti; amaseshini amahhala anesikhathi esilinganiselwe. |

Ikheli elizinzile libalulekile: ngelingahleliwe, kufanele unamathisele ikheli elisha kuhlelo lwe-AI ngemva kokuqalisa kabusha ngalunye. Yingakho i-ngrok nesizinda sasimahla esimile inconywa. Susa ukukhetha kumhubhe ukuze uwuhlepheke, sebenzisa izimpandla ukushintsha ukulandelana, noma setha i-`provider = 'off'` ku-`devspace.toml` ukuze i-DevSpace ihlale yasendaweni kuphela.

Umhubhe uma uphuka (ukulala, ukushintsha kwenethiwekhi, umkhawulo womhlinzeki), i-DevSpace iyakubona futhi ibuye ixhume, ishintshele kumhubhe olandelayo uma kudingeka.

## Ukuxhuma i-ChatGPT, i-Claude ne-Gemini

Kopisha i-**Ikheli leseva ye-MCP** kusuka ewindini. Ibukeka kanje: `https://name.ngrok-free.app/mcp/<secret>`. Yengeze kuhlelo lwakho lwe-AI njengesevha ye-MCP ekude. I-DevSpace isebenzisa ukuthutha kwe-Streamable HTTP futhi ayidingi ukungena ngemvume (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → vula i-Developer mode, bese ku-Create → namathisela ikheli → Authentication: none.
- **Claude** (claude.ai noma uhlelo lwedeskithophu): Settings → Connectors → Add custom connector → namathisela ikheli.
- **Gemini**: I-Gemini CLI ixhuma ezidlweni ze-MCP (i-`"httpUrl"` ku-`settings.json` yayo). Uhlelo lwewebhu lwe-Gemini alubanga nezixhumi ezenziwe ngokwezifiso lapho lolu bhalo lubhalwa.

I-DevSpace ihlolwe ne-ChatGPT. I-Claude ne-Gemini zilandela isilinganiso se-MCP esifanayo kodwa azikahlolwa ne-DevSpace.

Amagama emenyu kuzinhlelo ze-AI angahluka kuya ngenguqulo nolimi.

## Yini i-AI engayenza

I-AI ivula enye yamafolda amaphrojekthi akho njengendawo yokusebenzela bese isebenzisa lezi zixhobo:

| Isixhobo | Yenzani |
|---|---|
| `open_workspace`, `open_default_workspace` | Ivula ifolda yephrojekthi (futhi ifunde i-`AGENTS.md` / `CLAUDE.md` yayo). |
| `read`, `write`, `edit` | Ifunda amafayela, iwabhale, ishintshe izingxenye zawo. |
| `mkdir`, `move`, `ls` | Idala amafolda, ihambise noma ishintshe igama, ibhale uhlu. |
| `grep`, `glob` | Isesha okuqukethwe namagama amafayela. |
| `bash`, `bash_jobs` | Iqalisa imiyalo (okuzenzekelayo i-PowerShell; i-cmd, i-pwsh noma i-bash uma ukhetha), nemiyalo emide ngemuva, ongayima kusuka ewindini. |

## Ukuphepha

- **Indlela eyimfihlo.** Ikheli lomphakathi liphela nge-`/mcp/<secret>`. Izicelo ezidlula kumhubhe ngaphandle kwalo zithola i-`404`. Lokhu kugcina izihlobo ezingaziwa ezithola ikheli lomhubhe ngaphandle. Phatha ikheli eliphelele njengephasiwedi. Uma livuza, chofoza i-**Dala entsha** ku-Izilungiselelo bese unamathisela ikheli elisha kuhlelo lwe-AI.
- **Ukufinyelela kudiski yonke kuyinto ezenzekelayo.** Ngo-"Wonke umshini", i-AI ingafunda futhi ibhale noma iyiphi ifolda kuma-drive akho, hhayi iphrojekthi evuliwe kuphela. Izitolo zezitifiketi (amakhiyi e-SSH, amaphasiwedi webhrawuza nokuthi kanjalo) nezilungiselelo ze-DevSpace ngokwayo zivimbelwa njalo. Ukuze unciphise ukufinyelela, khetha i-**Amafolda akhethiwe** noma i-**Iphrojekthi kuphela**. Wonke ukufinyelela ngaphandle kwephrojekthi kuyarekhodwa ku-`.devspace-state\outside-access.log`. Lokhu futhi kusho ukuthi i-AI ingashintsha izinhlelo ezaqalwa yi-DevSpace (isibonelo `tools\ngrok.exe`) futhi isebenzise imiyalo ngamalungelo akho omsebenzisi, ngakho yisebenzise kuphela ngezinhlelo ze-AI nezingxoxo oziethembayo.
- **Ukuhamba kwemihubhe kunephoti yayo.** Imihubhe ithumela kwiphoti eyehlukile ku-`127.0.0.1` (iphoti yasendaweni + 1, `7677` okuzenzekelayo). Konke okufika lapho kuthathwa njengokusuka ku-inthanethi futhi kudinga indlela eyimfihlo, nanoma yimaphi amahedha alo. Iphoti yasendaweni iphendula kuphela izinhlelo zalo mshini; izicelo ezivela ezinhlelweni zomhubhe ezinamahedha okudlulisela noma ahedha ka-`Host` aphindwayo ziyanqatshelwa noma zithathwe njengezikude. Le phothi ayikaze ishintshe yodwa: uma isetshenziwe, i-DevSpace ayiqali futhi ibhala igama lohlelo olusebenzisa lona. Iwindi nekhonsoli kukhombisa iphothi yesingxobo.
- **Izimfihlo zeDevSpace zivinjiwe.** I-`devspace.toml` nakho konke okuyikhopi yayo (isibonelo `devspace.toml.bak-...`), ifolda ye-`.devspace-state` kanye ne-`cloudflare-tunnel.json` azikwazi ukufundwa noma ukushintshwa ngezixhobo zamafayela, kunoma iyiphi ifolda nanoma yimuphi imodi yokufinyelela.
- **Ukuvala indlela eyimfihlo** uma kukhona umhubhe osethiwe kudinga ukuqinisekiswa, futhi iwindi libonisa isexwayiso esibomvu isikhathi eside silele.
- **Imiyalo isebenza njengawe.** Isixhobo se-`bash` siqalisa imiyalo ngamalungelo e-akhawunti yakho ye-Windows. Xhuma kuphela izinhlelo ze-AI oziethembayo, futhi ulondoloze ijenali.
- **Kuphela kasendaweni.** Nge-`provider = 'off'`, akukho okungafinyeleleka ngaphandle; isevha ilalela ku-`127.0.0.1`.

## Izibuyekezo

I-**Izilungiselelo → Izibuyekezo → Hlola izibuyekezo** ibheka [izinguqulo ze-GitHub](https://github.com/snakex21/devspace-go/releases) zalolu hlelo lwe-repository. Ngo-"Hlola lapho i-DevSpace iqala (okungenani kanye ngosuku)" evuliwe (okuzenzekelayo), ibheka okuncane kakhulu kanye ngosuku futhi itshela kuphela; akukho okufakwayo ngaphandle kokuchofoza kwakho.

I-**Landa bese ufaka** ilanda i-`devspace-gui.exe`, i-`devspace.exe` kanye ne-`SHA256SUMS` bese ihlola womabili amafayela ngamasumu okuhlola. Uma isamba singahambisani, akukho okushintshayo. Bese i-DevSpace iyavala, ishintshe amafayela ayo, igcine ayangaphambilini njenge-`.old` bese iqalisa kabusha. I-**Yini entsha** ibonisa amanothi okukhishwa. I-**Buyisela inguqulo yangaphambilini** ibuyisela amafayela e-`.old`.

I-`devspace.toml` yakho nefolda ye-`.devspace-state` akuthintwa isibuyekezo. Ku-Linux nasku-macOS akukho sibuyekezo esizenzakalelayo: landa iphakheji entsha kusuka ku-Releases.

## Ukuxazulula izinkinga

| Inkinga | Yenzani |
|---|---|
| "Port 7676 is in use" | Enye inhlelo isebenzisa iphoti. Iwindi liyayitshela igama; khetha enye iphoti ku-Izilungiselelo, noma vala leyo nhlelo. Uma kuyi-DevSpace yesinye, sebenzisa i-Thatha. |
| Umhubhe awuqali | Hlola ijenali (isihlungi se-Uxhumo). Ye-ngrok: ingabe i-`ngrok.exe` isefolda ye-`tools`, i-authtoken ilondoloziwe, isizinda silungile? I-DevSpace bese izama umhubhe olandelayo. |
| Uhlelo lwe-AI alukwazi ukuxhuma | Kopisha ikheli futhi (kufanele liphele ngendlela yakho eyimfihlo), uqinisekise ukuthi isimo sithi "Iyasebenza" nokuthi umhubhe ubonisa "ngrok — iyasebenza". Ngomhubhe ongahleliwe ikheli liyashintsha ekuqalisweni ngakunye. |
| Ikheli lishintshile ngemva kokuqalisa kabusha | Sebenzisa umhubhe ozinzile: i-ngrok nesizinda esimile, noma ikheli elisihlala njalo le-Cloudflare. |
| Izilungiselelo zonakele | Izilungiselelo → Buyisela → Buyisela izilungiselelo ezizenzakalelayo. Ifayela elidala lihlala njenge-`devspace.toml.bak-...`. |
| I-DevSpace iphazame | Iqalisa kabusha yodwa futhi ibonise umbiko omfishane ngesikhathi esilandelayo. Ijenali ephelele isefolda ye-`.devspace-state\logs`. |

## Ukwakha kusuka emthonjeni wekhodi

I-DevSpace 3 ibhalwe nge-[Zig](https://ziglang.org) 0.15.2 futhi ayinanoma yimiphi eminye imincintiswano.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

I-`zig.cmd` iqalisa isihumbisi esiboshwe kusuka ku-`tools\` (bheka [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Ukuhlola kwe-GUI nokumelana kusekhona ku-`tests\`; i-[docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), i-[docs/DESIGN.md](../docs/DESIGN.md) ne-[docs/RESILIENCE.md](../docs/RESILIENCE.md) zichaza umklamo nemiphumela yokuhlola.

Izinguqulo ezingaphambi kwe-3.0 zabhalwa nge-Go. Leyo khodi isemlandweni we-git (i-tag noma i-commit ngaphambi kokushintsha); i-DevSpace 3 ifunda kanye i-`.devspace\config.json` yayo endala bese ibhala i-`devspace.toml` kuyo.

Bheka i-[NOTICE.md](../NOTICE.md) ngezilayisense zezingxenye ezifakiwe.
