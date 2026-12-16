# DevSpace

**Nechajte ChatGPT, Claude alebo inú AI aplikáciu pracovať s projektmi vo vašom počítači.**

DevSpace je malý lokálny MCP server pre Windows (s oknom) a pre Linux a macOS (konzolový program, experimentálne). Vaša AI aplikácia sa k nemu pripojí cez verejný tunel a potom môže čítať, vyhľadávať, upravovať a spúšťať kód vo vašich lokálnych priečinkoch. Súbory zostávajú vo vašom počítači a nič sa nenahráva do ďalšej služby: DevSpace len otvára tunel a odpovedá na požiadavky AI aplikácie.

![Okno DevSpace, spustené](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [ďalšie jazyky](../README.md)

## Obsah

- [Rýchly štart](#rýchly-štart)
- [Linux a macOS (experimentálne)](#linux-a-macos-experimentálne)
- [Aktualizácia z DevSpace 2.x](#aktualizácia-z-devspace-2x)
- [Okno](#okno)
- [Nastavenia](#nastavenia)
- [Tunely a ich poradie](#tunely-a-ich-poradie)
- [Pripojenie ChatGPT, Claude a Gemini](#pripojenie-chatgpt-claude-a-gemini)
- [Čo dokáže AI](#čo-dokáže-ai)
- [Bezpečnosť](#bezpečnosť)
- [Aktualizácie](#aktualizácie)
- [Riešenie problémov](#riešenie-problémov)
- [Zostavenie zo zdrojového kódu](#zostavenie-zo-zdrojového-kódu)

## Rýchly štart

1. Stiahnite `devspace-gui.exe` zo sekcie [Releases](https://github.com/snakex21/devspace-go/releases) a uložte ho do vlastného priečinka, napríklad `C:\DevSpace`. `devspace.exe` je ten istý server bez okna, určený pre konzolu.
2. Pre stabilnú verejnú adresu si vytvorte bezplatný účet na [ngrok](https://ngrok.com). Uložte `ngrok.exe` do priečinka `tools` vedľa DevSpace, raz spustite `ngrok config add-authtoken <your token>` a skopírujte si svoju bezplatnú statickú doménu (napríklad `name.ngrok-free.app`) z ngrok panela.
3. Dvakrát kliknite na `devspace-gui.exe`. Pri prvom spustení vedľa seba zapíše komentovaný súbor `devspace.toml` a spustí server a tunel.
4. V sekcii **Nastavenia** pridajte priečinky svojich projektov a vložte ngrok doménu, potom kliknite na **Uložiť** a **Reštartovať**.
5. Kliknite na **Kopírovať** vedľa „Adresa servera MCP“ a túto adresu pridajte do svojej AI aplikácie (pozri [Pripojenie](#pripojenie-chatgpt-claude-a-gemini)).

Nie je potrebný žiadny inštalátor ani príkazový riadok. Všetky nastavenia sú v okne a v `devspace.toml`; obe sú vždy synchronizované.

## Linux a macOS (experimentálne)

Od verzie 3.1 má každé vydanie aj konzolové balíky: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) a `devspace-macos-x64.tar.gz` (Intel). Je to ten istý server s rovnakými nástrojmi a tunelmi ako `devspace.exe`, len bez okna: nastavenia sú v `devspace.toml`. Tieto balíky sa automaticky zostavujú a testujú na GitHube, ale na skutočných počítačoch zatiaľ neboli veľmi používané, preto prosím hláste problémy.

1. Stiahnite balík pre svoj systém a `SHA256SUMS` zo sekcie [Releases](https://github.com/snakex21/devspace-go/releases), skontrolujte ich (`sha256sum -c SHA256SUMS --ignore-missing`, na macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) a rozbaľte: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` a ak rozbaľovací nástroj stratil práva, `chmod +x devspace`. Na macOS program nie je notarizovaný; ak macOS odmietne jeho otvorenie, spustite `xattr -d com.apple.quarantine devspace` (len pre súbor, ktorého kontrolný súčet ste overili).
3. Spustite `./devspace`. Pri prvom spustení zapíše komentovaný `devspace.toml` do `~/.config/devspace/` v Linuxe (alebo `$XDG_CONFIG_HOME/devspace`, ak je nastavené) či do `~/Library/Application Support/DevSpace/` na macOS, so stavom v priečinku `.devspace-state` vedľa neho, a spustí server a tunel. Pre prenosné nastavenie dajte `devspace.toml` vedľa programu: použije sa potom tento priečinok. `--config SÚBOR` vyberie iný súbor.
4. Programy tunelov: nainštalujte `ngrok` alebo `cloudflared` (v `PATH`) alebo ich uložte do priečinka `tools` vedľa programu či vedľa `devspace.toml`; pinggy používa `ssh` (OpenSSH).
5. Upravte `devspace.toml` (priečinky projektov pod `[workspaces]`, doména ngrok pod `[tunnel.ngrok]`), potom DevSpace zastavte klávesmi Ctrl+C a spustite znova. Adresu MCP servera skopírujte z rámčeka v konzole do svojej AI aplikácie (pozri [Pripojenie](#pripojenie-chatgpt-claude-a-gemini)).

Čím sa líši od Windowsu:

- Nástroj `bash` spúšťa váš prihlasovací shell `bash -l` (alebo `sh`, ak bash nie je); PowerShell 7 (`pwsh`) pri `shell = 'powershell'`.
- Plný prístup blokuje aj kľúčenky (`~/Library/Keychains`, `~/.local/share/keyrings`), profily prehliadačov a priečinok nastavení samotného DevSpace. `devspace.toml` a stavové súbory môžete čítať iba vy.
- Keď sa príkaz zastaví, zastaví sa aj všetko, čo spustil, okrem programov, ktoré zámerne opúšťajú jeho reláciu (démoni, `setsid`).
- Žiadne automatické aktualizácie: stiahnite nový balík a nahraďte program.
- Spúšťanie spolu so systémom nie je zabudované. Ak ho chcete, v Linuxe použite používateľskú službu systemd (`~/.config/systemd/user/devspace.service` s `ExecStart=/cesta/k/devspace` a `Restart=on-failure`, potom `systemctl --user enable --now devspace`), na macOS LaunchAgent s `KeepAlive`.

## Aktualizácia z DevSpace 2.x

**DevSpace 3.0.0 bol len pre Windows.** Od verzie 3.1 majú Linux a macOS vyššie uvedené konzolové balíky (experimentálne); tam môžete naďalej používať DevSpace 2.x.

1. Zatvorte DevSpace 2.x.
2. Uložte `devspace-gui.exe` (a `devspace.exe`, ak používate konzolu) do priečinka starého DevSpace alebo do nového priečinka a dvakrát kliknite na `devspace-gui.exe`.
3. **Vložte novú adresu do svojej AI aplikácie.** DevSpace 2.x nemal tajnú cestu, takže adresa v AI aplikácii končí na `/mcp` a cez tunel už nebude fungovať. Skopírujte nový **Adresa servera MCP** z okna (končí na `/mcp/<secret>`) a nahraďte starú adresu v AI aplikácii: odstráňte starý konektor a pridajte nový s touto adresou.

Vaše nastavenia sa prenesú: pri prvom spustení DevSpace 3 raz načíta starý `.devspace\config.json` (priečinky, port, režim prístupu, tunel, ngrok doménu) a zapíše `devspace.toml`. Priečinok `tools` (`ngrok.exe`, `cloudflared.exe`) sa používa ako predtým. Ak používate trvalú adresu Cloudflare, nasmerujte ju na nový port tunela (pozri [Tunely](#tunely-a-ich-poradie)).

## Okno

**Prehľad** zobrazuje:

- **Adresa servera MCP**: verejnú adresu s tajnou cestou. Je skrytá, kým nekliknete na **Zobraziť**; **Kopírovať** ju skopíruje;
- použitý **Tunel** a jeho stav;
- **Miestna adresa** (`http://127.0.0.1:7676/mcp`) a súbor nastavení;
- **Spustiť**, **Zastaviť** a **Reštartovať**, a tiež **Ako sa pripojiť?**;
- **Denník**: jeden riadok pre každé volanie nástroja, ktoré AI urobí (čo, kde, výsledok a čas), plus správy o pripojení a chyby. Filtrujte ho pomocou Všetko / Nástroje / Pripojenie / Chyby, alebo v ňom vyhľadávajte.

![Ako sa pripojiť](../docs/img/en-help.png)

Ak už na rovnakom porte beží iný DevSpace (napríklad konzolová verzia), okno to oznámi a ponúkne **Prevziať** alebo **Len zobrazenie**.

DevSpace sa môže spúšťať spolu so systémom Windows (odkaz v priečinku Po spustení) a môže sídliť v oblasti oznámení. Ikona v oblasti oznámení zobrazuje stav a jej ponuka obsahuje Zobraziť, Kopírovať adresu, Reštartovať a Ukončiť.

## Nastavenia

![Nastavenia](../docs/img/en-settings-dark.png)

| Sekcia | Čo nastavujete |
|---|---|
| Miestna adresa | Adresa počúvania (`127.0.0.1` = iba tento počítač, odporúčané) a port (predvolene `7676`). |
| Priečinky | Priečinky projektov, ktoré môže AI otvárať; prvý je predvolený. **Prístup mimo projektu**: Celý počítač (predvolené), Vybrané priečinky alebo Iba projekt. |
| Vzhľad a jazyk | 47 jazykov (alebo jazyk Windows), motív Svetlá, Tmavá alebo Systémová, podrobnosť denníka. |
| Spustiť | Spúšťať server a tunel pri otvorení okna (predvolene zapnuté); spúšťať so systémom Windows; ponechať ikonu v oblasti oznámení. |
| Tunel | Poradie tunelov, ngrok doména a cesta k `ngrok.exe`, trvalá adresa Cloudflare a jej token, tajná cesta. |
| Aktualizácie | Skontrolovať aktualizácie a či kontrolovať pri spustení (najviac raz denne). |
| Obnoviť | **Obnoviť predvolené nastavenia**: aktuálny súbor sa uchová ako `devspace.toml.bak-<date-time>` a tajná cesta zostane, pokiaľ nepožiadate o novú. Každá sekcia má aj vlastný odkaz **Obnoviť predvolené**. |

Zmeny sa ukladajú tlačidlom **Uložiť**. Niektoré z nich (port, tunel) sa uplatnia po **Reštartovať**; okno vás na to upozorní.

## Tunely a ich poradie

AI aplikácia beží v cloude, preto potrebuje verejnú HTTPS adresu, ktorá vedie k vášmu počítaču. DevSpace skúša tunely zhora nadol a použije prvý, ktorý funguje:

![Poradie tunelov](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Čo potrebuje |
|---|---|---|
| Trvalá adresa Cloudflare | Vlastný názov hostiteľa, nikdy sa nemení | Doména v Cloudflare a token tunela z Cloudflare Zero Trust; `cloudflared.exe` v `tools`. V Cloudflare nastavte službu tunela na `http://127.0.0.1:7677` (lokálny port + 1). |
| **ngrok (odporúčané)** | Vaša bezplatná statická doména, nikdy sa nemení | Bezplatný účet ngrok, `ngrok.exe` v `tools`, authtoken uložený príkazom `ngrok config add-authtoken` a doména v Nastavenia. |
| Rýchly tunel Cloudflare | Náhodná, nová pri každom spustení | `cloudflared.exe` v `tools`. Bez účtu. |
| pinggy | Náhodná, nová pri každom spustení | `ssh.exe` (súčasť Windows). Bez účtu; bezplatné relácie sú časovo obmedzené. |

Stabilná adresa je dôležitá: pri náhodnej musíte po každom reštarte vložiť novú adresu do AI aplikácie. Preto sa odporúča ngrok s bezplatnou statickou doménou. Odškrtnutím tunel preskočíte, šípkami zmeníte poradie alebo nastavte `provider = 'off'` v `devspace.toml`, aby DevSpace fungoval iba lokálne.

Keď tunel spadne (spánok, zmena siete, limit poskytovateľa), DevSpace to zistí a znovu sa pripojí, v prípade potreby prejde na ďalší tunel.

## Pripojenie ChatGPT, Claude a Gemini

Skopírujte **Adresa servera MCP** z okna. Vyzerá takto: `https://name.ngrok-free.app/mcp/<secret>`. Pridajte ju do svojej AI aplikácie ako vzdialený MCP server. DevSpace používa transport Streamable HTTP a nevyžaduje prihlásenie (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → zapnite Developer mode, potom Create → vložte adresu → Authentication: none.
- **Claude** (claude.ai alebo desktopová aplikácia): Settings → Connectors → Add custom connector → vložte adresu.
- **Gemini**: Gemini CLI sa pripája k MCP serverom (`"httpUrl"` v jeho `settings.json`). Webová aplikácia Gemini v čase písania nemala vlastné konektory.

DevSpace bol testovaný s ChatGPT. Claude a Gemini nasledujú rovnaký štandard MCP, ale s DevSpace zatiaľ netestované.

Názvy ponúk v AI aplikáciách sa môžu líšiť podľa verzie a jazyka.

## Čo dokáže AI

AI otvorí jeden z vašich projektových priečinkov ako pracovný priestor a potom používa tieto nástroje:

| Nástroj | Čo robí |
|---|---|
| `open_workspace`, `open_default_workspace` | Otvorí projektový priečinok (a prečíta jeho `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Číta súbory, zapisuje ich, mení ich časti. |
| `mkdir`, `move`, `ls` | Vytvára priečinky, presúva alebo premenúva, vypisuje obsah. |
| `grep`, `glob` | Vyhľadáva v obsahu a v názvoch súborov. |
| `bash`, `bash_jobs` | Spúšťa príkazy (predvolene PowerShell; cmd, pwsh alebo bash podľa vášho výberu), aj dlhé na pozadí, ktoré môžete zastaviť z okna. |

## Bezpečnosť

- **Tajná cesta.** Verejná adresa končí na `/mcp/<secret>`. Požiadavky cez tunel bez nej dostanú `404`. Udržuje cudzincov, ktorí nájdu adresu tunela, mimo. S celou adresou zaobchádzajte ako s heslom. Ak unikne, kliknite na **Vygenerovať novú** v Nastavenia a vložte novú adresu do AI aplikácie.
- **Prístup k celému disku je predvolený.** S režimom „Celý počítač“ môže AI čítať a zapisovať do ľubovoľného priečinka na vašich diskoch, nielen do otvoreného projektu. Úložiská poverení (kľúče SSH, heslá prehliadača a podobne) a nastavenia samotného DevSpace sú vždy zablokované. Ak chcete prístup obmedziť, zvoľte **Vybrané priečinky** alebo **Iba projekt**. Každý prístup mimo projektu sa zaznamená do `.devspace-state\outside-access.log`. To tiež znamená, že AI môže zmeniť programy, ktoré DevSpace spúšťa (napríklad `tools\ngrok.exe`), a spúšťať príkazy s právami vášho používateľa, preto ho používajte len s AI aplikáciami a chatmi, ktorým dôverujete.
- **Premávka tunela má vlastný port.** Tunely presmerúvajú na samostatný port na `127.0.0.1` (lokálny port + 1, predvolene `7677`). Všetko, čo tam príde, sa považuje za prichádzajúce z internetu a vyžaduje tajnú cestu, nech už má akékoľvek hlavičky. Lokálny port odpovedá len programom na tomto počítači; požiadavky od programov tunela s hlavičkami preposielania alebo s opakovanou hlavičkou `Host` sú odmietnuté alebo považované za vzdialené. Tento port sa nikdy nepresunie sám: ak je obsadený, DevSpace sa nespustí a uvedie program, ktorý ho používa. Okno a konzola zobrazujú port tunela.
- **Vlastné tajomstvá DevSpace sú zablokované.** `devspace.toml` a každá jeho kópia (napríklad `devspace.toml.bak-...`), priečinok `.devspace-state` a `cloudflare-tunnel.json` sa nedajú čítať ani meniť súbornými nástrojmi, v žiadnom priečinku a v žiadnom režime prístupu.
- **Vypnutie tajnej cesty** pri nastavenom tuneli si vyžaduje potvrdenie a okno zobrazuje červené upozornenie, kým zostane vypnutá.
- **Príkazy bežia s vašimi právami.** Nástroj `bash` spúšťa príkazy s právami vášho účtu Windows. Pripájajte iba AI aplikácie, ktorým dôverujete, a sledujte denník.
- **Iba lokálne.** S `provider = 'off'` nie je nič dostupné zvonku; server počúva na `127.0.0.1`.

## Aktualizácie

**Nastavenia → Aktualizácie → Skontrolovať aktualizácie** kontroluje [vydania na GitHube](https://github.com/snakex21/devspace-go/releases) tohto repozitára. S zapnutým „Kontrolovať pri spustení DevSpace (najviac raz denne)“ (predvolene) kontroluje najviac raz denne a iba vás informuje; nič sa nenainštaluje bez vášho kliknutia.

**Stiahnuť a nainštalovať** stiahne `devspace-gui.exe`, `devspace.exe` a `SHA256SUMS` a overí oba súbory podľa súčtov. Ak súčet nesedí, nič sa nezmení. Potom sa DevSpace zavrie, nahradí svoje súbory, predchádzajúce uchová ako `.old` a znovu sa spustí. **Čo je nové** zobrazí poznámky k vydaniu. **Obnoviť predchádzajúcu verziu** obnoví súbory `.old`.

Váš `devspace.toml` a priečinok `.devspace-state` aktualizácia nemení. V Linuxe a macOS nie je automatická aktualizácia: stiahnite nový balík z Releases.

## Riešenie problémov

| Problém | Čo robiť |
|---|---|
| „Port 7676 is in use“ | Port používa iný program. Okno ho pomenuje; v Nastavenia vyberte iný port alebo zatvorte ten druhý program. Ak ide o iný DevSpace, použite Prevziať. |
| Tunel sa nespustí | Skontrolujte denník (filter Pripojenie). Pre ngrok: je `ngrok.exe` v `tools`, je authtoken uložený, je doména správna? DevSpace potom skúsi ďalší tunel. |
| AI aplikácia sa nemôže pripojiť | Skopírujte adresu znovu (musí končiť vašou tajnou cestou), skontrolujte, či je stav „Beží“ a či tunel zobrazuje „ngrok — funguje“. Pri náhodnom tuneli sa adresa mení pri každom spustení. |
| Adresa sa po reštarte zmenila | Použite stabilný tunel: ngrok so statickou doménou alebo trvalú adresu Cloudflare. |
| Nastavenia sa pokazili | Nastavenia → Obnoviť → Obnoviť predvolené nastavenia. Starý súbor zostane ako `devspace.toml.bak-...`. |
| DevSpace zlyhal | Spustí sa znovu sám a pri ďalšom spustení zobrazí krátku správu. Úplný denník je v `.devspace-state\logs`. |

## Zostavenie zo zdrojového kódu

DevSpace 3 je napísaný v [Zig](https://ziglang.org) 0.15.2 a nemá žiadne ďalšie závislosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` spúšťa pripnutý kompilátor z `tools\` (pozri [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testy GUI a odolnosti sú v `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) a [docs/RESILIENCE.md](../docs/RESILIENCE.md) popisujú návrh a výsledky testov.

Verzie pred 3.0 boli napísané v Go. Tento kód je v histórii gitu (tag alebo commit pred prechodom); DevSpace 3 raz načíta ich starý `.devspace\config.json` a z neho zapíše `devspace.toml`.

Licencie priložených častí nájdete v [NOTICE.md](../NOTICE.md).
