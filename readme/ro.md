# DevSpace

**Lasă ChatGPT, Claude sau o altă aplicație AI să lucreze în proiectele de pe computerul tău.**

DevSpace este un server MCP local, mic, pentru Windows (cu fereastră) și pentru Linux și macOS (program de consolă, experimental). Aplicația ta AI se conectează la el printr-un tunel public și poate apoi să citească, să caute, să editeze și să ruleze cod din folderele tale locale. Fișierele rămân pe computerul tău, iar nimic nu se încarcă într-un serviciu suplimentar: DevSpace doar deschide tunelul și răspunde cererilor aplicației AI.

![Fereastra DevSpace, în funcțiune](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [alte limbi](../README.md)

## Cuprins

- [Pornire rapidă](#pornire-rapidă)
- [Linux și macOS (experimental)](#linux-și-macos-experimental)
- [Actualizarea de la DevSpace 2.x](#actualizarea-de-la-devspace-2x)
- [Fereastra](#fereastra)
- [Setări](#setări)
- [Tunelurile și ordinea lor](#tunelurile-și-ordinea-lor)
- [Conectarea ChatGPT, Claude și Gemini](#conectarea-chatgpt-claude-și-gemini)
- [Ce poate face AI-ul](#ce-poate-face-ai-ul)
- [Securitate](#securitate)
- [Actualizări](#actualizări)
- [Depanare](#depanare)
- [Compilarea din sursă](#compilarea-din-sursă)

## Pornire rapidă

1. Descarcă `devspace-gui.exe` de la [Releases](https://github.com/snakex21/devspace-go/releases) și pune-l într-un folder propriu, de exemplu `C:\DevSpace`. `devspace.exe` este același server, fără fereastră, pentru consolă.
2. Pentru o adresă publică stabilă, creează un cont gratuit la [ngrok](https://ngrok.com). Pune `ngrok.exe` într-un folder `tools` lângă DevSpace, rulează o singură dată `ngrok config add-authtoken <your token>` și copiază domeniul tău static gratuit (de exemplu `name.ngrok-free.app`) din panoul ngrok.
3. Fă dublu clic pe `devspace-gui.exe`. La prima pornire scrie lângă el un fișier `devspace.toml` comentat și pornește serverul și tunelul.
4. În **Setări**, adaugă folderele tale de proiecte și lipește domeniul ngrok, apoi apasă **Salvează** și **Repornește**.
5. Apasă **Copiază** lângă „Adresa serverului MCP” și adaugă acea adresă în aplicația ta AI (vezi [Conectarea](#conectarea-chatgpt-claude-și-gemini)).

Nu este nevoie de program de instalare și nici de linia de comandă. Toate setările se află în fereastră și în `devspace.toml`; ambele rămân sincronizate.

## Linux și macOS (experimental)

Din 3.1, fiecare versiune are și pachete de consolă: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) și `devspace-macos-x64.tar.gz` (Intel). Este același server, cu aceleași unelte și tunele ca `devspace.exe`, doar fără fereastră: setările sunt în `devspace.toml`. Aceste pachete sunt construite și testate automat pe GitHub, dar încă au fost puțin folosite pe calculatoare reale, așa că raportați problemele.

1. Descărcați pachetul pentru sistemul dumneavoastră și `SHA256SUMS` de la [Releases](https://github.com/snakex21/devspace-go/releases), verificați-le (`sha256sum -c SHA256SUMS --ignore-missing`, pe macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) și dezarhivați: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` și, dacă unealta de dezarhivare a pierdut modul, `chmod +x devspace`. Pe macOS programul nu este notarizat; dacă macOS refuză să-l deschidă, rulați `xattr -d com.apple.quarantine devspace` (doar pentru un fișier a cărui sumă ați verificat-o).
3. Rulați `./devspace`. La prima pornire scrie un `devspace.toml` comentat în `~/.config/devspace/` pe Linux (sau `$XDG_CONFIG_HOME/devspace`, dacă este setat) ori în `~/Library/Application Support/DevSpace/` pe macOS, cu starea în `.devspace-state` alături, și pornește serverul și tunelul. Pentru o instalare portabilă, puneți un `devspace.toml` lângă program: atunci se folosește acel folder. `--config FISIER` alege alt fișier.
4. Programe de tunel: instalați `ngrok` sau `cloudflared` (în `PATH`) ori puneți-le într-un folder `tools` lângă program sau lângă `devspace.toml`; pinggy folosește `ssh` (OpenSSH).
5. Editați `devspace.toml` (folderele de proiecte sub `[workspaces]`, domeniul ngrok sub `[tunnel.ngrok]`), apoi opriți DevSpace cu Ctrl+C și porniți-l din nou. Copiați adresa serverului MCP din caseta din consolă în aplicația dumneavoastră AI (vezi [Conectarea](#conectarea-chatgpt-claude-și-gemini)).

Ce este diferit față de Windows:

- Unealta `bash` rulează shell-ul dumneavoastră de autentificare `bash -l` (sau `sh`, dacă nu există bash); PowerShell 7 (`pwsh`) cu `shell = 'powershell'`.
- Accesul complet blochează și lanțurile de chei (`~/Library/Keychains`, `~/.local/share/keyrings`), profilurile de browser și folderul de setări al DevSpace. `devspace.toml` și fișierele de stare pot fi citite doar de dumneavoastră.
- Când o comandă este oprită, se oprește tot ce a pornit, cu excepția programelor care își părăsesc intenționat sesiunea (demoni, `setsid`).
- Fără actualizări automate: descărcați pachetul nou și înlocuiți programul.
- Pornirea odată cu sistemul nu este inclusă. Dacă o doriți, folosiți pe Linux un serviciu de utilizator systemd (`~/.config/systemd/user/devspace.service` cu `ExecStart=/cale/spre/devspace` și `Restart=on-failure`, apoi `systemctl --user enable --now devspace`) sau un LaunchAgent cu `KeepAlive` pe macOS.

## Actualizarea de la DevSpace 2.x

**DevSpace 3.0.0 a fost doar pentru Windows.** Din 3.1, Linux și macOS au pachetele de consolă de mai sus (experimental); acolo puteți continua să folosiți DevSpace 2.x.

1. Închide DevSpace 2.x.
2. Pune `devspace-gui.exe` (și `devspace.exe` dacă folosești consola) în folderul vechiului DevSpace sau într-un folder nou, apoi fă dublu clic pe `devspace-gui.exe`.
3. **Lipește noua adresă în aplicația ta AI.** DevSpace 2.x nu avea cale secretă, deci adresa din aplicația ta AI se termina cu `/mcp` și nu mai funcționează prin tunel. Copiază noul **Adresa serverului MCP** din fereastră (se termină cu `/mcp/<secret>`) și înlocuiește vechea adresă în aplicația ta AI: șterge vechiul conector și adaugă unul nou cu această adresă.

Setările tale se păstrează: la prima pornire DevSpace 3 citește o singură dată vechiul `.devspace\config.json` (foldere, port, mod de acces, tunel, domeniul ngrok) și scrie `devspace.toml`. Folderul `tools` (`ngrok.exe`, `cloudflared.exe`) se folosește ca înainte. Dacă folosești o adresă Cloudflare permanentă, indic-o către noul port al tunelului (vezi [Tunelurile](#tunelurile-și-ordinea-lor)).

## Fereastra

**Prezentare generală** afișează:

- **Adresa serverului MCP**: adresa publică cu calea secretă. Este ascunsă până apeși **Afișează**; **Copiază** o copiază;
- **Tunel** folosit și starea lui;
- **Adresă locală** (`http://127.0.0.1:7676/mcp`) și fișierul de setări;
- **Pornește**, **Oprește** și **Repornește**, precum și **Cum mă conectez?**;
- **Jurnal**: o linie pentru fiecare apel de unealtă făcut de AI (ce, unde, rezultatul și ora), plus mesaje de conexiune și erori. Filtreaz-o cu Toate / Instrumente / Conexiune / Erori sau caut în ea.

![Cum să te conectezi](../docs/img/en-help.png)

Dacă alt DevSpace rulează deja pe același port (de exemplu versiunea din consolă), fereastra te anunță și îți oferă **Preia** sau **Doar vizualizare**.

DevSpace poate porni odată cu Windows (o comandă rapidă în folderul tău Startup) și poate rămâne în zona de notificare. Pictograma din zona de notificare arată starea, iar meniul ei are Arată, Copiază adresa, Repornește și Ieși.

## Setări

![Setări](../docs/img/en-settings-dark.png)

| Secțiune | Ce setezi |
|---|---|
| Adresă locală | Adresa de ascultare (`127.0.0.1` = doar acest computer, recomandat) și portul (implicit `7676`). |
| Foldere | Folderele de proiecte pe care AI-ul le poate deschide; primul este cel implicit. **Acces în afara proiectului**: Întregul calculator (implicit), Foldere listate sau Doar proiectul. |
| Aspect și limbă | 47 de limbi (sau limba Windows), tema Luminos, Întunecat sau Sistem, cât de detaliat este jurnalul. |
| Pornește | Pornește serverul și tunelul când se deschide fereastra (implicit activat); pornire odată cu Windows; păstrează pictograma în zona de notificare. |
| Tunel | Ordinea tunelurilor, domeniul ngrok și calea către `ngrok.exe`, o adresă Cloudflare permanentă și tokenul ei, calea secretă. |
| Actualizări | Caută actualizări și dacă să verifice la pornire (cel mult o dată pe zi). |
| Restabilește | **Restabilește setările implicite**: fișierul curent se păstrează ca `devspace.toml.bak-<date-time>`, iar calea secretă rămâne, dacă nu ceri una nouă. Fiecare secțiune are și propriul link **Restabilește valorile implicite**. |

Modificările se salvează cu **Salvează**. Unele (port, tunel) se aplică după **Repornește**; fereastra te anunță când este cazul.

## Tunelurile și ordinea lor

Aplicația AI rulează în cloud, deci are nevoie de o adresă HTTPS publică care duce la computerul tău. DevSpace încearcă tunelurile de sus în jos și folosește primul care funcționează:

![Ordinea tunelurilor](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Ce are nevoie |
|---|---|---|
| Adresă Cloudflare permanentă | Propriul tău nume de gazdă, nu se schimbă niciodată | Un domeniu pe Cloudflare și un token de tunel din Cloudflare Zero Trust; `cloudflared.exe` în `tools`. În Cloudflare, setează serviciul tunelului la `http://127.0.0.1:7677` (portul local + 1). |
| **ngrok (recomandat)** | Domeniul tău static gratuit, nu se schimbă niciodată | Un cont ngrok gratuit, `ngrok.exe` în `tools`, authtoken salvat cu `ngrok config add-authtoken`, iar domeniul în Setări. |
| Tunel Cloudflare rapid | Aleatoriu, nou la fiecare pornire | `cloudflared.exe` în `tools`. Fără cont. |
| pinggy | Aleatoriu, nou la fiecare pornire | `ssh.exe` (inclus în Windows). Fără cont; sesiunile gratuite au durată limitată. |

O adresă stabilă contează: cu una aleatorie trebuie să lipești noua adresă în aplicația ta AI după fiecare repornire. De aceea ngrok cu un domeniu static gratuit este alegerea recomandată. Debifează un tunel ca să-l sari, folosește săgețile ca să schimbi ordinea sau setează `provider = 'off'` în `devspace.toml` ca DevSpace să rămână doar local.

Când tunelul se întrerupe (somn, schimbare de rețea, limita furnizorului), DevSpace observă și se reconectează, trecând la tunelul următor dacă este nevoie.

## Conectarea ChatGPT, Claude și Gemini

Copiază **Adresa serverului MCP** din fereastră. Arată ca `https://name.ngrok-free.app/mcp/<secret>`. Adaug-o în aplicația ta AI ca server MCP la distanță. DevSpace folosește transportul Streamable HTTP și nu necesită autentificare (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → activează Developer mode, apoi Create → lipește adresa → Authentication: none.
- **Claude** (claude.ai sau aplicația desktop): Settings → Connectors → Add custom connector → lipește adresa.
- **Gemini**: Gemini CLI se conectează la servere MCP (`"httpUrl"` în `settings.json`). Aplicația web Gemini nu avea conectori personalizați când a fost scris acest text.

DevSpace a fost testat cu ChatGPT. Claude și Gemini urmează același standard MCP, dar nu au fost încă testate cu DevSpace.

Denumirile din meniurile aplicațiilor AI pot diferi în funcție de versiune și limbă.

## Ce poate face AI-ul

AI-ul deschide unul dintre folderele tale de proiect ca spațiu de lucru și apoi folosește aceste unelte:

| Unealtă | Ce face |
|---|---|
| `open_workspace`, `open_default_workspace` | Deschide un folder de proiect (și îi citește `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Citește fișiere, le scrie, schimbă părți din ele. |
| `mkdir`, `move`, `ls` | Creează foldere, mută sau redenumește, listează. |
| `grep`, `glob` | Caută în conținut și în nume de fișiere. |
| `bash`, `bash_jobs` | Rulează comenzi (PowerShell implicit; cmd, pwsh sau bash dacă alegi), și pe cele lungi în fundal, pe care le poți opri din fereastră. |

## Securitate

- **Calea secretă.** Adresa publică se termină cu `/mcp/<secret>`. Cererile prin tunel fără ea primesc `404`. Ține afară pe cei străini care găsesc adresa tunelului. Tratează adresa completă ca pe o parolă. Dacă a ajuns în altă parte, apasă **Generează una nouă** în Setări și lipește noua adresă în aplicația ta AI.
- **Acces la tot discul este implicit.** Cu „Întregul calculator”, AI-ul poate citi și scrie în orice folder de pe discurile tale, nu doar în proiectul deschis. Depozitele de credențiale (cheile SSH, parolele din browser și altele asemenea) și setările proprii ale DevSpace sunt întotdeauna blocate. Ca să limitezi accesul, alege **Foldere listate** sau **Doar proiectul**. Fiecare acces în afara proiectului este înregistrat în `.devspace-state\outside-access.log`. Înseamnă și că AI-ul poate modifica programele pe care le pornește DevSpace (de exemplu `tools\ngrok.exe`) și poate rula comenzi cu drepturile dumneavoastră de utilizator, așa că folosiți-l doar cu aplicații și conversații AI în care aveți încredere.
- **Traficul prin tunel are port propriu.** Tunelurile trimit către un port separat de pe `127.0.0.1` (portul local + 1, implicit `7677`). Tot ce ajunge acolo este considerat venit de pe internet și are nevoie de calea secretă, oricare ar fi antetele sale. Portul local răspunde doar programelor de pe acest computer; cererile de la programele de tunel, cu antete de redirecționare sau cu un antet `Host` repetat, sunt refuzate sau tratate ca remote. Acest port nu se mută niciodată singur: dacă este ocupat, DevSpace nu pornește și numește programul care îl folosește. Fereastra și consola afișează portul tunelului.
- **Secretele proprii ale DevSpace sunt blocate.** `devspace.toml` și orice copie a lui (de exemplu `devspace.toml.bak-...`), folderul `.devspace-state` și `cloudflare-tunnel.json` nu pot fi citite sau modificate prin uneltele de fișiere, în niciun folder și în niciun mod de acces.
- **Dezactivarea căii secrete** cu un tunel configurat cere confirmare, iar fereastra afișează un avertisment roșu cât timp rămâne dezactivată.
- **Comenzile rulează cu drepturile tale.** Unealta `bash` rulează comenzi cu drepturile contului tău Windows. Conectează doar aplicații AI în care ai încredere și urmărește jurnalul.
- **Doar local.** Cu `provider = 'off'`, nimic nu este accesibil din exterior; serverul ascultă pe `127.0.0.1`.

## Actualizări

**Setări → Actualizări → Caută actualizări** verifică [versiunile GitHub](https://github.com/snakex21/devspace-go/releases) ale acestui depozit. Cu „Verifică la pornirea DevSpace (cel mult o dată pe zi)” activat (implicit), verifică cel mult o dată pe zi și doar te anunță; nimic nu se instalează fără clicul tău.

**Descarcă și instalează** descarcă `devspace-gui.exe`, `devspace.exe` și `SHA256SUMS` și verifică ambele fișiere după sume. Dacă o sumă nu se potrivește, nimic nu se schimbă. Apoi DevSpace se închide, își înlocuiește fișierele, păstrează pe cele vechi ca `.old` și pornește din nou. **Noutăți** afișează notele versiunii. **Restabilește versiunea anterioară** readuce fișierele `.old`.

Fișierul `devspace.toml` și folderul `.devspace-state` nu sunt atinse de o actualizare. Pe Linux și macOS nu există actualizare automată: descărcați pachetul nou de la Releases.

## Depanare

| Problemă | Ce să faci |
|---|---|
| „Port 7676 is in use” | Alt program folosește portul. Fereastra îl numește; alege alt port în Setări sau închide celălalt program. Dacă este alt DevSpace, folosește Preia. |
| Tunelul nu pornește | Verifică jurnalul (filtrul Conexiune). Pentru ngrok: este `ngrok.exe` în `tools`, este authtoken-ul salvat, este domeniul corect? DevSpace încearcă apoi tunelul următor. |
| Aplicația AI nu se poate conecta | Copiază din nou adresa (trebuie să se termine cu calea ta secretă), verifică dacă starea este „Rulează” și dacă tunelul afișează „ngrok — funcționează”. Cu un tunel aleatoriu, adresa se schimbă la fiecare pornire. |
| Adresa s-a schimbat după o repornire | Folosește un tunel stabil: ngrok cu domeniu static sau o adresă Cloudflare permanentă. |
| Setările s-au stricat | Setări → Restabilește → Restabilește setările implicite. Fișierul vechi rămâne ca `devspace.toml.bak-...`. |
| DevSpace s-a blocat | Pornește din nou singur și afișează un raport scurt data viitoare. Jurnalul complet este în `.devspace-state\logs`. |

## Compilarea din sursă

DevSpace 3 este scris în [Zig](https://ziglang.org) 0.15.2 și nu are alte dependențe.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` rulează compilatorul fixat din `tools\` (vezi [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testele GUI și de reziliență sunt în `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) și [docs/RESILIENCE.md](../docs/RESILIENCE.md) descriu designul și rezultatele testelor.

Versiunile dinainte de 3.0 au fost scrise în Go. Acel cod se află în istoricul git (tag-ul sau commit-ul dinaintea trecerii); DevSpace 3 citește o singură dată vechiul `.devspace\config.json` și scrie `devspace.toml` din el.

Vezi [NOTICE.md](../NOTICE.md) pentru licențele componentelor incluse.
