# DevSpace

[English](../README.md) · [Polski](pl.md) · [ostali jezici](../README.md)

**Neka ChatGPT, Claude ili druga AI aplikacija radi na projektima na vašem Windows računalu.**

DevSpace je mali lokalni MCP poslužitelj za Windows. Vaša AI aplikacija spaja se na njega putem javnog tunela i zatim može čitati, pretraživati, uređivati i pokretati kod u vašim lokalnim mapama. Datoteke ostaju na vašem računalu i ništa se ne šalje na dodatnu uslugu: DevSpace samo otvara tunel i odgovara na zahtjeve AI aplikacije.

![Prozor DevSpacea, pokrenut](../docs/img/en-overview-dark.png)

## Sadržaj

- [Brzi početak](#brzi-početak)
- [Prozor](#prozor)
- [Postavke](#postavke)
- [Tuneli i njihov redoslijed](#tuneli-i-njihov-redoslijed)
- [Povezivanje ChatGPT-ja, Claudea i Geminija](#povezivanje-chatgpt-ja-claudea-i-geminija)
- [Što AI može raditi](#što-ai-može-raditi)
- [Sigurnost](#sigurnost)
- [Ažuriranja](#ažuriranja)
- [Rješavanje problema](#rješavanje-problema)
- [Izgradnja iz izvornog koda](#izgradnja-iz-izvornog-koda)

## Brzi početak

1. Preuzmite `devspace-gui.exe` sa stranice [Releases](https://github.com/snakex21/devspace-go/releases) i stavite ga u vlastitu mapu, na primjer `C:\DevSpace`. `devspace.exe` je isti poslužitelj bez prozora, za konzolu.
2. Za stabilnu javnu adresu, otvorite besplatni račun na [ngrok](https://ngrok.com). Stavite `ngrok.exe` u mapu `tools` pokraj DevSpacea, jednom pokrenite `ngrok config add-authtoken <your token>` i iz ngrok nadzorne ploče kopirajte svoju besplatnu statičku domenu (na primjer `name.ngrok-free.app`).
3. Dvaput kliknite `devspace-gui.exe`. Pri prvom pokretanju pokraj sebe zapisuje komentirani `devspace.toml` i pokreće poslužitelj i tunel.
4. U **Postavke** dodajte mape svojih projekata i zalijepite ngrok domenu, zatim kliknite **Spremi** i **Ponovno pokreni**.
5. Kliknite **Kopiraj** pokraj "Adresa MCP poslužitelja" i dodajte tu adresu u svoju AI aplikaciju (vidi [Povezivanje](#povezivanje-chatgpt-ja-claudea-i-geminija)).

Nije potreban instalacijski program ni naredbeni redak. Sve postavke nalaze se u prozoru i u datoteci `devspace.toml`; obje su usklađene.

## Prozor

**Pregled** prikazuje:

- **Adresa MCP poslužitelja**: javnu adresu sa tajnom putanjom. Skrivena je dok ne kliknete **Prikaži**; **Kopiraj** je kopira;
- **Tunel** koji se koristi i njegovo stanje;
- **Lokalna adresa** (`http://127.0.0.1:7676/mcp`) i datoteku s postavkama;
- **Pokreni**, **Zaustavi** i **Ponovno pokreni**, te **Kako se povezati?**;
- **Dnevnik**: jedan redak za svaki poziv alata koji AI napravi (što, gdje, rezultat i vrijeme), uz poruke o povezivanju i greške. Filtrirajte ga s Sve / Alati / Veza / Greške ili ga pretražujte.

![Kako se povezati](../docs/img/en-help.png)

Ako već radi drugi DevSpace na istom portu (na primjer konzolna verzija), prozor to kaže i nudi **Preuzmi** ili **Samo pregled**.

DevSpace može se pokrenuti zajedno s Windowsima (prečac u mapi Startup) i može boraviti u području obavijesti. Ikona u traci prikazuje stanje, a njezin izbornik ima Prikaži, Kopiraj adresu, Ponovno pokreni i Izlaz.

## Postavke

![Postavke](../docs/img/en-settings-dark.png)

| Odjeljak | Što postavljate |
|---|---|
| Lokalna adresa | Adresa slušanja (`127.0.0.1` = samo ovo računalo, preporučeno) i port (zadano `7676`). |
| Mape | Mape projekata koje AI smije otvoriti; prva je zadana. **Pristup izvan projekta**: Cijelo računalo (zadano), Navedene mape ili Samo projekt. |
| Izgled i jezik | 48 jezika (ili jezik Windowsa), tema Svijetla, Tamna ili Sustavna, te koliko je detaljan dnevnik. |
| Pokreni | Pokreni poslužitelj i tunel kad se otvori prozor (zadano uključeno); pokreni s Windowsima; zadrži ikonu u području obavijesti. |
| Tunel | Redoslijed tunela, ngrok domena i putanja do `ngrok.exe`, trajna Cloudflare adresa i njezin token, tajna putanja. |
| Ažuriranja | Provjeri ažuriranja i provjerava li se pri pokretanju (najviše jednom dnevno). |
| Vrati | **Vrati zadane postavke**: trenutna datoteka čuva se kao `devspace.toml.bak-<date-time>`, a tajna putanja ostaje osim ako ne zatražite novu. Svaki odjeljak ima i vlastitu poveznicu **Vrati zadane vrijednosti**. |

Promjene se spremaju pomoću **Spremi**. Neke od njih (port, tunel) primjenjuju se nakon **Ponovno pokreni**; prozor vas obavijesti kad.

## Tuneli i njihov redoslijed

AI aplikacija radi u oblaku, pa joj treba javna HTTPS adresa koja vodi do vašeg računala. DevSpace isprobava tunele od vrha popisa i koristi prvi koji radi:

![Redoslijed tunela](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Što treba |
|---|---|---|
| Trajna Cloudflare adresa | Vaš vlastiti hostname, nikad se ne mijenja | Domena na Cloudflareu i token tunela iz Cloudflare Zero Trust; `cloudflared.exe` u mapi `tools`. |
| **ngrok (preporučeno)** | Vaša besplatna statička domena, nikad se ne mijenja | Besplatni ngrok račun, `ngrok.exe` u mapi `tools`, authtoken spremljen naredbom `ngrok config add-authtoken` i domena u Postavke. |
| Brzi Cloudflare tunel | Nasumična, nova pri svakom pokretanju | `cloudflared.exe` u mapi `tools`. Bez računa. |
| pinggy | Nasumična, nova pri svakom pokretanju | `ssh.exe` (ugrađen u Windows). Bez računa; besplatne sesije vremenski su ograničene. |

Stabilna adresa je važna: s nasumičnom morate nakon svakog ponovnog pokretanja zalijepiti novu adresu u AI aplikaciju. Zato je ngrok s besplatnom statičkom domenom preporučeni izbor. Odznačite tunel da ga preskočite, koristite strelice za promjenu redoslijeda ili u `devspace.toml` postavite `provider = 'off'` ako DevSpace želite držati samo lokalno.

Kad tunel padne (spavanje, promjena mreže, ograničenje pružatelja), DevSpace to primijeti i ponovno se spaja, po potrebi prelazeći na sljedeći tunel.

## Povezivanje ChatGPT-ja, Claudea i Geminija

Kopirajte **Adresa MCP poslužitelja** iz prozora. Izgleda ovako: `https://name.ngrok-free.app/mcp/<secret>`. Dodajte ga u svoju AI aplikaciju kao udaljeni MCP poslužitelj. DevSpace koristi Streamable HTTP transport i ne zahtijeva prijavu (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → uključite Developer mode, zatim Create → zalijepite adresu → Authentication: none.
- **Claude** (claude.ai ili desktop aplikacija): Settings → Connectors → Add custom connector → zalijepite adresu.
- **Gemini**: Gemini CLI povezuje se s MCP poslužiteljima (`"httpUrl"` u njegovoj datoteci `settings.json`). Web aplikacija Gemini nije imala prilagođene konektore u trenutku pisanja.

Nazivi izbornika u AI aplikacijama mogu se razlikovati ovisno o verziji i jeziku.

DevSpace je testiran s ChatGPT-jem. Claude i Gemini slijede isti MCP standard, ali još nisu testirani s DevSpaceom.

## Što AI može raditi

AI otvara jednu od vaših mapa projekata kao radni prostor, a zatim koristi ove alate:

| Alat | Što radi |
|---|---|
| `open_workspace`, `open_default_workspace` | Otvara mapu projekta (i čita njezine `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Čita datoteke, piše ih i mijenja dijelove njihova sadržaja. |
| `mkdir`, `move`, `ls` | Stvara mape, premješta ili preimenuje, popisuje. |
| `grep`, `glob` | Pretražuje sadržaje i nazive datoteka. |
| `bash`, `bash_jobs` | Pokreće naredbe (PowerShell zadano; cmd, pwsh ili bash ako odaberete), i duge u pozadini, koje možete zaustaviti iz prozora. |

## Sigurnost

- **Tajna putanja.** Javna adresa završava s `/mcp/<secret>`. Zahtjevi kroz tunel bez nje dobivaju `404`. Ona drži podalje strance koji pronađu vašu tunel adresu. Cijelu adresu tretirajte kao lozinku. Ako procuri, kliknite **Generiraj novu** u Postavke i zalijepite novu adresu u AI aplikaciju.
- **Pristup cijelom disku zadan je.** Uz "Cijelo računalo", AI može čitati i pisati u bilo koju mapu na vašim diskovima, a ne samo u otvoreni projekt. Spremišta vjerodajnica (SSH ključevi, lozinke preglednika i slično) i vlastite postavke DevSpacea uvijek su blokirani. Za ograničavanje pristupa odaberite **Navedene mape** ili **Samo projekt**. Svaki pristup izvan projekta bilježi se u `.devspace-state\outside-access.log`.
- **Naredbe se izvršavaju u vaše ime.** Alat `bash` izvršava naredbe s pravima vašeg Windows računa. Povežite samo AI aplikacije kojima vjerujete i pratite dnevnik.
- **Samo lokalno.** S `provider = 'off'` ništa nije dostupno izvana; poslužitelj sluša na `127.0.0.1`.

## Ažuriranja

**Postavke → Ažuriranja → Provjeri ažuriranja** provjerava [GitHub izdanja](https://github.com/snakex21/devspace-go/releases) ovog repozitorija. Uz uključeno "Provjeri pri pokretanju DevSpacea (najviše jednom dnevno)" (zadano), provjerava najviše jednom dnevno i samo vas obavijesti; ništa se ne instalira bez vašeg klika.

**Preuzmi i instaliraj** preuzima `devspace-gui.exe`, `devspace.exe` i `SHA256SUMS` i provjerava obje datoteke prema sumama. Ako suma ne odgovara, ništa se ne mijenja. Zatim se DevSpace zatvara, zamjenjuje svoje datoteke, prethodne čuva kao `.old` i ponovno se pokreće. **Što je novo** prikazuje bilješke o izdanju. **Vrati prethodnu verziju** vraća `.old` datoteke.

Vaša datoteka `devspace.toml` i mapa `.devspace-state` ne diraju se pri ažuriranju.

## Rješavanje problema

| Problem | Što učiniti |
|---|---|
| "Port 7676 is in use" | Drugi program koristi port. Prozor ga imenuje; odaberite drugi port u Postavke ili zatvorite drugi program. Ako je to drugi DevSpace, koristite Preuzmi. |
| Tunel se ne pokreće | Provjerite dnevnik (filtar Veza). Za ngrok: je li `ngrok.exe` u mapi `tools`, je li authtoken spremljen, je li domena ispravna? DevSpace tada isprobava sljedeći tunel. |
| AI aplikacija se ne može povezati | Ponovno kopirajte adresu (mora završavati vašom tajnom putanjom), provjerite je li stanje "Radi" i pokazuje li tunel "ngrok — radi". S nasumičnim tunelom adresa se mijenja pri svakom pokretanju. |
| Adresa se promijenila nakon ponovnog pokretanja | Koristite stabilan tunel: ngrok sa statičkom domenom ili trajnu Cloudflare adresu. |
| Postavke su se pokvarile | Postavke → Vrati → Vrati zadane postavke. Stara datoteka ostaje kao `devspace.toml.bak-...`. |
| DevSpace se srušio | Sam se ponovno pokreće i sljedeći put prikaže kratko izvješće. Potpuni dnevnik nalazi se u `.devspace-state\logs`. |

## Izgradnja iz izvornog koda

DevSpace 3 napisan je u [Zig](https://ziglang.org) 0.15.2 i nema drugih ovisnosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` pokreće prikvačeni prevoditelj iz mape `tools\` (vidi [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI i testovi otpornosti nalaze se u `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) i [docs/RESILIENCE.md](../docs/RESILIENCE.md) opisuju dizajn i rezultate testova.

Verzije prije 3.0 napisane su u Go-u. Taj kod nalazi se u git povijesti (oznaka ili commit prije prelaska); DevSpace 3 jednom pročita stari `.devspace\config.json` i iz njega zapiše `devspace.toml`.

Licence za ugrađene dijelove potražite u [NOTICE.md](../NOTICE.md).
