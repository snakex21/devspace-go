# DevSpace

**Vumela i-ChatGPT, i-Claude noma enye i-app ye-AI ukuthi isebenze kumaprojekthi asekhompyutheni yakho ye-Windows.**

I-DevSpace iyiseva encane yasendaweni ye-MCP ye-Windows. I-app yakho ye-AI ixhuma kuyo ngetiyunela elisesidlangalaleni bese ingafunda, isesha, ihlele futhi iqhube ikhodi kumafolda akho asendaweni. Amafayela ahlala ekhompyutheni yakho, futhi akukho okulayishwa kunoma yisiphi esinye isevisi: i-DevSpace ivula kuphela ityuniela iphendule izicelo ze-app ye-AI.

![Iwindi le-DevSpace, liqhuba](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [ezinye izilimi](../README.md)

## Okuqukethwe

- [Ukuqala ngokushesha](#ukuqala-ngokushesha)
- [Iwindi](#iwindi)
- [Izilungiselelo](#izilungiselelo)
- [Amatiyunela nokuhleleka kwawo](#amatiyunela-nokuhleleka-kwawo)
- [Ukuxhuma i-ChatGPT, i-Claude ne-Gemini](#ukuxhuma-i-chatgpt-i-claude-ne-gemini)
- [I-AI ingenza ini](#i-ai-ingenza-ini)
- [Ukuphepha](#ukuphepha)
- [Izibuyekezo](#izibuyekezo)
- [Ukuxazulula izinkinga](#ukuxazulula-izinkinga)
- [Ukwakha kusuka kukhodi yomthombo](#ukwakha-kusuka-kukhodi-yomthombo)

## Ukuqala ngokushesha

1. Landa i-`devspace-gui.exe` ku-[Releases](https://github.com/snakex21/devspace-go/releases) uyibeke efolda yayo, isibonelo `C:\DevSpace`. I-`devspace.exe` iyiseva efanayo ngaphandle kwewindi, yekhonsoli.
2. Ukuze uthole ikheli lesidlangalaleni elizinzile, thola i-akhawunti yasihlahla ye-[ngrok](https://ngrok.com). Beka i-`ngrok.exe` efolda elithi `tools` eduze ne-DevSpace, uqhube `ngrok config add-authtoken <ithokheni lakho>` kanye, bese ukopisha isizinda sakho esimile sasihlahla (isibonelo `name.ngrok-free.app`) kudashibhodi ye-ngrok.
3. Chofoza kabili i-`devspace-gui.exe`. Ekuqaleni kokuqala ibhala ifayela le-`devspace.toml` elinezimvumelwano eduze kwayo, bese iqalisa iseva netiyunela.
4. Ku-**Izilungiselelo**, engeza amafolda omsebenzi wakho bese unamathisela isizinda se-ngrok, bese uchofoza **Gcina** no-**Qala kabusha**.
5. Chofoza **Kopisha** eduze kwe-"Ikheli leseva ye-MCP" bese wengeza leli kheli ku-app yakho ye-AI (bheka [Ukuxhuma](#ukuxhuma-i-chatgpt-i-claude-ne-gemini)).

Akudingeki isifakeli noma umugqa womyalo. Zonke izilungiselelo zisewindini nakufayela le-`devspace.toml`; zombili ziyahambisana njalo.

## Iwindi

I-**Ukubuka konke** iveza:

- i-**Ikheli leseva ye-MCP**: ikheli lesidlangalaleni nendlela efihliwe. Lifihlakele uze uchofoze i-**Bonisa**; i-**Kopisha** iliyakopisha;
- i-**Ithaneli** esetshenziswayo nesimo sayo;
- i-**Ikheli lasendaweni** (`http://127.0.0.1:7676/mcp`) nefayela lezilungiselelo;
- i-**Qala**, i-**Misa** ne-**Qala kabusha**, kanye ne-**Ngixhuma kanjani?**;
- i-**Irekhodi**: umugqa oyedwa kwisicelo ngasinye sethuluzi i-AI elenzayo (yini, kuphi, umphumela nesikhathi), kanye nemiyalezo yokuxhuma namaphutha. Yihlunge nge-Konke / Amathuluzi / Uxhumo / Amaphutha, noma yisese.

![Indlela yokuxhuma](../docs/img/en-help.png)

Uma i-DevSpace yesibili seyisiqhubayo ku-port efanayo (isibonelo inguqulo yekhonsoli), iwindi liyakutshela futhi linikeze i-**Thatha** noma i-**Bona kuphela**.

I-DevSpace ingaqala ne-Windows (isinqamuleli kwifolda yakho ye-Startup) futhi ingahlala endaweni yezaziso. Isithonjana sayo sibonisa isimo, futhi imenyu yaso inezi-Bonisa, Kopisha ikheli, Qala kabusha ne-Phuma.

## Izilungiselelo

![Izilungiselelo](../docs/img/en-settings-dark.png)

| Isigaba | Okusetha |
|---|---|
| Ikheli lasendaweni | Ikheli lokulalela (`127.0.0.1` = le khompyutha kuphela, kuyanconywa) nesikhala (okuzenzekelayo `7676`). |
| Amafolda | Amafolda omsebenzi i-AI engawavula; eyokuqala iyeyokuzenzekelayo. **Ukufinyelela ngaphandle kwephrojekthi**: Wonke umshini (okuzenzekelayo), Amafolda akhethiwe noma Iphrojekthi kuphela. |
| Ukubukeka nolimi | Izilimi ezingama-48 (noma ulimi lwe-Windows), Elikhanyayo, Elimnyama noma Isistimu itimu, ukuthi ilogi ichazeka kangakanani. |
| Qala | Qalisa iseva netiyunela lapho iwindi livulwa (kuvulekile ngokuzenzekelayo); qalisa ne-Windows; gcina isithonjana endaweni yezaziso. |
| Ithaneli | Ukuhleleka kwamatiyunela, isizinda se-ngrok nendlela ye-`ngrok.exe`, ikheli elizinzile le-Cloudflare nethokheni yalo, indlela efihliwe. |
| Izibuyekezo | Hlola izibuyekezo, nokuthi ihlole yini ekuqaleni (kanye ngosuku ngesikhathi esisodwa kuphela). |
| Buyisela | **Buyisela izilungiselelo ezizenzakalelayo**: ifayela lamanjeligcinwa njenge-`devspace.toml.bak-<usuku-isikhathi>`, nendlela efihliwe ihlala uma ungacelanga entsha. Isigaba ngasinye sinesixhumanisi saso se-**Buyisela okuzenzakalelayo**. |

Izinguquko zigcinwa nge-**Gcina**. Ezinye zazo (i-port, itiyunela) zisebenza ngemva kwe-**Qala kabusha**; iwindi liyakutshela.

## Amatiyunela nokuhleleka kwawo

I-app ye-AI isebenza efwini, ngakho idinga ikheli elisesidlangalaleni le-HTTPS elifika kukhompyutha yakho. I-DevSpace izama amatiyunela ukusuka phezulu kuya ezansi kohlu futhi isebenzise okokuqala okusebenzayo:

![Ukuhleleka kwamatiyunela](../docs/img/en-tunnels-dark.png)

| Itiyunela | Ikheli | Okudingekayo |
|---|---|---|
| Ikheli elizinzile le-Cloudflare | Igama lakho lomphathi, kaliguquki | Isizinda ku-Cloudflare nethokheni yetiyunela ku-Cloudflare Zero Trust; i-`cloudflared.exe` ku-`tools`. |
| **ngrok (kuyanconywa)** | Isizinda sakho sasihlahla esingaguquki, kaliguquki | I-akhawunti yasihlahla ye-ngrok, i-`ngrok.exe` ku-`tools`, i-authtoken elondolozwe nge-`ngrok config add-authtoken`, nesizinda ku-**Izilungiselelo**. |
| Itiyunela elisheshayo le-Cloudflare | Ngokungahleliwe, elisha ngalo lonke ukuqala | I-`cloudflared.exe` ku-`tools`. Akudingeki i-akhawunti. |
| pinggy | Ngokungahleliwe, elisha ngalo lonke ukuqala | I-`ssh.exe` (ikhona ku-Windows). Akudingeki i-akhawunti; izikhathi zamahhala zinomkhawulo wesikhathi. |

Ikheli elizinzile libalulekile: ngelingahleliwe kufanele unamathisele ikheli elisha ku-app yakho ye-AI ngemva kwalo lonke ukuqalisa kabusha. Yingakho i-ngrok ene-isizinda sasihlahla esingaguquki iyinketho eyanconywayo. Susa ithikhi kwitiyunela ukuze uliphuthelwe, sebenzisa izimpini ukushintsha ukuhleleka, noma setha i-`provider = 'off'` ku-`devspace.toml` ukuze i-DevSpace ihlale yendawo kuphela.

Lapho itiyunela liwa (ukulala, ukushintsha kwenethiwekhi, umkhawulo womhlinzeki), i-DevSpace iyakuqaphela futhi ixhume futhi, ibheke itiyunela elilandelayo uma kudingeka.

## Ukuxhuma i-ChatGPT, i-Claude ne-Gemini

Kopisha i-**Ikheli leseva ye-MCP** esiwindini. Ibukeka kanje `https://name.ngrok-free.app/mcp/<secret>`. Yengeze ku-app yakho ye-AI njengeseva ye-MCP ekude. I-DevSpace isebenzisa ukuthutha kwe-Streamable HTTP futhi ayidingi ukungena (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → vula i-Developer mode, bese i-Create → namathisela ikheli → Authentication: none.
- **Claude** (claude.ai noma i-app yedeskithophu): Settings → Connectors → Add custom connector → namathisela ikheli.
- **Gemini**: I-Gemini CLI ixhuma kumaseva e-MCP (i-`"httpUrl"` ku-`settings.json` yayo). Ngesikhathi kubhalwa lokhu, i-app yewebhu ye-Gemini yayingenayo amaconnector ngokwezifiso.

I-DevSpace ihlolwe nge-ChatGPT. I-Claude ne-Gemini zilandela isilinganiso esifanayo se-MCP kodwa azikaze zihlolwe ne-DevSpace.

Amagama emenyu ku-app ye-AI angahluka ngokuya ngenguqulo nolimi.

## I-AI ingenza ini

I-AI ivula enye yamafolda akho omsebenzi njengendawo yokusebenza, bese isebenzisa lamathuluzi:

| Ithuluzi | Lenza ini |
|---|---|
| `open_workspace`, `open_default_workspace` | Ivula ifolda yomsebenzi (futhi ifunda i-`AGENTS.md` / `CLAUDE.md` yayo). |
| `read`, `write`, `edit` | Ifunda amafayela, ibhala kuwo, ishintsha izingxenye zawo. |
| `mkdir`, `move`, `ls` | Yakha amafolda, iwahambise noma iwaqamba kabusha, ibhala uhlu. |
| `grep`, `glob` | Isesha okuqukethwe namagama amafayela. |
| `bash`, `bash_jobs` | Iqhuba imiyalo (okuzenzekelayo PowerShell; i-cmd, i-pwsh noma i-bash uma ukhetha), nemide ngemuva, ongayiyeka esiwindini. |

## Ukuphepha

- **Indlela efihliwe.** Ikheli lesidlangalaleni liphela nge-`/mcp/<secret>`. Izicelo ngetiyunela ezingayo lelo cala zithola i-`404`. Lokho kugcina abantu abangaziwa abathola ikheli letiyunela bengangeni. Yiphathe ikheli lonke njengephasiwedi. Uma livuza, chofoza i-**Dala entsha** ku-**Izilungiselelo** bese unamathisela ikheli elisha ku-app ye-AI.
- **Ukufinyelela kudiski lonke kuyinkambiso.** Nge-"Wonke umshini", i-AI ingafunda futhi ibhale noma yiliphi ifolda kuzinkonzo zakho, hhayi iphrojekthi evuliwe kuphela. Izitolo zobuqiniso (izikhiye ze-SSH, amaphasiwedi esiphequluli nokunye) kanye nezilungiselelo ze-DevSpace ngokwayo zivimbelwa njalo. Ukuze unciphise ukufinyelela, khetha i-**Amafolda akhethiwe** noma i-**Iphrojekthi kuphela**. Yonke imisebenzi ngaphandle kwephrojekthi iyarekhodwa ku-`.devspace-state\outside-access.log`.
- **Imiyalo isebenza njengawe.** Ithuluzi le-`bash` liqhuba imiyalo ngamalungelo e-akhawunti yakho ye-Windows. Xhuma kuphela ama-app e-AI ozethembayo, futhi qaphela ilogi.
- **Eyendawo kuphela.** Nge-`provider = 'off'`, akukho okufinyeleleka ngaphandle; iseva ilalela ku-`127.0.0.1`.

## Izibuyekezo

I-**Izilungiselelo → Izibuyekezo → Hlola izibuyekezo** ibheka [izinguqulo ze-GitHub](https://github.com/snakex21/devspace-go/releases) zalesi sitoreji. Nge-"Hlola lapho i-DevSpace iqala (okungenani kanye ngosuku)" evuliwe (okuzenzekelayo), ibheka kanye ngosuku ngesikhathi esisodwa kuphela futhi itshela kuphela; akukho okufakwayo ngaphandle kokuchofoza kwakho.

I-**Landa bese ufaka** ilanda i-`devspace-gui.exe`, i-`devspace.exe` ne-`SHA256SUMS` futhi ihlole womabili amafayela ngezimali zokuhlola. Uma imali ingahambisani, akukho okushintsha. Kungenjalo i-DevSpace iyavala, ishintshe amafayela ayo, igcine amadala njenge-`.old` bese iqala futhi. I-**Yini entsha** iveza amanothi okukhishwa. I-**Buyisela inguqulo yangaphambilini** ibuyisela amafayela e-`.old`.

Ifayela lakho le-`devspace.toml` nefolda le-`.devspace-state` akuthintwa isibuyekezo.

## Ukuxazulula izinkinga

| Inkinga | Okufanele ukwenze |
|---|---|
| "Port 7676 is in use" | Enye inhlelo isebenzisa i-port. Iwindi liyakutshela ukuthi yiyiphi; khetha enye i-port ku-**Izilungiselelo**, noma uvale enye inhlelo. Uma kuyi-DevSpace yesibili, sebenzisa i-Thatha. |
| Itiyunela aliqali | Hlola ilogi (isihlungi se-Uxhumo). Ku-ngrok: ingabe i-`ngrok.exe` ikhona ku-`tools`, ingabe i-authtoken ilondoloziwe, ingabe isizinda silungile? Khona-ke i-DevSpace izama itiyunela elilandelayo. |
| I-app ye-AI ayikwazi ukuxhuma | Kopisha ikheli futhi (kufanele liphele ngendlela yakho efihliwe), uhlole ukuthi isimo sithi "Iyasebenza" nokuthi itiyunela likhombisa "ngrok — iyasebenza". Ngetiyunela elingahleliwe, ikheli liyashintsha ngalo lonke ukuqala. |
| Ikheli lishintshile ngemva kokuqalisa kabusha | Sebenzisa itiyunela elizinzile: i-ngrok enesizinda esingaguquki noma ikheli elizinzile le-Cloudflare. |
| Izilungiselelo ziphazamile | **Izilungiselelo** → **Buyisela** → **Buyisela izilungiselelo ezizenzakalelayo**. Ifayela elidala lizohlala njenge-`devspace.toml.bak-...`. |
| I-DevSpace iphahlazile | Iqala kabusha ngokwayo, futhi ngesikhathi esilandelayo iveza umbiko omfushane. Ilogi egcwele isendaweni ethi `.devspace-state\logs`. |

## Ukwakha kusuka kukhodi yomthombo

I-DevSpace 3 ibhalwe nge-[Zig](https://ziglang.org) 0.15.2 futhi ayinanye imincike.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe ne-devspace.exe
zig.cmd build test                     # izivivinyo zeyunithi
zig.cmd build -Doptimize=ReleaseSafe   # isakhiwo sokukhishwa
```

I-`zig.cmd` iqhuba isihlanganisi esibekiwe kusuka ku-`tools\` (bheka [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Izivivinyo ze-GUI nokuqina zisendaweni ethi `tests\`; i-[docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), i-[docs/DESIGN.md](../docs/DESIGN.md) ne-[docs/RESILIENCE.md](../docs/RESILIENCE.md) zichaza ukwakheka nemiphumela yezivivinyo.

Izinguqulo ezingaphambi kwe-3.0 zabhalwa nge-Go. Leyo khodi itholakala emlandweni we-git (ithegi noma i-commit ngaphambi kokushintsha); i-DevSpace 3 ifunda kanye i-`.devspace\config.json` endala bese ibhala i-`devspace.toml` kuyo.

Bona [NOTICE.md](../NOTICE.md) ngamalayisense ezingxenye ezifakiwe.
