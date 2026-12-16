# DevSpace

**Nechte ChatGPT, Claude nebo jinou AI aplikaci pracovat v projektech na vašem vlastním počítači.**

DevSpace je malý lokální MCP server pro Windows (s oknem) a pro Linux a macOS (konzolový program, experimentálně). Vaše AI aplikace se k němu připojí přes veřejný tunel a pak může číst, vyhledávat, upravovat a spouštět kód ve vašich lokálních složkách. Soubory zůstávají na vašem počítači a nic se nenahrává do žádné další služby: DevSpace pouze otevírá tunel a odpovídá na požadavky AI aplikace.

![Okno DevSpace při běhu](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Další jazyky](../README.md)

## Obsah

- [Rychlý start](#rychlý-start)
- [Linux a macOS (experimentálně)](#linux-a-macos-experimentálně)
- [Aktualizace z DevSpace 2.x](#aktualizace-z-devspace-2x)
- [Okno](#okno)
- [Nastavení](#nastavení)
- [Tunely a jejich pořadí](#tunely-a-jejich-pořadí)
- [Připojení ChatGPT, Claude a Gemini](#připojení-chatgpt-claude-a-gemini)
- [Co AI dokáže](#co-ai-dokáže)
- [Zabezpečení](#zabezpečení)
- [Aktualizace](#aktualizace)
- [Řešení potíží](#řešení-potíží)
- [Sestavení ze zdrojového kódu](#sestavení-ze-zdrojového-kódu)

## Rychlý start

1. Stáhněte `devspace-gui.exe` ze stránky [Releases](https://github.com/snakex21/devspace-go/releases) a uložte jej do vlastní složky, například `C:\DevSpace`. `devspace.exe` je stejný server bez okna, určený pro konzoli.
2. Pro stabilní veřejnou adresu si založte bezplatný účet na [ngrok](https://ngrok.com). Umístěte `ngrok.exe` do složky `tools` vedle DevSpace, jednou spusťte `ngrok config add-authtoken <your token>` a zkopírujte si svou bezplatnou statickou doménu (například `name.ngrok-free.app`) z ovládacího panelu ngrok.
3. Dvakrát klikněte na `devspace-gui.exe`. Při prvním spuštění vedle sebe zapíše komentovaný soubor `devspace.toml` a spustí server i tunel.
4. V sekci **Nastavení** přidejte své složky projektů a vložte doménu ngrok, poté klikněte na **Uložit** a **Restartovat**.
5. Klikněte na **Kopírovat** vedle "Adresa MCP serveru" a přidejte tuto adresu do své AI aplikace (viz [Připojení](#připojení-chatgpt-claude-a-gemini)).

Není třeba žádný instalátor ani příkazový řádek. Veškerá nastavení jsou v okně a v souboru `devspace.toml`; oba zůstávají synchronizované.

## Linux a macOS (experimentálně)

Od verze 3.1 má každé vydání také konzolové balíčky: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) a `devspace-macos-x64.tar.gz` (Intel). Je to tentýž server se stejnými nástroji a tunely jako `devspace.exe`, jen bez okna: nastavení je v `devspace.toml`. Tyto balíčky se na GitHubu automaticky sestavují a testují, ale na skutečných počítačích zatím moc používány nebyly, takže prosím hlaste problémy.

1. Stáhněte balíček pro svůj systém a `SHA256SUMS` ze stránky [Releases](https://github.com/snakex21/devspace-go/releases), ověřte je (`sha256sum -c SHA256SUMS --ignore-missing`, na macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) a rozbalte: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` a pokud rozbalovací nástroj ztratil oprávnění, `chmod +x devspace`. Na macOS program není notarizovaný; pokud macOS odmítne jej otevřít, spusťte `xattr -d com.apple.quarantine devspace` (pouze u souboru, jehož kontrolní součet jste ověřili).
3. Spusťte `./devspace`. Při prvním spuštění zapíše okomentovaný `devspace.toml` do `~/.config/devspace/` na Linuxu (`$XDG_CONFIG_HOME/devspace`, je-li nastaveno) nebo do `~/Library/Application Support/DevSpace/` na macOS, se stavem v `.devspace-state` vedle něj, a spustí server a tunel. Pro přenosné nastavení vložte `devspace.toml` vedle programu: pak se použije tato složka. `--config FILE` vybere jiný soubor.
4. Programy tunelu: nainstalujte `ngrok` nebo `cloudflared` (do `PATH`) nebo je umístěte do složky `tools` vedle programu nebo vedle `devspace.toml`; pinggy používá `ssh` (OpenSSH).
5. Upravte `devspace.toml` (složky projektů pod `[workspaces]`, doména ngrok pod `[tunnel.ngrok]`), poté DevSpace zastavte klávesami Ctrl+C a znovu spusťte. Zkopírujte adresu MCP serveru z rámečku v konzoli do své AI aplikace (viz [Připojení](#připojení-chatgpt-claude-a-gemini)).

Čím se liší od Windows:

- Nástroj `bash` spouští váš přihlašovací shell `bash -l` (nebo `sh`, pokud bash není k dispozici); PowerShell 7 (`pwsh`) při `shell = 'powershell'`.
- Plný přístup blokuje také klíčenky a úložiště klíčů (`~/Library/Keychains`, `~/.local/share/keyrings`), profily prohlížečů a vlastní složku nastavení DevSpace. `devspace.toml` a soubory stavu může číst pouze váš účet.
- Když se příkaz zastaví, zastaví se s ním vše, co spustil, kromě programů, které záměrně opouštějí jeho relaci (démoni, `setsid`).
- Žádné automatické aktualizace: stáhněte nový balíček a nahraďte program.
- Spuštění se systémem není zabudováno. Pokud je chcete, použijte na Linuxu uživatelskou službu systemd (`~/.config/systemd/user/devspace.service` s `ExecStart=/path/to/devspace` a `Restart=on-failure`, poté `systemctl --user enable --now devspace`) nebo na macOS LaunchAgent s `KeepAlive`.

## Aktualizace z DevSpace 2.x

**DevSpace 3.0.0 byl pouze pro Windows.** Od verze 3.1 mají Linux a macOS výše popsané konzolové balíčky (experimentálně); na těchto systémech můžete dál používat DevSpace 2.x.

1. Zavřete DevSpace 2.x.
2. Umístěte `devspace-gui.exe` (a `devspace.exe`, pokud používáte konzoli) do složky vaší staré verze DevSpace, nebo do nové složky, a dvakrát klikněte na `devspace-gui.exe`.
3. **Vložte novou adresu do své AI aplikace.** DevSpace 2.x neměl tajnou cestu, takže adresa ve vaší AI aplikaci končí na `/mcp` a přes tunel již nebude fungovat. Zkopírujte nový **Adresa MCP serveru** z okna (končí na `/mcp/<secret>`) a nahraďte starou adresu ve své AI aplikaci: odstraňte starý konektor a přidejte nový s touto adresou.

Vaše nastavení se přenesou: DevSpace 3 při prvním spuštění jednorázově načte starý soubor `.devspace\config.json` (složky, port, režim přístupu, tunel, doménu ngrok) a zapíše `devspace.toml`. Složka `tools` (`ngrok.exe`, `cloudflared.exe`) se používá jako dříve. Pokud používáte trvalou adresu Cloudflare, nasměrujte ji na nový port tunelu (viz [Tunely](#tunely-a-jejich-pořadí)).

## Okno

**Přehled** zobrazuje:

- **Adresa MCP serveru**: veřejnou adresu s tajnou cestou. Je skrytá, dokud neklepnete na **Zobrazit**; **Kopírovat** ji zkopíruje;
- použitý **Tunel** a jeho stav;
- **Místní adresa** (`http://127.0.0.1:7676/mcp`) a soubor s nastavením;
- **Spustit**, **Zastavit** a **Restartovat**, a také **Jak se připojit?**;
- **Protokol**: jeden řádek pro každé volání nástroje, které AI provede (co, kde, výsledek a čas), a dále zprávy o připojení a chyby. Filtrujte jej pomocí Vše / Nástroje / Připojení / Chyby, nebo v něm vyhledávejte.

![Jak se připojit](../docs/img/en-help.png)

Pokud už na stejném portu běží jiný DevSpace (například konzolová verze), okno to oznámí a nabídne **Převzít** nebo **Jen zobrazit**.

DevSpace se může spouštět spolu s Windows (zástupce ve vaší složce Startup) a může zůstat v oblasti oznámení. Ikona v oznamovací oblasti ukazuje stav a její nabídka obsahuje Zobrazit, Kopírovat adresu, Restartovat a Ukončit.

## Nastavení

![Nastavení](../docs/img/en-settings-dark.png)

| Sekce | Co nastavujete |
|---|---|
| Místní adresa | Adresa naslouchání (`127.0.0.1` = pouze tento počítač, doporučeno) a port (výchozí `7676`). |
| Složky | Složky projektů, které AI smí otevřít; první z nich je výchozí. **Přístup mimo projekt**: Celý počítač (výchozí), Vybrané složky, nebo Pouze projekt. |
| Vzhled a jazyk | 47 jazyků (nebo jazyk Windows), motiv Světlý, Tmavý nebo Podle systému, podrobnost protokolu. |
| Spustit | Spustit server a tunel při otevření okna (výchozí zapnuto); spouštět spolu s Windows; ponechat ikonu v oblasti oznámení. |
| Tunel | Pořadí tunelů, doména ngrok a cesta k `ngrok.exe`, trvalá adresa Cloudflare a její token, tajná cesta. |
| Aktualizace | Zkontrolovat aktualizace a zda kontrolovat při spuštění (nejvýše jednou denně). |
| Obnovit | **Obnovit výchozí nastavení**: aktuální soubor se uchová jako `devspace.toml.bak-<date-time>` a tajná cesta zůstane, pokud si nevyžádáte novou. Každá sekce má také vlastní odkaz **Obnovit výchozí**. |

Změny se ukládají tlačítkem **Uložit**. Některé z nich (port, tunel) se projeví až po **Restartovat**; okno vám to řekne.

## Tunely a jejich pořadí

AI aplikace běží v cloudu, proto potřebuje veřejnou adresu HTTPS, která vede k vašemu počítači. DevSpace zkouší tunely odshora seznamu a použije první, který funguje:

![Pořadí tunelů](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Co potřebuje |
|---|---|---|
| Trvalá adresa Cloudflare | Vaše vlastní hostname, nikdy se nemění | Doména na Cloudflare a token tunelu z Cloudflare Zero Trust; `cloudflared.exe` ve složce `tools`. V Cloudflare nastavte službu tunelu na `http://127.0.0.1:7677` (místní port + 1). |
| **ngrok (doporučeno)** | Vaše bezplatná statická doména, nikdy se nemění | Bezplatný účet ngrok, `ngrok.exe` ve složce `tools`, authtoken uložený příkazem `ngrok config add-authtoken` a doména v **Nastavení**. |
| Rychlý tunel Cloudflare | Náhodná, při každém spuštění nová | `cloudflared.exe` ve složce `tools`. Bez účtu. |
| pinggy | Náhodná, při každém spuštění nová | `ssh.exe` (je součástí Windows). Bez účtu; bezplatné relace jsou časově omezené. |

Stabilní adresa je důležitá: s náhodnou adresou musíte po každém restartu vložit novou adresu do své AI aplikace. Proto je doporučeným řešením ngrok s bezplatnou statickou doménou. Odškrtnutím tunelu jej přeskočíte, šipkami změníte pořadí, nebo nastavením `provider = 'off'` v `devspace.toml` necháte DevSpace pouze lokálně.

Když se tunel přeruší (uspání, změna sítě, limit poskytovatele), DevSpace to zjistí a znovu se připojí, případně přejde na další tunel.

## Připojení ChatGPT, Claude a Gemini

Zkopírujte **Adresa MCP serveru** z okna. Vypadá takto: `https://name.ngrok-free.app/mcp/<secret>`. Přidejte ji do své AI aplikace jako vzdálený server MCP. DevSpace používá přenos Streamable HTTP a nevyžaduje přihlášení (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → zapněte Developer mode, poté Create → vložte adresu → Authentication: none.
- **Claude** (claude.ai nebo desktopová aplikace): Settings → Connectors → Add custom connector → vložte adresu.
- **Gemini**: Gemini CLI se připojuje k serverům MCP (`"httpUrl"` v jeho souboru `settings.json`). Webová aplikace Gemini v době psaní tohoto textu neměla vlastní konektory.

Názvy nabídek v AI aplikacích se mohou lišit podle verze a jazyka.

DevSpace byl testován s ChatGPT. Claude a Gemini se řídí stejným standardem MCP, ale s DevSpace zatím otestovány nebyly.

## Co AI dokáže

AI otevře jednu z vašich složek projektů jako pracovní prostor a poté používá tyto nástroje:

| Nástroj | Co dělá |
|---|---|
| `open_workspace`, `open_default_workspace` | Otevře složku projektu (a načte její `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Čte soubory, zapisuje je a mění jejich části. |
| `mkdir`, `move`, `ls` | Vytváří složky, přesouvá nebo přejmenovává, vypisuje obsah. |
| `grep`, `glob` | Vyhledává v obsahu a názvech souborů. |
| `bash`, `bash_jobs` | Spouští příkazy (výchozí PowerShell; cmd, pwsh nebo bash podle vaší volby), také dlouhé příkazy na pozadí, které lze zastavit z okna. |

## Zabezpečení

- **Tajná cesta.** Veřejná adresa končí na `/mcp/<secret>`. Požadavky přes tunel bez ní dostanou `404`. Udržuje to cizí lidi, kteří najdou adresu vašeho tunelu, stranou. Celou adresu berte jako heslo. Pokud unikne, klikněte v **Nastavení** na **Vygenerovat novou** a vložte novou adresu do své AI aplikace.
- **Plný přístup k disku je výchozí.** Při "Celý počítač" může AI číst a zapisovat v libovolné složce na vašich discích, nejen v otevřeném projektu. Úložiště přihlašovacích údajů (klíče SSH, hesla z prohlížeče a podobně) a vlastní nastavení DevSpace jsou vždy blokována. Pro omezení přístupu zvolte **Vybrané složky** nebo **Pouze projekt**. Každý přístup mimo projekt se zaznamená do `.devspace-state\outside-access.log`. Znamená to také, že AI může změnit programy, které DevSpace spouští (například `tools\ngrok.exe`), a spouštět příkazy s právy vašeho uživatele, proto jej používejte jen s AI aplikacemi a chaty, kterým důvěřujete.
- **Provoz tunelu má vlastní port.** Tunely přesměrovávají na samostatný port na `127.0.0.1` (místní port + 1, výchozí `7677`). Vše, co tam dorazí, se považuje za přicházející z internetu a vyžaduje tajnou cestu bez ohledu na své hlavičky. Místní port odpovídá pouze programům na tomto počítači; požadavky z programů tunelu, s hlavičkami pro přesměrování nebo s opakovanou hlavičkou `Host`, jsou odmítnuty nebo považovány za vzdálené. Tento port se nikdy sám nepřesouvá: pokud je obsazen, DevSpace se nespustí a uvede program, který jej používá. Okno a konzole zobrazují port tunelu.
- **Vlastní tajné údaje DevSpace jsou blokovány.** `devspace.toml` a každá jeho kopie (například `devspace.toml.bak-...`), složka `.devspace-state` a `cloudflare-tunnel.json` nelze číst ani měnit nástroji pro práci se soubory, v žádné složce a v žádném režimu přístupu.
- **Vypnutí tajné cesty** u nastaveného tunelu vyžaduje potvrzení a okno zobrazuje červené varování, dokud zůstane vypnutá.
- **Příkazy běží s vašimi právy.** Nástroj `bash` spouští příkazy s oprávněními vašeho účtu Windows. Připojujte pouze AI aplikace, kterým důvěřujete, a sledujte protokol.
- **Pouze lokálně.** Při `provider = 'off'` není nic dostupné zvenčí; server naslouchá na `127.0.0.1`.

## Aktualizace

**Nastavení → Aktualizace → Zkontrolovat aktualizace** hledá nové verze v [GitHub releases](https://github.com/snakex21/devspace-go/releases) tohoto repozitáře. Při zapnuté volbě "Kontrolovat při spuštění DevSpace (nejvýše jednou denně)" (výchozí) kontroluje nejvýše jednou denně a pouze vás informuje; nic se nenainstaluje bez vašeho kliknutí.

**Stáhnout a nainstalovat** stáhne `devspace-gui.exe`, `devspace.exe` a `SHA256SUMS` a oba soubory ověří proti kontrolním součtům. Pokud některý součet nesouhlasí, nic se nezmění. Poté se DevSpace ukončí, nahradí své soubory, předchozí ponechá jako `.old` a znovu se spustí. **Co je nového** zobrazí poznámky k vydání. **Obnovit předchozí verzi** obnoví soubory `.old`.

Váš soubor `devspace.toml` a složka `.devspace-state` aktualizací nejsou dotčeny. Na Linuxu a macOS není automatická aktualizace: stáhněte nový balíček z Releases.

## Řešení potíží

| Problém | Co udělat |
|---|---|
| "Port 7676 is in use" | Port používá jiný program. Okno jej pojmenuje; vyberte jiný port v **Nastavení**, nebo zavřete ten druhý program. Pokud jde o jiný DevSpace, použijte Převzít. |
| Tunel se nespustí | Zkontrolujte protokol (filtr Připojení). U ngrok: je `ngrok.exe` ve složce `tools`, je uložen authtoken, je doména správná? DevSpace pak zkusí další tunel. |
| AI aplikace se nemůže připojit | Zkopírujte adresu znovu (musí končit vaší tajnou cestou), ověřte, že stav je "Běží", a že tunel ukazuje "ngrok — funguje". U náhodného tunelu se adresa při každém spuštění změní. |
| Adresa se po restartu změnila | Použijte stabilní tunel: ngrok se statickou doménou, nebo trvalou adresu Cloudflare. |
| Nastavení se pokazilo | Nastavení → Obnovit → Obnovit výchozí nastavení. Starý soubor zůstane jako `devspace.toml.bak-...`. |
| DevSpace spadl | Spustí se znovu sám a při dalším spuštění zobrazí krátkou zprávu. Úplný protokol je ve složce `.devspace-state\logs`. |

## Sestavení ze zdrojového kódu

DevSpace 3 je napsán v jazyce [Zig](https://ziglang.org) 0.15.2 a nemá žádné další závislosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` spouští připnutý kompilátor z `tools\` (viz [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testy GUI a odolnosti jsou v `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) a [docs/RESILIENCE.md](../docs/RESILIENCE.md) popisují návrh a výsledky testů.

Verze před 3.0 byly napsány v jazyce Go. Tento kód je v historii gitu (značka nebo commit před přepnutím); DevSpace 3 jednorázově načte starý soubor `.devspace\config.json` a podle něj zapíše `devspace.toml`.

Licence přiložených částí najdete v [NOTICE.md](../NOTICE.md).
