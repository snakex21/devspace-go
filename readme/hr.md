# DevSpace

**Neka ChatGPT, Claude ili druga AI aplikacija radi u projektima na vašem Windows računalu.**

DevSpace je mali lokalni MCP poslužitelj za Windows. Vaša AI aplikacija spaja se na njega preko javnog tunela i tada može čitati, pretraživati, uređivati i pokretati kod u vašim lokalnim mapama. Datoteke ostaju na vašem računalu i ništa se ne šalje u dodatnu uslugu: DevSpace samo otvara tunel i odgovara na zahtjeve AI aplikacije.

![DevSpace prozor, pokrenut](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [ostali jezici](../README.md)

## Sadržaj

- [Brzi početak](#brzi-početak)
- [Nadogradnja s DevSpace 2.x](#nadogradnja-s-devspace-2x)
- [Prozor](#prozor)
- [Postavke](#postavke)
- [Tuneli i njihov redoslijed](#tuneli-i-njihov-redoslijed)
- [Povezivanje s ChatGPT, Claude i Gemini](#povezivanje-s-chatgpt-claude-i-gemini)
- [Što AI može raditi](#što-ai-može-raditi)
- [Sigurnost](#sigurnost)
- [Ažuriranja](#ažuriranja)
- [Rješavanje problema](#rješavanje-problema)
- [Izgradnja iz izvornog koda](#izgradnja-iz-izvornog-koda)

## Brzi početak

1. Preuzmite `devspace-gui.exe` s [Releases](https://github.com/snakex21/devspace-go/releases) i stavite ga u vlastitu mapu, na primjer `C:\DevSpace`. `devspace.exe` je isti poslužitelj bez prozora, za konzolu.
2. Za stalnu javnu adresu besplatno se registrirajte na [ngrok](https://ngrok.com). Stavite `ngrok.exe` u mapu `tools` pored DevSpacea, jednom pokrenite `ngrok config add-authtoken <your token>` i kopirajte svoju besplatnu statičku domenu (na primjer `name.ngrok-free.app`) iz ngrok nadzorne ploče.
3. Dvaput kliknite `devspace-gui.exe`. Pri prvom pokretanju zapisat će komentirani `devspace.toml` pored sebe i pokrenuti poslužitelj i tunel.
4. U **Postavke** dodajte mape svojih projekata i zalijepite ngrok domenu, zatim kliknite **Spremi** i **Ponovno pokreni**.
5. Kliknite **Kopiraj** pored "Adresa MCP poslužitelja" i dodajte tu adresu u svoju AI aplikaciju (vidi [Povezivanje](#povezivanje-s-chatgpt-claude-i-gemini)).

Nisu potrebni instalacijski program ni naredbeni redak. Sve postavke su u prozoru i u `devspace.toml`; oboje ostaje sinkronizirano.

## Nadogradnja s DevSpace 2.x

**DevSpace 3.0.0 je samo za Windows.** Paketi za Linux i macOS su planirani; dok to ne bude gotovo, na tim sustavima nastavite koristiti DevSpace 2.x.

1. Zatvorite DevSpace 2.x.
2. Stavite `devspace-gui.exe` (i `devspace.exe` ako koristite konzolu) u mapu starog DevSpacea ili u novu mapu i dvaput kliknite `devspace-gui.exe`.
3. **Zalijepite novu adresu u svoju AI aplikaciju.** DevSpace 2.x nije imao tajnu putanju, pa adresa u vašoj AI aplikaciji završava s `/mcp` i više neće raditi kroz tunel. Kopirajte novi **Adresa MCP poslužitelja** iz prozora (završava s `/mcp/<secret>`) i zamijenite staru adresu u AI aplikaciji: uklonite stari konektor i dodajte novi s ovom adresom.

Postavke se prenose: pri prvom pokretanju DevSpace 3 jednom pročita stari `.devspace\config.json` (mape, port, način pristupa, tunel, ngrok domenu) i zapiše `devspace.toml`. Mapa `tools` (`ngrok.exe`, `cloudflared.exe`) koristi se kao i prije. Ako koristite trajnu Cloudflare adresu, usmjerite je na novi port tunela (vidi [Tuneli](#tuneli-i-njihov-redoslijed)).

## Prozor

**Pregled** prikazuje:

- **Adresa MCP poslužitelja**: javnu adresu s tajnom putanjom. Skrivena je dok ne kliknete **Prikaži**; **Kopiraj** je kopira;
- **Tunel** koji se koristi i njegovo stanje;
- **Lokalna adresa** (`http://127.0.0.1:7676/mcp`) i datoteku postavki;
- **Pokreni**, **Zaustavi** i **Ponovno pokreni**, te **Kako se povezati?**;
- **Dnevnik**: jedan red za svaki poziv alata koji AI napravi (što, gdje, rezultat i vrijeme), uz poruke o vezi i greške. Filtrirajte ga s Sve / Alati / Veza / Greške ili ga pretražite.

![Kako se spojiti](../docs/img/en-help.png)

Ako na istom portu već radi drugi DevSpace (na primjer konzolna verzija), prozor to javlja i nudi **Preuzmi** ili **Samo pregled**.

DevSpace se može pokrenuti zajedno s Windowsima (prečac u mapi Startup) i može ostati u području obavijesti. Ikona u traci pokazuje stanje, a njezin izbornik ima Prikaži, Kopiraj adresu, Ponovno pokreni i Izlaz.

## Postavke

![Postavke](../docs/img/en-settings-dark.png)

| Odjeljak | Što postavljate |
|---|---|
| Lokalna adresa | Adresa slušanja (`127.0.0.1` = samo ovo računalo, preporučeno) i port (zadano `7676`). |
| Mape | Mape projekata koje AI smije otvoriti; prva je zadana. **Pristup izvan projekta**: Cijelo računalo (zadano), Navedene mape ili Samo projekt. |
| Izgled i jezik | 47 jezika (ili Windows jezik), tema Svijetla, Tamna ili Sustavna, detaljnost zapisnika. |
| Pokreni | Pokreni poslužitelj i tunel kad se otvori prozor (zadano uključeno); pokreni s Windowsima; zadrži ikonu u području obavijesti. |
| Tunel | Redoslijed tunela, ngrok domena i putanja do `ngrok.exe`, trajna Cloudflare adresa i njezin token, tajna putanja. |
| Ažuriranja | Provjeri ažuriranja i hoće li se provjeriti pri pokretanju (najviše jednom dnevno). |
| Vrati | **Vrati zadane postavke**: trenutna datoteka čuva se kao `devspace.toml.bak-<datum-vrijeme>`, a tajna putanja ostaje osim ako ne zatražite novu. Svaki odjeljak ima i vlastitu poveznicu **Vrati zadane vrijednosti**. |

Promjene se spremaju s **Spremi**. Neke od njih (port, tunel) primjenjuju se nakon **Ponovno pokreni**; prozor vas o tome obavijesti.

## Tuneli i njihov redoslijed

AI aplikacija radi u oblaku, pa joj treba javna HTTPS adresa koja vodi do vašeg računala. DevSpace isprobava tunele od vrha popisa i koristi prvi koji radi:

![Redoslijed tunela](../docs/img/en-tunnels-dark.png)

| Tunel | Adresa | Što je potrebno |
|---|---|---|
| Trajna Cloudflare adresa | Vaša vlastita domena, nikad se ne mijenja | Domena na Cloudflareu i token tunela iz Cloudflare Zero Trust; `cloudflared.exe` u `tools`. U Cloudflareu postavite servis tunela na `http://127.0.0.1:7677` (lokalni port + 1). |
| **ngrok (preporučeno)** | Vaša besplatna statička domena, nikad se ne mijenja | Besplatan ngrok račun, `ngrok.exe` u `tools`, authtoken spremljen naredbom `ngrok config add-authtoken` i domena u Postavke. |
| Brzi Cloudflare tunel | Nasumična, nova pri svakom pokretanju | `cloudflared.exe` u `tools`. Bez računa. |
| pinggy | Nasumična, nova pri svakom pokretanju | `ssh.exe` (ugrađen u Windows). Bez računa; besplatne sesije su vremenski ograničene. |

Stabilna adresa je važna: uz nasumičnu morate nakon svakog ponovnog pokretanja zalijepiti novu adresu u AI aplikaciju. Zato je ngrok s besplatnom statičkom domenom preporučeni izbor. Odznačite tunel da ga preskočite, strelicama promijenite redoslijed ili u `devspace.toml` postavite `provider = 'off'` da DevSpace radi samo lokalno.

Kada tunel prekine rad (spavanje, promjena mreže, ograničenje davatelja usluge), DevSpace to primijeti i ponovno se spaja, po potrebi prelazeći na sljedeći tunel.

## Povezivanje s ChatGPT, Claude i Gemini

Kopirajte **Adresa MCP poslužitelja** iz prozora. Izgleda kao `https://name.ngrok-free.app/mcp/<secret>`. Dodajte ga u AI aplikaciju kao udaljeni MCP poslužitelj. DevSpace koristi Streamable HTTP transport i ne treba prijavu (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → uključite Developer mode, zatim Create → zalijepite adresu → Authentication: none.
- **Claude** (claude.ai ili desktop aplikacija): Settings → Connectors → Add custom connector → zalijepite adresu.
- **Gemini**: Gemini CLI spaja se na MCP poslužitelje (`"httpUrl"` u njegovoj `settings.json`). Web aplikacija Gemini nije imala prilagođene konektore kad je ovo pisano.

Nazivi izbornika u AI aplikacijama mogu se razlikovati ovisno o verziji i jeziku.

DevSpace je testiran s ChatGPT-om. Claude i Gemini slijede isti MCP standard, ali s DevSpaceom još nisu testirani.

## Što AI može raditi

AI otvara jednu od mapa vaših projekata kao radni prostor, a zatim koristi ove alate:

| Alat | Što radi |
|---|---|
| `open_workspace`, `open_default_workspace` | Otvara mapu projekta (i čita njezine `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Čita datoteke, piše ih i mijenja dijelove. |
| `mkdir`, `move`, `ls` | Stvara mape, premješta ili preimenuje datoteke, popisuje sadržaj. |
| `grep`, `glob` | Pretražuje sadržaj i nazive datoteka. |
| `bash`, `bash_jobs` | Pokreće naredbe (PowerShell zadano; cmd, pwsh ili bash po izboru), također duge u pozadini, koje možete zaustaviti iz prozora. |

## Sigurnost

- **Tajna putanja.** Javna adresa završava s `/mcp/<secret>`. Zahtjevi kroz tunel bez nje dobivaju `404`. Ona sprječava strance koji pronađu vašu adresu tunela. Cijelu adresu tretirajte kao lozinku. Ako procuri, kliknite **Generiraj novu** u Postavke i zalijepite novu adresu u AI aplikaciju.
- **Pristup cijelom disku je zadan.** U načinu "Cijelo računalo" AI može čitati i pisati u bilo koju mapu na vašim diskovima, ne samo u otvoreni projekt. Spremišta vjerodajnica (SSH ključevi, lozinke preglednika i slično) i postavke DevSpacea uvijek su blokirani. Da biste ograničili pristup, odaberite **Navedene mape** ili **Samo projekt**. Svaki pristup izvan projekta bilježi se u `.devspace-state\outside-access.log`.
- **Promet tunela ima svoj port.** Tuneli prosljeđuju na zaseban port na `127.0.0.1` (lokalni port + 1, zadano `7677`). Sve što stigne tamo smatra se dolaskom s interneta i traži tajnu putanju, bez obzira na zaglavlja. Lokalni port odgovara samo programima na ovom računalu; zahtjevi iz programa tunela, sa zaglavljima za prosljeđivanje ili s ponovljenim zaglavljem `Host`, odbijaju se ili se tretiraju kao udaljeni. Ovaj se port nikad sam ne pomiče: ako je zauzet, DevSpace se ne pokreće i navodi program koji ga koristi. Prozor i konzola prikazuju port tunela.
- **Vlastite tajne DevSpacea su blokirane.** `devspace.toml` i svaka njegova kopija (na primjer `devspace.toml.bak-...`), mapa `.devspace-state` i `cloudflare-tunnel.json` ne mogu se čitati ili mijenjati alatima za datoteke, u bilo kojoj mapi i u bilo kojem načinu pristupa.
- **Isključivanje tajne putanje** uz postavljen tunel traži potvrdu, a prozor prikazuje crveno upozorenje dok ostane isključena.
- **Naredbe se izvršavaju kao vi.** Alat `bash` izvršava naredbe s pravima vašeg Windows računa. Povezujte samo AI aplikacije kojima vjerujete i pratite zapisnik.
- **Samo lokalno.** Uz `provider = 'off'` ništa nije dostupno izvana; poslužitelj sluša na `127.0.0.1`.

## Ažuriranja

**Postavke → Ažuriranja → Provjeri ažuriranja** provjerava [GitHub izdanja](https://github.com/snakex21/devspace-go/releases) ovog repozitorija. Uz uključeno "Provjeri pri pokretanju DevSpacea (najviše jednom dnevno)" (zadano), provjerava najviše jednom dnevno i samo javlja; ništa se ne instalira bez vašeg klika.

**Preuzmi i instaliraj** preuzima `devspace-gui.exe`, `devspace.exe` i `SHA256SUMS` te provjerava obje datoteke prema sumama. Ako suma ne odgovara, ništa se ne mijenja. Tada se DevSpace zatvara, zamjenjuje svoje datoteke, prethodne čuva kao `.old` i ponovno pokreće. **Što je novo** prikazuje bilješke o izdanju. **Vrati prethodnu verziju** vraća datoteke `.old`.

Vaš `devspace.toml` i mapa `.devspace-state` ostaju netaknuti pri ažuriranju.

## Rješavanje problema

| Problem | Što učiniti |
|---|---|
| "Port 7676 is in use" | Drugi program koristi port. Prozor ga navodi; odaberite drugi port u Postavke ili zatvorite drugi program. Ako je to drugi DevSpace, koristite Preuzmi. |
| Tunel se ne pokreće | Provjerite zapisnik (filtar Veza). Za ngrok: je li `ngrok.exe` u `tools`, je li authtoken spremljen, je li domena ispravna? DevSpace tada isprobava sljedeći tunel. |
| AI aplikacija se ne može spojiti | Ponovno kopirajte adresu (mora završavati vašom tajnom putanjom), provjerite je li stanje "Radi" i pokazuje li tunel "ngrok — radi". Uz nasumični tunel adresa se mijenja pri svakom pokretanju. |
| Adresa se promijenila nakon ponovnog pokretanja | Koristite stabilan tunel: ngrok sa statičkom domenom ili trajnu Cloudflare adresu. |
| Postavke su pokvarene | Postavke → Vrati → Vrati zadane postavke. Stara datoteka ostaje kao `devspace.toml.bak-...`. |
| DevSpace se srušio | Sam se ponovno pokreće i pri sljedećem puštanju prikazuje kratko izvješće. Cijeli zapisnik je u `.devspace-state\logs`. |

## Izgradnja iz izvornog koda

DevSpace 3 napisan je u [Zig](https://ziglang.org) 0.15.2 i nema drugih ovisnosti.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` pokreće fiksirani kompajler iz `tools\` (vidi [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI i testovi otpornosti nalaze se u `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) i [docs/RESILIENCE.md](../docs/RESILIENCE.md) opisuju dizajn i rezultate testova.

Verzije prije 3.0 napisane su u Go-u. Taj kod je u povijesti gita (oznaka ili commit prije prelaska); DevSpace 3 jednom pročita njihovu staru `.devspace\config.json` i iz nje zapiše `devspace.toml`.

Licence za priložene dijelove pogledajte u [NOTICE.md](../NOTICE.md).
