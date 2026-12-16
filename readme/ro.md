# DevSpace

**Lăsați ChatGPT, Claude sau altă aplicație AI să lucreze în proiectele de pe propriul computer Windows.**

DevSpace este un server MCP local, mic, pentru Windows. Aplicația dvs. AI se conectează la el printr-un tunel public și poate apoi să citească, să caute, să editeze și să ruleze cod din folderele locale. Fișierele rămân pe computerul dvs., iar nimic nu este încărcat într-un serviciu suplimentar: DevSpace doar deschide tunelul și răspunde cererilor aplicației AI.

![Fereastra DevSpace, în funcțiune](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [alte limbi](../README.md)

## Cuprins

- [Pornire rapidă](#pornire-rapidă)
- [Fereastra](#fereastra)
- [Setări](#setări)
- [Tuneluri și ordinea lor](#tuneluri-și-ordinea-lor)
- [Conectarea ChatGPT, Claude și Gemini](#conectarea-chatgpt-claude-și-gemini)
- [Ce poate face AI-ul](#ce-poate-face-ai-ul)
- [Securitate](#securitate)
- [Actualizări](#actualizări)
- [Depanare](#depanare)
- [Compilarea din sursă](#compilarea-din-sursă)

## Pornire rapidă

1. Descărcați `devspace-gui.exe` de la [Releases](https://github.com/snakex21/devspace-go/releases) și puneți-l într-un folder propriu, de exemplu `C:\DevSpace`. `devspace.exe` este același server, fără fereastră, pentru consolă.
2. Pentru o adresă publică stabilă, creați un cont gratuit la [ngrok](https://ngrok.com). Puneți `ngrok.exe` într-un folder `tools` lângă DevSpace, rulați o singură dată `ngrok config add-authtoken <tokenul dvs.>` și copiați domeniul static gratuit (de exemplu `name.ngrok-free.app`) din panoul ngrok.
3. Faceți dublu clic pe `devspace-gui.exe`. La prima pornire scrie lângă el un fișier `devspace.toml` comentat și pornește serverul și tunelul.
4. În **Setări**, adăugați folderele proiectelor și lipiți domeniul ngrok, apoi faceți clic pe **Salvează** și **Repornește**.
5. Faceți clic pe **Copiază** de lângă "Adresa serverului MCP" și adăugați această adresă în aplicația dvs. AI (vezi [Conectarea](#conectarea-chatgpt-claude-și-gemini)).

Nu este nevoie de program de instalare și nici de linia de comandă. Toate setările se află în fereastră și în `devspace.toml`; ambele rămân sincronizate.

## Fereastra

**Prezentare generală** afișează:

- **Adresa serverului MCP**: adresa publică cu calea secretă. Este ascunsă până faceți clic pe **Afișează**; **Copiază** o copiază;
- **Tunel** folosit și starea lui;
- **Adresă locală** (`http://127.0.0.1:7676/mcp`) și fișierul de setări;
- **Pornește**, **Oprește** și **Repornește**, precum și **Cum mă conectez?**;
- **Jurnal**: câte o linie pentru fiecare apel de unealtă făcut de AI (ce, unde, rezultatul și ora), plus mesajele de conexiune și erorile. Filtrați-l cu Toate / Instrumente / Conexiune / Erori sau căutați în el.

![Cum să vă conectați](../docs/img/en-help.png)

Dacă un alt DevSpace rulează deja pe același port (de exemplu versiunea din consolă), fereastra o spune și oferă **Preia** sau **Doar vizualizare**.

DevSpace poate porni odată cu Windows (o scurtătură în folderul Startup) și poate rămâne în zona de notificare. Pictograma din tavă arată starea, iar meniul ei are Arată, Copiază adresa, Repornește și Ieși.

## Setări

![Setări](../docs/img/en-settings-dark.png)

| Secțiune | Ce setați |
|---|---|
| Adresă locală | Adresa de ascultare (`127.0.0.1` = doar acest computer, recomandat) și portul (implicit `7676`). |
| Foldere | Folderele de proiect pe care AI le poate deschide; primul este cel implicit. **Acces în afara proiectului**: Întregul calculator (implicit), Foldere listate sau Doar proiectul. |
| Aspect și limbă | 48 de limbi (sau limba Windows), tema Luminos, Întunecat sau Sistem, cât de detaliat este jurnalul. |
| Pornește | Pornirea serverului și a tunelului când se deschide fereastra (implicit activat); pornirea odată cu Windows; păstrarea pictogramei în zona de notificare. |
| Tunel | Ordinea tunelurilor, domeniul ngrok și calea către `ngrok.exe`, o adresă Cloudflare permanentă și tokenul ei, calea secretă. |
| Actualizări | Caută actualizări și dacă se verifică la pornire (cel mult o dată pe zi). |
| Restabilește | **Restabilește setările implicite**: fișierul curent se păstrează ca `devspace.toml.bak-<data-ora>`, iar calea secretă rămâne, dacă nu cereți una nouă. Fiecare secțiune are și propriul link **Restabilește valorile implicite**. |

Modificările se salvează cu **Salvează**. Unele dintre ele (port, tunel) se aplică după **Repornește**; fereastra vă anunță când este cazul.

## Tuneluri și ordinea lor

Aplicația AI rulează în cloud, deci are nevoie de o adresă HTTPS publică ce duce până la computerul dvs. DevSpace încearcă tunelurile de sus în jos din listă și folosește primul care funcționează:

![Ordinea tunelurilor](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Ce necesită |
|---|---|---|
| Adresă Cloudflare permanentă | Propriul nume de gazdă, nu se schimbă niciodată | Un domeniu pe Cloudflare și un token de tunel din Cloudflare Zero Trust; `cloudflared.exe` în `tools`. |
| **ngrok (recomandat)** | Domeniul static gratuit, nu se schimbă niciodată | Un cont gratuit ngrok, `ngrok.exe` în `tools`, authtoken-ul salvat cu `ngrok config add-authtoken` și domeniul în **Setări**. |
| Tunel Cloudflare rapid | Aleatoare, nouă la fiecare pornire | `cloudflared.exe` în `tools`. Fără cont. |
| pinggy | Aleatoare, nouă la fiecare pornire | `ssh.exe` (inclus în Windows). Fără cont; sesiunile gratuite au durată limitată. |

O adresă stabilă contează: cu una aleatoare trebuie să lipiți adresa nouă în aplicația AI după fiecare repornire. De aceea ngrok cu domeniu static gratuit este alegerea recomandată. Debifați un tunel ca să-l omiteți, folosiți săgețile pentru a schimba ordinea sau setați `provider = 'off'` în `devspace.toml` ca DevSpace să funcționeze doar local.

Când tunelul cade (repaus, schimbare de rețea, limita furnizorului), DevSpace observă și se reconectează, trecând la tunelul următor dacă este nevoie.

## Conectarea ChatGPT, Claude și Gemini

Copiați **Adresa serverului MCP** din fereastră. Arată ca `https://name.ngrok-free.app/mcp/<secret>`. Adăugați-l în aplicația dvs. AI ca server MCP la distanță. DevSpace folosește transportul Streamable HTTP și nu necesită autentificare (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → activați Developer mode, apoi Create → lipiți adresa → Authentication: none.
- **Claude** (claude.ai sau aplicația desktop): Settings → Connectors → Add custom connector → lipiți adresa.
- **Gemini**: Gemini CLI se conectează la servere MCP (`"httpUrl"` în `settings.json`). Aplicația web Gemini nu avea conectori personalizați la data scrierii.

DevSpace a fost testat cu ChatGPT. Claude și Gemini urmează același standard MCP, dar încă nu au fost testate cu DevSpace.

Denumirile meniurilor din aplicațiile AI pot diferi în funcție de versiune și limbă.

## Ce poate face AI-ul

AI deschide unul dintre folderele de proiect ca spațiu de lucru și apoi folosește aceste unelte:

| Unealtă | Ce face |
|---|---|
| `open_workspace`, `open_default_workspace` | Deschide un folder de proiect (și îi citește `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Citește fișiere, le scrie, modifică părți din ele. |
| `mkdir`, `move`, `ls` | Creează foldere, mută sau redenumește, listează. |
| `grep`, `glob` | Caută în conținut și în numele fișierelor. |
| `bash`, `bash_jobs` | Rulează comenzi (PowerShell implicit; cmd, pwsh sau bash dacă alegeți), inclusiv cele lungi, în fundal, pe care le puteți opri din fereastră. |

## Securitate

- **Calea secretă.** Adresa publică se termină cu `/mcp/<secret>`. Cererile prin tunel fără ea primesc `404`. Asta ține afară străinii care găsesc adresa tunelului. Tratați întreaga adresă ca pe o parolă. Dacă se scurge, faceți clic pe **Generează una nouă** în **Setări** și lipiți noua adresă în aplicația AI.
- **Acces la întregul disc este implicit.** Cu „Întregul calculator”, AI poate citi și scrie în orice folder de pe discurile dvs., nu doar în proiectul deschis. Depozitele de credențiale (cheile SSH, parolele din browser și altele asemenea) și setările proprii ale DevSpace sunt întotdeauna blocate. Pentru a limita accesul, alegeți **Foldere listate** sau **Doar proiectul**. Fiecare acces în afara proiectului este înregistrat în `.devspace-state\outside-access.log`.
- **Comenzile rulează ca dvs.** Unealta `bash` rulează comenzi cu drepturile contului dvs. Windows. Conectați doar aplicații AI în care aveți încredere și urmăriți jurnalul.
- **Doar local.** Cu `provider = 'off'`, nimic nu este accesibil din exterior; serverul ascultă pe `127.0.0.1`.

## Actualizări

**Setări → Actualizări → Caută actualizări** verifică [versiunile publicate pe GitHub](https://github.com/snakex21/devspace-go/releases) ale acestui depozit. Cu „Verifică la pornirea DevSpace (cel mult o dată pe zi)” activat (implicit), verifică cel mult o dată pe zi și doar vă anunță; nimic nu se instalează fără clicul dvs.

**Descarcă și instalează** descarcă `devspace-gui.exe`, `devspace.exe` și `SHA256SUMS` și verifică ambele fișiere după sume. Dacă o sumă nu se potrivește, nimic nu se schimbă. Apoi DevSpace se închide, înlocuiește fișierele, păstrează pe cele vechi ca `.old` și pornește din nou. **Noutăți** afișează notele versiunii. **Restabilește versiunea anterioară** readuce fișierele `.old`.

Fișierul `devspace.toml` și folderul `.devspace-state` nu sunt atinse de o actualizare.

## Depanare

| Problemă | Ce să faceți |
|---|---|
| „Port 7676 is in use” | Alt program folosește portul. Fereastra îl numește; alegeți alt port în **Setări** sau închideți celălalt program. Dacă este alt DevSpace, folosiți Preia. |
| Tunelul nu pornește | Verificați jurnalul (filtrul Conexiune). Pentru ngrok: este `ngrok.exe` în `tools`, este authtoken-ul salvat, este domeniul corect? DevSpace încearcă apoi tunelul următor. |
| Aplicația AI nu se poate conecta | Copiați din nou adresa (trebuie să se termine cu calea secretă), verificați dacă starea este „Rulează” și dacă tunelul arată „ngrok — funcționează”. Cu un tunel aleatoriu, adresa se schimbă la fiecare pornire. |
| Adresa s-a schimbat după o repornire | Folosiți un tunel stabil: ngrok cu domeniu static sau o adresă Cloudflare permanentă. |
| Setările s-au stricat | **Setări** → **Restabilește** → **Restabilește setările implicite**. Fișierul vechi rămâne ca `devspace.toml.bak-...`. |
| DevSpace s-a oprit din cauza unei erori | Pornește din nou singur și afișează un raport scurt data viitoare. Jurnalul complet se află în `.devspace-state\logs`. |

## Compilarea din sursă

DevSpace 3 este scris în [Zig](https://ziglang.org) 0.15.2 și nu are alte dependențe.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe și devspace.exe
zig.cmd build test                     # teste unitare
zig.cmd build -Doptimize=ReleaseSafe   # build de lansare
```

`zig.cmd` rulează compilatorul fixat din `tools\` (vezi [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Testele pentru interfață și reziliență se află în `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) și [docs/RESILIENCE.md](../docs/RESILIENCE.md) descriu designul și rezultatele testelor.

Versiunile înainte de 3.0 au fost scrise în Go. Acel cod se află în istoricul git (tag-ul sau commit-ul dinaintea trecerii); DevSpace 3 citește o singură dată vechiul `.devspace\config.json` și scrie din el `devspace.toml`.

Pentru licențele componentelor incluse, vezi [NOTICE.md](../NOTICE.md).
