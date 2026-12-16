# DevSpace

**Nechajte ChatGPT, Claude alebo inú AI aplikáciu pracovať v projektoch na vašom počítači so systémom Windows.**

DevSpace je malý lokálny server MCP pre Windows. Vaša AI aplikácia sa k nemu pripojí cez verejný tunel a potom môže čítať, vyhľadávať, upravovať a spúšťať kód vo vašich lokálnych priečinkoch. Súbory zostávajú na vašom počítači a nič sa nenahráva do žiadnej ďalšej služby: DevSpace len otvára tunel a odpovedá na požiadavky AI aplikácie.

![Okno DevSpace, spustené](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [ďalšie jazyky](../README.md)

## Obsah

- [Rýchly štart](#rýchly-štart)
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

1. Stiahnite `devspace-gui.exe` zo stránky [Releases](https://github.com/snakex21/devspace-go/releases) a uložte ho do vlastného priečinka, napríklad `C:\DevSpace`. `devspace.exe` je ten istý server bez okna, určený pre konzolu.
2. Pre stabilnú verejnú adresu si založte bezplatný účet na [ngrok](https://ngrok.com). Uložte `ngrok.exe` do priečinka `tools` vedľa DevSpace, raz spustite `ngrok config add-authtoken <váš token>` a skopírujte si svoju bezplatnú statickú doménu (napríklad `name.ngrok-free.app`) z ngrok panela.
3. Dvakrát kliknite na `devspace-gui.exe`. Pri prvom spustení vedľa seba zapíše komentovaný súbor `devspace.toml` a spustí server a tunel.
4. V časti **Nastavenia** pridajte priečinky svojich projektov a vložte doménu ngrok, potom kliknite na **Uložiť** a **Reštartovať**.
5. Kliknite na **Kopírovať** vedľa „Adresa servera MCP“ a túto adresu pridajte do svojej AI aplikácie (pozri [Pripojenie](#pripojenie-chatgpt-claude-a-gemini)).

Nie je potrebný inštalátor ani príkazový riadok. Všetky nastavenia sú v okne a v súbore `devspace.toml`; obe sú navzájom synchronizované.

## Okno

**Prehľad** zobrazuje:

- **Adresa servera MCP**: verejnú adresu s tajnou cestou. Je skrytá, kým nekliknete na **Zobraziť**; **Kopírovať** ju skopíruje;
- použitý **Tunel** a jeho stav;
- **Miestna adresa** (`http://127.0.0.1:7676/mcp`) a súbor nastavení;
- **Spustiť**, **Zastaviť** a **Reštartovať**, a tiež **Ako sa pripojiť?**;
- **Denník**: jeden riadok pre každé volanie nástroja, ktoré AI urobí (čo, kde, výsledok a čas), plus správy o pripojení a chyby. Filtrujte ho pomocou Všetko / Nástroje / Pripojenie / Chyby alebo ho vyhľadávajte.

![Ako sa pripojiť](../docs/img/en-help.png)

Ak už na rovnakom porte beží iný DevSpace (napríklad konzolová verzia), okno to oznámi a ponúkne **Prevziať** alebo **Len zobrazenie**.

DevSpace sa môže spúšťať spolu so systémom Windows (skratka v priečinku Startup) a môže byť v oblasti oznámení. Ikona v oblasti oznámení zobrazuje stav a jej ponuka obsahuje Zobraziť, Kopírovať adresu, Reštartovať a Ukončiť.

## Nastavenia

![Nastavenia](../docs/img/en-settings-dark.png)

| Sekcia | Čo nastavujete |
|---|---|
| Miestna adresa | Adresa počúvania (`127.0.0.1` = iba tento počítač, odporúčané) a port (predvolene `7676`). |
| Priečinky | Priečinky projektov, ktoré AI smie otvárať; prvý je predvolený. **Prístup mimo projektu**: Celý počítač (predvolené), Vybrané priečinky alebo Iba projekt. |
| Vzhľad a jazyk | 48 jazykov (alebo jazyk Windows), motív Svetlá, Tmavá alebo Systémová, podrobnosť denníka. |
| Spustiť | Spustenie servera a tunela pri otvorení okna (predvolene zapnuté); spustenie spolu so systémom Windows; ikona zostane v oblasti oznámení. |
| Tunel | Poradie tunelov, doména ngrok a cesta k `ngrok.exe`, trvalá adresa Cloudflare a jej token, tajná cesta. |
| Aktualizácie | Skontrolovať aktualizácie a či sa kontrola robí pri spustení (najviac raz denne). |
| Obnoviť | **Obnoviť predvolené nastavenia**: aktuálny súbor sa uchová ako `devspace.toml.bak-<dátum-čas>` a tajná cesta zostane, pokiaľ nepožiadate o novú. Každá sekcia má aj vlastný odkaz **Obnoviť predvolené**. |

Zmeny sa ukladajú tlačidlom **Uložiť**. Niektoré z nich (port, tunel) sa uplatnia po **Reštartovať**; okno vás na to upozorní.

## Tunely a ich poradie

AI aplikácia beží v cloude, preto potrebuje verejnú HTTPS adresu, ktorá vedie k vášmu počítaču. DevSpace skúša tunely zhora nadol podľa zoznamu a použije prvý, ktorý funguje:

![Poradie tunelov](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Čo potrebuje |
|---|---|---|
| Trvalá adresa Cloudflare | Vaše vlastné meno hostiteľa, nikdy sa nemení | Doména v Cloudflare a token tunela z Cloudflare Zero Trust; `cloudflared.exe` v `tools`. |
| **ngrok (odporúčané)** | Vaša bezplatná statická doména, nikdy sa nemení | Bezplatný účet ngrok, `ngrok.exe` v `tools`, authtoken uložený pomocou `ngrok config add-authtoken` a doména v **Nastavenia**. |
| Rýchly tunel Cloudflare | Náhodná, pri každom spustení nová | `cloudflared.exe` v `tools`. Bez účtu. |
| pinggy | Náhodná, pri každom spustení nová | `ssh.exe` (je súčasťou Windows). Bez účtu; bezplatné relácie majú časový limit. |

Stabilná adresa je dôležitá: s náhodnou musíte po každom reštarte vložiť novú adresu do AI aplikácie. Preto je odporúčaným riešením ngrok s bezplatnou statickou doménou. Zrušením výberu tunel preskočíte, šípkami zmeníte poradie, alebo v `devspace.toml` nastavte `provider = 'off'`, ak má DevSpace fungovať iba lokálne.

Keď sa tunel preruší (spánok, zmena siete, limit poskytovateľa), DevSpace to zistí a znovu sa pripojí, v prípade potreby prepne na ďalší tunel.

## Pripojenie ChatGPT, Claude a Gemini

Skopírujte **Adresa servera MCP** z okna. Vyzerá takto: `https://name.ngrok-free.app/mcp/<secret>`. Pridajte ju do svojej AI aplikácie ako vzdialený server MCP. DevSpace používa prenos Streamable HTTP a nevyžaduje prihlásenie (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → zapnite Developer mode, potom Create → vložte adresu → Authentication: none.
- **Claude** (claude.ai alebo desktopová aplikácia): Settings → Connectors → Add custom connector → vložte adresu.
- **Gemini**: Gemini CLI sa pripája k serverom MCP (`"httpUrl"` v jeho `settings.json`). Webová aplikácia Gemini v čase písania nemala vlastné konektory.

DevSpace bol otestovaný s ChatGPT. Claude a Gemini nasledujú rovnaký štandard MCP, ale s DevSpace ešte netestované.

Názvy ponúk v AI aplikáciách sa môžu líšiť podľa verzie a jazyka.

## Čo dokáže AI

AI otvorí jeden z vašich projektových priečinkov ako pracovný priestor a potom používa tieto nástroje:

| Nástroj | Čo robí |
|---|---|
| `open_workspace`, `open_default_workspace` | Otvorí projektový priečinok (a prečíta jeho `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Číta súbory, zapisuje ich, mení ich časti. |
| `mkdir`, `move`, `ls` | Vytvára priečinky, presúva alebo premenúva, vypisuje obsah. |
| `grep`, `glob` | Vyhľadáva obsah a názvy súborov. |
| `bash`, `bash_jobs` | Spúšťa príkazy (predvolene PowerShell; cmd, pwsh alebo bash podľa voľby), aj dlhé na pozadí, ktoré môžete zastaviť z okna. |

## Bezpečnosť

- **Tajná cesta.** Verejná adresa končí na `/mcp/<secret>`. Požiadavky cez tunel bez nej dostanú `404`. Vďaka tomu cudzí ľudia, ktorí nájdu adresu tunela, nedostanú prístup. S celou adresou zaobchádzajte ako s heslom. Ak unikne, kliknite na **Vygenerovať novú** v **Nastavenia** a vložte novú adresu do AI aplikácie.
- **Prístup k celému disku je predvolený.** Pri „Celý počítač“ môže AI čítať a zapisovať do ľubovoľného priečinka na vašich diskoch, nielen do otvoreného projektu. Úložiská prihlasovacích údajov (SSH kľúče, heslá z prehliadača a podobne) a vlastné nastavenia DevSpace sú vždy zablokované. Ak chcete prístup obmedziť, zvoľte **Vybrané priečinky** alebo **Iba projekt**. Každý prístup mimo projektu sa zaznamená do `.devspace-state\outside-access.log`.
- **Príkazy bežia pod vaším účtom.** Nástroj `bash` spúšťa príkazy s právami vášho účtu Windows. Pripájajte iba AI aplikácie, ktorým dôverujete, a sledujte denník.
- **Iba lokálne.** S `provider = 'off'` nie je nič dostupné zvonku; server počúva na `127.0.0.1`.

## Aktualizácie

**Nastavenia → Aktualizácie → Skontrolovať aktualizácie** kontroluje [vydania na GitHube](https://github.com/snakex21/devspace-go/releases) tohto repozitára. Pri zapnutej možnosti „Kontrolovať pri spustení DevSpace (najviac raz denne)“ (predvolene) kontroluje najviac raz denne a iba vás informuje; nič sa neinštaluje bez vášho kliknutia.

**Stiahnuť a nainštalovať** stiahne `devspace-gui.exe`, `devspace.exe` a `SHA256SUMS` a obe súbory overí podľa súčtov. Ak súčet nesedí, nič sa nezmení. Potom sa DevSpace zavrie, nahradí svoje súbory, predchádzajúce ponechá ako `.old` a znovu sa spustí. **Čo je nové** zobrazí poznámky k vydaniu. **Obnoviť predchádzajúcu verziu** obnoví súbory `.old`.

Váš `devspace.toml` a priečinok `.devspace-state` aktualizácia nemení.

## Riešenie problémov

| Problém | Čo robiť |
|---|---|
| „Port 7676 is in use“ | Port používa iný program. Okno ho uvedie; vyberte iný port v **Nastavenia** alebo zatvorte ten druhý program. Ak ide o iný DevSpace, použite Prevziať. |
| Tunel sa nespustí | Skontrolujte denník (filter Pripojenie). Pri ngrok: je `ngrok.exe` v `tools`, je authtoken uložený, je doména správna? DevSpace potom skúsi ďalší tunel. |
| AI aplikácia sa nemôže pripojiť | Znovu skopírujte adresu (musí končiť tajnou cestou), skontrolujte, či je stav „Beží“ a či tunel ukazuje „ngrok — funguje“. S náhodným tunelom sa adresa pri každom spustení mení. |
| Adresa sa po reštarte zmenila | Použite stabilný tunel: ngrok so statickou doménou alebo trvalú adresu Cloudflare. |
| Nastavenia sa pokazili | **Nastavenia** → **Obnoviť** → **Obnoviť predvolené nastavenia**. Starý súbor zostane ako `devspace.toml.bak-...`. |
| DevSpace spadol | Sám sa znovu spustí a pri ďalšom spustení zobrazí krátku správu. Úplný denník je v `.devspace-state\logs`. |

## Zostavenie zo zdrojového kódu

DevSpace 3 je napísaný v jazyku [Zig](https://ziglang.org) 0.15.2 a nemá žiadne ďalšie závislosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe a devspace.exe
zig.cmd build test                     # jednotkové testy
zig.cmd build -Doptimize=ReleaseSafe   # vydanie
```

`zig.cmd` spúšťa pripnutý kompilátor z `tools\` (pozri [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testy GUI a odolnosti sú v `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) a [docs/RESILIENCE.md](../docs/RESILIENCE.md) popisujú návrh a výsledky testov.

Verzie pred 3.0 boli napísané v Go. Tento kód je v histórii gitu (tag alebo commit pred prechodom); DevSpace 3 raz načíta starý `.devspace\config.json` a z neho zapíše `devspace.toml`.

Licencie zabalených častí nájdete v [NOTICE.md](../NOTICE.md).
