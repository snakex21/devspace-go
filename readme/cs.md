# DevSpace

**Nechte ChatGPT, Claude nebo jinou AI aplikaci pracovat v projektech na vašem vlastním počítači s Windows.**

DevSpace je malý lokální MCP server pro Windows. Vaše AI aplikace se k němu připojí přes veřejný tunel a pak může číst, vyhledávat, upravovat a spouštět kód ve vašich lokálních složkách. Soubory zůstávají na vašem počítači a nic se nenahrává do žádné další služby: DevSpace pouze otevírá tunel a odpovídá na požadavky AI aplikace.

![Okno DevSpace běžící na pozadí](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [další jazyky](../README.md)

## Obsah

- [Rychlý start](#rychlý-start)
- [Okno](#okno)
- [Nastavení](#nastavení)
- [Tunely a jejich pořadí](#tunely-a-jejich-pořadí)
- [Připojení ChatGPT, Claude a Gemini](#připojení-chatgpt-claude-a-gemini)
- [Co umí AI](#co-umí-ai)
- [Zabezpečení](#zabezpečení)
- [Aktualizace](#aktualizace)
- [Řešení problémů](#řešení-problémů)
- [Sestavení ze zdrojového kódu](#sestavení-ze-zdrojového-kódu)

## Rychlý start

1. Stáhněte `devspace-gui.exe` ze stránky [Releases](https://github.com/snakex21/devspace-go/releases) a uložte ho do vlastní složky, například `C:\DevSpace`. `devspace.exe` je stejný server bez okna, pro konzoli.
2. Pro stabilní veřejnou adresu si založte bezplatný účet na [ngrok](https://ngrok.com). Umístěte `ngrok.exe` do složky `tools` vedle DevSpace, jednou spusťte `ngrok config add-authtoken <váš token>` a zkopírujte si svou bezplatnou statickou doménu (například `name.ngrok-free.app`) z ovládacího panelu ngrok.
3. Dvakrát klikněte na `devspace-gui.exe`. Při prvním spuštění vedle sebe vytvoří okomentovaný soubor `devspace.toml` a spustí server i tunel.
4. Na kartě **Nastavení** přidejte složky svých projektů a vložte doménu ngrok, poté klikněte na **Uložit** a **Restartovat**.
5. Klikněte na **Kopírovat** vedle „Adresa MCP serveru“ a tuto adresu přidejte do své AI aplikace (viz [Připojení](#připojení-chatgpt-claude-a-gemini)).

Není třeba žádný instalátor ani příkazový řádek. Všechna nastavení jsou v okně a v souboru `devspace.toml`; obě místa zůstávají synchronizovaná.

## Okno

**Přehled** zobrazuje:

- **Adresa MCP serveru**: veřejnou adresu se skrytou cestou. Zůstává skrytá, dokud neklikněte na **Zobrazit**; **Kopírovat** ji zkopíruje;
- použitý **Tunel** a jeho stav;
- **Místní adresa** (`http://127.0.0.1:7676/mcp`) a soubor s nastavením;
- **Spustit**, **Zastavit** a **Restartovat**, a také **Jak se připojit?**;
- **Protokol**: jeden řádek pro každé volání nástroje, které AI provede (co, kde, výsledek a čas), a dále zprávy o připojení a chyby. Filtrujte jej pomocí Vše / Nástroje / Připojení / Chyby, nebo v něm vyhledávejte.

![Jak se připojit](../docs/img/en-help.png)

Pokud na stejném portu již běží jiný DevSpace (například konzolová verze), okno to oznámí a nabídne **Převzít** nebo **Jen zobrazit**.

DevSpace se může spouštět spolu s Windows (zástupce ve složce Po spuštění) a může zůstat v oznamovací oblasti. Ikona v oznamovací oblasti zobrazuje stav a její nabídka obsahuje Zobrazit, Kopírovat adresu, Restartovat a Ukončit.

## Nastavení

![Nastavení](../docs/img/en-settings-dark.png)

| Sekce | Co nastavujete |
|---|---|
| Místní adresa | Naslouchací adresa (`127.0.0.1` = pouze tento počítač, doporučeno) a port (výchozí `7676`). |
| Složky | Složky projektů, které AI smí otevřít; první je výchozí. **Přístup mimo projekt**: Celý počítač (výchozí), Vybrané složky nebo Pouze projekt. |
| Vzhled a jazyk | 48 jazyků (nebo jazyk Windows), motiv Světlý, Tmavý nebo Podle systému, podrobnost záznamu. |
| Spustit | Spustit server a tunel při otevření okna (výchozí zapnuto); spouštět spolu s Windows; ponechat ikonu v oznamovací oblasti. |
| Tunel | Pořadí tunelů, doména ngrok a cesta k `ngrok.exe`, trvalá adresa Cloudflare a její token, skrytá cesta. |
| Aktualizace | Zkontrolovat aktualizace a zda kontrolovat při spuštění (nejvýše jednou denně). |
| Obnovit | **Obnovit výchozí nastavení**: aktuální soubor se uloží jako `devspace.toml.bak-<datum-čas>`; skrytá cesta zůstane, pokud si nevyžádáte novou. Každá sekce má také vlastní odkaz **Obnovit výchozí**. |

Změny se ukládají tlačítkem **Uložit**. Některé z nich (port, tunel) se projeví až po **Restartovat**; okno vás na to upozorní.

## Tunely a jejich pořadí

AI aplikace běží v cloudu, potřebuje tedy veřejnou adresu HTTPS, která vede k vašemu počítači. DevSpace zkouší tunely odshora seznamu a použije první, který funguje:

![Pořadí tunelů](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Co potřebuje |
|---|---|---|
| Trvalá adresa Cloudflare | Vlastní název hostitele, nikdy se nemění | Doménu na Cloudflare a token tunelu z Cloudflare Zero Trust; `cloudflared.exe` ve složce `tools`. |
| **ngrok (doporučeno)** | Vaše bezplatná statická doména, nikdy se nemění | Bezplatný účet ngrok, `ngrok.exe` ve složce `tools`, authtoken uložený příkazem `ngrok config add-authtoken` a doména v Nastavení. |
| Rychlý tunel Cloudflare | Náhodná, při každém spuštění nová | `cloudflared.exe` ve složce `tools`. Bez účtu. |
| pinggy | Náhodná, při každém spuštění nová | `ssh.exe` (součást Windows). Bez účtu; bezplatné relace jsou časově omezené. |

Stabilní adresa je důležitá: s náhodnou adresou musíte po každém restartu vložit novou adresu do AI aplikace. Proto je doporučeným řešením ngrok s bezplatnou statickou doménou. Zrušením zaškrtnutí tunel přeskočíte, šipkami změníte pořadí, nebo v `devspace.toml` nastavte `provider = 'off'`, aby DevSpace fungoval pouze lokálně.

Když tunel výpadne (uspání, změna sítě, limit poskytovatele), DevSpace to zjistí a znovu se připojí, případně přejde na další tunel.

## Připojení ChatGPT, Claude a Gemini

Zkopírujte **Adresa MCP serveru** z okna. Vypadá takto: `https://name.ngrok-free.app/mcp/<secret>`. Přidejte ji do své AI aplikace jako vzdálený MCP server. DevSpace používá přenos Streamable HTTP a nevyžaduje přihlášení (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → zapněte Developer mode, pak Create → vložte adresu → Authentication: none.
- **Claude** (claude.ai nebo desktopová aplikace): Settings → Connectors → Add custom connector → vložte adresu.
- **Gemini**: Gemini CLI se připojuje k MCP serverům (`"httpUrl"` v jeho `settings.json`). Webová aplikace Gemini v době psaní nabízela vlastní konektory jen omezeně.

Názvy nabídek v AI aplikacích se mohou lišit podle verze a jazyka.

DevSpace byl testován s ChatGPT. Claude a Gemini používají stejný standard MCP, ale s DevSpace zatím otestovány nebyly.

## Co umí AI

AI otevře jednu z vašich složek projektů jako pracovní prostor a poté používá tyto nástroje:

| Nástroj | Co dělá |
|---|---|
| `open_workspace`, `open_default_workspace` | Otevře složku projektu (a přečte její `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Čte soubory, zapisuje je, mění jejich části. |
| `mkdir`, `move`, `ls` | Vytváří složky, přesouvá nebo přejmenovává, vypisuje obsah. |
| `grep`, `glob` | Vyhledává v obsahu a v názvech souborů. |
| `bash`, `bash_jobs` | Spouští příkazy (výchozí PowerShell; cmd, pwsh nebo bash podle volby), i dlouhé na pozadí, které lze zastavit z okna. |

## Zabezpečení

- **Skrytá cesta.** Veřejná adresa končí na `/mcp/<secret>`. Požadavky přes tunel bez ní dostanou `404`. Odradí to cizí osoby, které by adresu tunelu našly. Celou adresu berte jako heslo. Pokud unikne, klikněte v Nastavení na **Vygenerovat novou** a novou adresu vložte do AI aplikace.
- **Plný přístup k disku je výchozí.** V režimu „Celý počítač“ může AI číst a zapisovat v libovolné složce na vašich discích, ne jen v otevřeném projektu. Úložiště přihlašovacích údajů (klíče SSH, hesla z prohlížeče a podobně) a vlastní nastavení DevSpace jsou vždy blokována. Přístup omezíte volbou **Vybrané složky** nebo **Pouze projekt**. Každý přístup mimo projekt se zaznamená do souboru `.devspace-state\outside-access.log`.
- **Příkazy běží pod vaším účtem.** Nástroj `bash` spouští příkazy s oprávněními vašeho účtu ve Windows. Připojujte pouze AI aplikace, kterým důvěřujete, a sledujte záznam.
- **Pouze lokálně.** Při `provider = 'off'` nelze nic zvenku dosáhnout; server naslouchá na `127.0.0.1`.

## Aktualizace

**Nastavení → Aktualizace → Zkontrolovat aktualizace** kontroluje [vydání na GitHubu](https://github.com/snakex21/devspace-go/releases) tohoto repozitáře. Při zapnutém „Kontrolovat při spuštění DevSpace (nejvýše jednou denně)“ (výchozí) kontroluje nejvýše jednou denně a pouze vás informuje; bez vašeho kliknutí se nic nainstaluje.

**Stáhnout a nainstalovat** stáhne `devspace-gui.exe`, `devspace.exe` a `SHA256SUMS` a ověří oba soubory podle kontrolních součtů. Pokud součet nesouhlasí, nic se nezmění. Jinak se DevSpace ukončí, nahradí své soubory, předchozí ponechá jako `.old` a znovu se spustí. **Co je nového** zobrazí poznámky k vydání. **Obnovit předchozí verzi** obnoví soubory `.old`.

Váš soubor `devspace.toml` ani složka `.devspace-state` aktualizací nejsou dotčeny.

## Řešení problémů

| Problém | Co dělat |
|---|---|
| „Port 7676 is in use“ | Port používá jiný program. Okno jej uvede; zvolte jiný port v Nastavení, nebo druhý program zavřete. Pokud jde o jiný DevSpace, použijte Převzít. |
| Tunel se nespustí | Zkontrolujte záznam (filtr Připojení). U ngrok: je `ngrok.exe` ve složce `tools`, je uložen authtoken, je doména správná? DevSpace pak zkusí další tunel. |
| AI aplikace se nemůže připojit | Zkopírujte adresu znovu (musí končit vaší skrytou cestou), ověřte, že stav je „Běží“ a tunel zobrazuje „ngrok — funguje“. U náhodného tunelu se adresa při každém spuštění změní. |
| Adresa se po restartu změnila | Použijte stabilní tunel: ngrok se statickou doménou nebo trvalou adresu Cloudflare. |
| Nastavení se rozbilo | Nastavení → Obnovit → Obnovit výchozí nastavení. Starý soubor zůstane jako `devspace.toml.bak-...`. |
| DevSpace spadl | Sám se znovu spustí a při dalším spuštění zobrazí krátkou zprávu. Úplný záznam je ve složce `.devspace-state\logs`. |

## Sestavení ze zdrojového kódu

DevSpace 3 je napsán v jazyce [Zig](https://ziglang.org) 0.15.2 a nemá žádné další závislosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` spouští připnutý kompilátor z `tools\` (viz [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testy grafického rozhraní a odolnosti jsou v `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) a [docs/RESILIENCE.md](../docs/RESILIENCE.md) popisují návrh a výsledky testů.

Verze před 3.0 byly napsány v jazyce Go. Tento kód je v historii gitu (tag nebo commit před přechodem); DevSpace 3 jednou přečte starý soubor `.devspace\config.json` a podle něj vytvoří `devspace.toml`.

Licence přibalených částí najdete v souboru [NOTICE.md](../NOTICE.md).
