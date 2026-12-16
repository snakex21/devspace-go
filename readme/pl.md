# DevSpace

**ChatGPT, Claude lub inna aplikacja AI może pracować w projektach na Twoim własnym komputerze.**

DevSpace to mały lokalny serwer MCP dla Windows (z oknem) oraz dla Linuksa i macOS (program konsolowy, eksperymentalnie). Aplikacja AI łączy się z nim przez publiczny tunel i może wtedy czytać, przeszukiwać, edytować i uruchamiać kod w Twoich lokalnych folderach. Pliki zostają na Twoim komputerze i nic nie trafia do dodatkowej usługi: DevSpace tylko otwiera tunel i odpowiada na zapytania aplikacji AI.

![Okno DevSpace w trakcie pracy](../docs/img/pl-overview-dark.png)

[English](../README.md) · [inne języki](../README.md)

## Spis treści

- [Szybki start](#szybki-start)
- [Linux i macOS (eksperymentalnie)](#linux-i-macos-eksperymentalnie)
- [Aktualizacja z DevSpace 2.x](#aktualizacja-z-devspace-2x)
- [Okno](#okno)
- [Ustawienia](#ustawienia)
- [Tunele i ich kolejność](#tunele-i-ich-kolejność)
- [Podłączenie ChatGPT, Claude i Gemini](#podłączenie-chatgpt-claude-i-gemini)
- [Co może AI](#co-może-ai)
- [Bezpieczeństwo](#bezpieczeństwo)
- [Aktualizacje](#aktualizacje)
- [Rozwiązywanie problemów](#rozwiązywanie-problemów)
- [Budowanie ze źródeł](#budowanie-ze-źródeł)

## Szybki start

1. Pobierz `devspace-gui.exe` z [wydań (Releases)](https://github.com/snakex21/devspace-go/releases) i włóż go do osobnego folderu, np. `C:\DevSpace`. `devspace.exe` to ten sam serwer bez okna, do konsoli.
2. Jeśli chcesz stały adres publiczny, załóż darmowe konto [ngrok](https://ngrok.com). Włóż `ngrok.exe` do folderu `tools` obok DevSpace, raz uruchom `ngrok config add-authtoken <twój token>` i skopiuj z panelu ngrok swoją darmową stałą domenę (np. `nazwa.ngrok-free.app`).
3. Kliknij dwukrotnie `devspace-gui.exe`. Przy pierwszym starcie zapisze obok siebie plik `devspace.toml` z komentarzami i uruchomi serwer oraz tunel.
4. W **Ustawieniach** dodaj foldery z projektami i wklej domenę ngrok, potem kliknij **Zapisz** i **Uruchom ponownie**.
5. Kliknij **Kopiuj** przy „Adres serwera MCP” i dodaj ten adres w aplikacji AI (zobacz [Podłączenie](#podłączenie-chatgpt-claude-i-gemini)).

Nie trzeba instalatora ani wiersza poleceń. Wszystkie ustawienia są w oknie i w `devspace.toml`, a oba miejsca są zawsze zgodne.

## Linux i macOS (eksperymentalnie)

Od wersji 3.1 każde wydanie ma też pakiety konsolowe: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) i `devspace-macos-x64.tar.gz` (Intel). To ten sam serwer z tymi samymi narzędziami i tunelami co `devspace.exe`, tylko bez okna: ustawienia są w `devspace.toml`. Pakiety są automatycznie budowane i testowane na GitHubie, ale na prawdziwych komputerach były jeszcze mało używane, więc zgłaszaj problemy.

1. Pobierz pakiet dla swojego systemu i `SHA256SUMS` z [wydań (Releases)](https://github.com/snakex21/devspace-go/releases), sprawdź sumę (`sha256sum -c SHA256SUMS --ignore-missing`, w macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) i rozpakuj: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` i, jeśli program do rozpakowania zgubił uprawnienia, `chmod +x devspace`. W macOS program nie jest notaryzowany; jeśli macOS nie chce go otworzyć, uruchom `xattr -d com.apple.quarantine devspace` (tylko dla pliku, którego sumę sprawdziłeś).
3. Uruchom `./devspace`. Przy pierwszym starcie zapisze plik `devspace.toml` z komentarzami w `~/.config/devspace/` w Linuksie (`$XDG_CONFIG_HOME/devspace`, jeśli ustawione) albo w `~/Library/Application Support/DevSpace/` w macOS, stan w `.devspace-state` obok niego, i uruchomi serwer oraz tunel. Wersja przenośna: połóż `devspace.toml` obok programu, wtedy używany jest ten folder. `--config PLIK` wskazuje inny plik.
4. Programy tunelu: zainstaluj `ngrok` albo `cloudflared` (w `PATH`) albo włóż je do folderu `tools` obok programu lub obok `devspace.toml`; pinggy używa `ssh` (OpenSSH).
5. Popraw `devspace.toml` (foldery projektów w `[workspaces]`, domena ngrok w `[tunnel.ngrok]`), zatrzymaj DevSpace przez Ctrl+C i uruchom ponownie. Skopiuj adres serwera MCP z ramki w konsoli do aplikacji AI (zobacz [Podłączenie](#podłączenie-chatgpt-claude-i-gemini)).

Czym różni się od Windows:

- Narzędzie `bash` uruchamia Twoją powłokę logowania `bash -l` (albo `sh`, jeśli nie ma basha); PowerShell 7 (`pwsh`) przy `shell = 'powershell'`.
- Pełny dostęp blokuje też pęki kluczy (`~/Library/Keychains`, `~/.local/share/keyrings`), profile przeglądarek i folder ustawień DevSpace. `devspace.toml` i pliki stanu może czytać tylko Twoje konto.
- Zatrzymanie polecenia zatrzymuje wszystko, co ono uruchomiło, oprócz programów, które celowo opuszczają jego sesję (demony, `setsid`).
- Brak automatycznych aktualizacji: pobierz nowy pakiet i podmień program.
- Start razem z systemem nie jest wbudowany. Jeśli go chcesz, użyj w Linuksie usługi użytkownika systemd (`~/.config/systemd/user/devspace.service` z `ExecStart=/ścieżka/do/devspace` i `Restart=on-failure`, potem `systemctl --user enable --now devspace`), a w macOS LaunchAgenta z `KeepAlive`.

## Aktualizacja z DevSpace 2.x

**DevSpace 3.0.0 działał tylko w Windows.** Od wersji 3.1 Linux i macOS mają opisane wyżej pakiety konsolowe (eksperymentalnie); możesz też dalej używać tam DevSpace 2.x.

1. Zamknij DevSpace 2.x.
2. Włóż `devspace-gui.exe` (i `devspace.exe`, jeśli używasz konsoli) do folderu starego DevSpace albo do nowego folderu i kliknij dwukrotnie `devspace-gui.exe`.
3. **Wklej nowy adres w aplikacji AI.** DevSpace 2.x nie miał tajnej ścieżki, więc adres w aplikacji AI kończy się na `/mcp` i przez tunel przestanie działać. Skopiuj z okna nowy **Adres serwera MCP** (kończy się na `/mcp/<sekret>`) i zastąp nim stary adres w aplikacji AI: usuń stary konektor i dodaj nowy z tym adresem.

Ustawienia przechodzą same: przy pierwszym starcie DevSpace 3 jednorazowo odczytuje stary `.devspace\config.json` (foldery, port, tryb dostępu, tunel, domena ngrok) i zapisuje `devspace.toml`. Folder `tools` (`ngrok.exe`, `cloudflared.exe`) działa jak dotąd. Jeśli używasz stałego adresu Cloudflare, skieruj go na nowy port tunelu (zobacz [Tunele](#tunele-i-ich-kolejność)).

## Okno

Zakładka **Przegląd** pokazuje:

- **Adres serwera MCP**: publiczny adres z tajną ścieżką. Jest ukryty, dopóki nie klikniesz **Pokaż**; **Kopiuj** kopiuje go do schowka;
- używany **Tunel** i jego stan;
- **Adres lokalny** (`http://127.0.0.1:7676/mcp`) i plik ustawień;
- przyciski **Uruchom**, **Zatrzymaj** i **Uruchom ponownie** oraz link **Jak podłączyć?**;
- **Dziennik**: jedna linia na każde wywołanie narzędzia przez AI (co, gdzie, wynik i czas), a do tego komunikaty o połączeniu i błędy. Można go filtrować (Wszystko / Narzędzia / Połączenie / Błędy) i przeszukiwać.

![Jak podłączyć](../docs/img/pl-help.png)

Jeśli na tym samym porcie działa już inny DevSpace (np. wersja konsolowa), okno to powie i zaproponuje **Przejmij** albo **Tylko podgląd**.

DevSpace może startować razem z Windows (skrót w folderze Autostart) i chować się do zasobnika. Ikona w zasobniku pokazuje stan, a jej menu ma pozycje Pokaż, Kopiuj adres, Uruchom ponownie i Zakończ.

## Ustawienia

![Ustawienia](../docs/img/pl-settings-dark.png)

| Sekcja | Co ustawiasz |
|---|---|
| Adres lokalny | Adres nasłuchiwania (`127.0.0.1` = tylko ten komputer, zalecane) i port (domyślnie `7676`). |
| Foldery | Foldery projektów, które AI może otworzyć; pierwszy jest domyślny. **Dostęp poza projekt**: Cały komputer (domyślnie), Wybrane foldery albo Tylko projekt. |
| Wygląd i język | 47 języków (albo język Windows), motyw Jasny, Ciemny lub Systemowy, szczegółowość dziennika. |
| Start | Uruchamianie serwera i tunelu przy otwarciu okna (domyślnie włączone), start razem z Windows, ikona w zasobniku. |
| Tunel | Kolejność tuneli, domena ngrok i ścieżka do `ngrok.exe`, stały adres Cloudflare i jego token, tajna ścieżka. |
| Aktualizacje | Sprawdzanie aktualizacji i to, czy sprawdzać przy starcie (najwyżej raz dziennie). |
| Przywracanie | **Przywróć domyślne ustawienia**: obecny plik zostaje jako `devspace.toml.bak-<data-godzina>`, a tajna ścieżka się nie zmienia, chyba że zaznaczysz nową. Każda sekcja ma też własny link **Przywróć domyślne**. |

Zmiany zapisuje przycisk **Zapisz**. Część z nich (port, tunel) działa po **Uruchom ponownie**; okno o tym przypomina.

## Tunele i ich kolejność

Aplikacja AI działa w chmurze, więc potrzebuje publicznego adresu HTTPS, który prowadzi do Twojego komputera. DevSpace próbuje tuneli od góry listy i używa pierwszego, który zadziała:

![Kolejność tuneli](../docs/img/pl-tunnels-dark.png)

| Tunel | Adres | Czego potrzebuje |
|---|---|---|
| Stały adres Cloudflare | Własna nazwa hosta, nigdy się nie zmienia | Domena w Cloudflare i token tunelu z Cloudflare Zero Trust; `cloudflared.exe` w `tools`. W Cloudflare ustaw usługę tunelu na `http://127.0.0.1:7677` (port lokalny + 1). |
| **ngrok (zalecany)** | Twoja darmowa stała domena, nigdy się nie zmienia | Darmowe konto ngrok, `ngrok.exe` w `tools`, token zapisany poleceniem `ngrok config add-authtoken` i domena w Ustawieniach. |
| Szybki tunel Cloudflare | Losowy, nowy przy każdym starcie | `cloudflared.exe` w `tools`. Bez konta. |
| pinggy | Losowy, nowy przy każdym starcie | `ssh.exe` (wbudowany w Windows). Bez konta; darmowe sesje mają limit czasu. |

Stały adres jest ważny: przy losowym po każdym ponownym uruchomieniu trzeba wkleić nowy adres w aplikacji AI. Dlatego zalecany jest ngrok z darmową stałą domeną. Odznacz tunel, żeby go pominąć, zmień kolejność strzałkami albo ustaw `provider = 'off'` w `devspace.toml`, jeśli DevSpace ma działać tylko lokalnie.

Gdy tunel się zerwie (uśpienie komputera, zmiana sieci, limit dostawcy), DevSpace to zauważy i połączy się ponownie, w razie potrzeby przez następny tunel z listy.

## Podłączenie ChatGPT, Claude i Gemini

Skopiuj z okna **Adres serwera MCP**. Wygląda tak: `https://nazwa.ngrok-free.app/mcp/<sekret>`. Dodaj go w aplikacji AI jako zdalny serwer MCP. DevSpace używa transportu Streamable HTTP i nie wymaga logowania (OAuth).

- **ChatGPT**: Ustawienia → Aplikacje i konektory → Zaawansowane → włącz tryb dewelopera, potem Utwórz → wklej adres → Uwierzytelnianie: brak.
- **Claude** (claude.ai lub aplikacja desktopowa): Ustawienia → Konektory → Dodaj własny konektor → wklej adres.
- **Gemini**: Gemini CLI łączy się z serwerami MCP (`"httpUrl"` w jego `settings.json`). Aplikacja Gemini w przeglądarce w chwili pisania nie miała własnych konektorów.

DevSpace jest przetestowany z ChatGPT. Claude i Gemini korzystają z tego samego standardu MCP, ale nie były jeszcze testowane z DevSpace.

Nazwy pozycji w menu aplikacji AI mogą się różnić zależnie od wersji i języka.

## Co może AI

AI otwiera jeden z Twoich folderów projektów jako obszar roboczy i używa tych narzędzi:

| Narzędzie | Co robi |
|---|---|
| `open_workspace`, `open_default_workspace` | Otwiera folder projektu (i czyta jego `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Czyta pliki, zapisuje je, zmienia ich fragmenty. |
| `mkdir`, `move`, `ls` | Tworzy foldery, przenosi lub zmienia nazwy, listuje. |
| `grep`, `glob` | Szuka w treści i w nazwach plików. |
| `bash`, `bash_jobs` | Uruchamia polecenia (domyślnie PowerShell; do wyboru cmd, pwsh lub bash), także długie w tle, które można zatrzymać z okna. |

## Bezpieczeństwo

- **Tajna ścieżka.** Publiczny adres kończy się na `/mcp/<sekret>`. Zapytania przez tunel bez niej dostają `404`. Dzięki temu obcy, którzy trafią na adres tunelu, nie wejdą dalej. Traktuj pełny adres jak hasło. Jeśli wycieknie, kliknij **Wygeneruj nową** w Ustawieniach i wklej nowy adres w aplikacji AI.
- **Domyślnie dostęp do całego dysku.** Przy ustawieniu „Cały komputer” AI może czytać i zapisywać każdy folder na Twoich dyskach, nie tylko otwarty projekt. Magazyny danych logowania (klucze SSH, hasła przeglądarek i podobne) oraz ustawienia samego DevSpace są zawsze zablokowane. Aby ograniczyć dostęp, wybierz **Wybrane foldery** albo **Tylko projekt**. Każdy dostęp poza projektem jest zapisywany w `.devspace-state\outside-access.log`. Oznacza to też, że AI może podmienić programy uruchamiane przez DevSpace (np. `tools\ngrok.exe`) i wykonywać polecenia z uprawnieniami Twojego konta, więc używaj go tylko z aplikacjami AI i czatami, którym ufasz.
- **Ruch z tunelu ma własny port.** Tunele przekazują ruch na osobny port na `127.0.0.1` (port lokalny + 1, domyślnie `7677`). Ten port nigdy nie zmienia się sam: jeśli jest zajęty, DevSpace się nie uruchomi i poda program, który go używa. Okno i konsola pokazują port tunelu. Wszystko, co tam trafia, jest traktowane jak ruch z internetu i wymaga tajnej ścieżki, niezależnie od nagłówków. Port lokalny odpowiada tylko programom na tym komputerze; zapytania od programów tunelujących, z nagłówkami przekazywania albo z powtórzonym nagłówkiem `Host` są odrzucane albo traktowane jak zdalne.
- **Sekrety samego DevSpace są zablokowane.** `devspace.toml` i każda jego kopia (np. `devspace.toml.bak-...`), folder `.devspace-state` i `cloudflare-tunnel.json` nie dają się odczytać ani zmienić narzędziami plikowymi, w żadnym folderze i w żadnym trybie dostępu.
- **Wyłączenie tajnej ścieżki** przy ustawionym tunelu wymaga potwierdzenia, a okno pokazuje czerwone ostrzeżenie tak długo, jak jest wyłączona.
- **Polecenia działają na Twoich uprawnieniach.** Narzędzie `bash` uruchamia polecenia z uprawnieniami Twojego konta Windows. Podłączaj tylko aplikacje AI, którym ufasz, i zaglądaj do dziennika.
- **Tylko lokalnie.** Przy `provider = 'off'` nic nie jest dostępne z zewnątrz; serwer nasłuchuje na `127.0.0.1`.

## Aktualizacje

**Ustawienia → Aktualizacje → Sprawdź aktualizacje** zagląda do [wydań na GitHubie](https://github.com/snakex21/devspace-go/releases) tego repozytorium. Gdy włączone jest „Sprawdzaj przy starcie DevSpace (najwyżej raz dziennie)” (domyślnie tak), sprawdza najwyżej raz dziennie i tylko informuje; nic nie instaluje się bez Twojego kliknięcia.

**Pobierz i zainstaluj** pobiera `devspace-gui.exe`, `devspace.exe` i `SHA256SUMS` oraz sprawdza oba pliki z sumami. Jeśli suma się nie zgadza, nic się nie zmienia. Potem DevSpace zamyka się, podmienia swoje pliki, zostawia poprzednie jako `.old` i uruchamia się ponownie. **Co nowego** pokazuje opis wydania. **Przywróć poprzednią wersję** przywraca pliki `.old`.

Aktualizacja nie zmienia `devspace.toml` ani folderu `.devspace-state`. W Linuksie i macOS nie ma automatycznej aktualizacji: pobierz nowy pakiet z wydań.

## Rozwiązywanie problemów

| Problem | Co zrobić |
|---|---|
| „Port 7676 jest zajęty” | Inny program używa portu. Okno podaje jego nazwę; wybierz inny port w Ustawieniach albo zamknij tamten program. Jeśli to inny DevSpace, użyj Przejmij. |
| Tunel nie startuje | Sprawdź dziennik (filtr Połączenie). Dla ngrok: czy `ngrok.exe` jest w `tools`, czy token jest zapisany, czy domena jest poprawna? DevSpace spróbuje wtedy następnego tunelu. |
| Aplikacja AI nie może się połączyć | Skopiuj adres jeszcze raz (musi kończyć się tajną ścieżką), sprawdź, czy stan to „Działa”, a tunel pokazuje „ngrok — działa”. Przy losowym tunelu adres zmienia się przy każdym starcie. |
| Adres zmienił się po ponownym uruchomieniu | Użyj stałego tunelu: ngrok ze stałą domeną albo stały adres Cloudflare. |
| Coś się pomieszało w ustawieniach | Ustawienia → Przywracanie → Przywróć domyślne ustawienia. Stary plik zostaje jako `devspace.toml.bak-...`. |
| DevSpace się wysypał | Uruchomi się sam ponownie, a przy następnym starcie pokaże krótki raport. Pełny dziennik jest w `.devspace-state\logs`. |

## Budowanie ze źródeł

DevSpace 3 jest napisany w [Zig](https://ziglang.org) 0.15.2 i nie ma innych zależności.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe i devspace.exe
zig.cmd build test                     # testy jednostkowe
zig.cmd build -Doptimize=ReleaseSafe   # wersja do wydania
zig build cross -Doptimize=ReleaseSafe # pakiety dla Linuksa i macOS (zig-out/cross/<system>-<procesor>/devspace)
```

`zig.cmd` uruchamia przypięty kompilator z `tools\` (zobacz [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testy okna i odporności są w `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) i [docs/RESILIENCE.md](../docs/RESILIENCE.md) opisują budowę programu i wyniki testów.

Wersje przed 3.0 były napisane w Go. Ten kod jest w historii gita; DevSpace 3 jednorazowo odczytuje stary `.devspace\config.json` i zapisuje na jego podstawie `devspace.toml`.

Licencje dołączonych części: [NOTICE.md](../NOTICE.md).
