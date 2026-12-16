# DevSpace

**Anna ChatGPT:n, Clauden tai muun tekoälysovelluksen työskennellä oman tietokoneesi projekteissa.**

DevSpace on pieni paikallinen MCP-palvelin Windowsille (ikkunalla) sekä Linuxille ja macOS:lle (konsolisovellus, kokeellinen). Tekoälysovelluksesi yhdistää siihen julkisen tunnelin kautta, ja sen jälkeen se voi lukea, hakea, muokata ja suorittaa koodia paikallisissa kansioissasi. Tiedostot pysyvät tietokoneellasi, eikä mitään ladata lisäpalveluun: DevSpace vain avaa tunnelin ja vastaa tekoälysovelluksen pyyntöihin.

![DevSpace-ikkuna käynnissä](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Muut kielet](../README.md)

## Sisällys

- [Pikaopas](#pikaopas)
- [Linux ja macOS (kokeellinen)](#linux-ja-macos-kokeellinen)
- [Päivitys DevSpace 2.x:stä](#päivitys-devspace-2xstä)
- [Ikkuna](#ikkuna)
- [Asetukset](#asetukset)
- [Tunnelit ja niiden järjestys](#tunnelit-ja-niiden-järjestys)
- [ChatGPT, Claude ja Gemini yhdistäminen](#chatgpt-claude-ja-gemini-yhdistäminen)
- [Mitä tekoäly voi tehdä](#mitä-tekoäly-voi-tehdä)
- [Turvallisuus](#turvallisuus)
- [Päivitykset](#päivitykset)
- [Vianmääritys](#vianmääritys)
- [Rakentaminen lähdekoodista](#rakentaminen-lähdekoodista)

## Pikaopas

1. Lataa `devspace-gui.exe` osoitteesta [Releases](https://github.com/snakex21/devspace-go/releases) ja aseta se omaan kansioonsa, esimerkiksi `C:\DevSpace`. `devspace.exe` on sama palvelin ilman ikkunaa, konsolia varten.
2. Pysyvää julkista osoitetta varten hanki ilmainen tili palveluun [ngrok](https://ngrok.com). Aseta `ngrok.exe` DevSpacen viereen kansioon `tools`, suorita kerran komento `ngrok config add-authtoken <your token>` ja kopioi ilmainen staattinen verkkotunnuksesi (esimerkiksi `name.ngrok-free.app`) ngrok-hallintapaneelista.
3. Kaksoisnapsauta `devspace-gui.exe`. Ensimmäisellä käynnistyskerralla se kirjoittaa viereensä kommentoidun tiedoston `devspace.toml` ja käynnistää palvelimen ja tunnelin.
4. Lisää kohdassa **Asetukset** projektikansiosi ja liitä ngrok-verkkotunnus, napsauta sitten **Tallenna** ja **Käynnistä uudelleen**.
5. Napsauta **Kopioi** kohdan "MCP-palvelimen osoite" vieressä ja lisää tämä osoite tekoälysovellukseesi (katso [Yhdistäminen](#chatgpt-claude-ja-gemini-yhdistäminen)).

Asennusohjelmaa tai komentoriviä ei tarvita. Kaikki asetukset ovat ikkunassa ja tiedostossa `devspace.toml`; molemmat pysyvät synkronoituina.

## Linux ja macOS (kokeellinen)

Versiosta 3.1 lähtien jokaisessa julkaisussa on myös konsolipaketit: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) ja `devspace-macos-x64.tar.gz` (Intel). Kyseessä on sama palvelin samoilla työkaluilla ja tunneleilla kuin `devspace.exe`, mutta ilman ikkunaa: asetukset ovat tiedostossa `devspace.toml`. Nämä paketit rakennetaan ja testataan automaattisesti GitHubissa, mutta niitä ei ole vielä käytetty paljon oikeilla koneilla, joten ilmoita ongelmista.

1. Lataa järjestelmääsi vastaava paketti ja `SHA256SUMS` osoitteesta [Releases](https://github.com/snakex21/devspace-go/releases), tarkista ne (`sha256sum -c SHA256SUMS --ignore-missing`, macOS:llä `shasum -a 256 -c SHA256SUMS --ignore-missing`) ja pura paketti: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` ja, jos purkutyökalu menetti oikeudet, `chmod +x devspace`. macOS:llä ohjelmaa ei ole notarisoitu; jos macOS ei suostu avaamaan sitä, suorita `xattr -d com.apple.quarantine devspace` (vain tiedostolle, jonka tarkistussumman olet tarkistanut).
3. Suorita `./devspace`. Ensimmäisellä käynnistyskerralla se kirjoittaa kommentoidun tiedoston `devspace.toml` kansioon `~/.config/devspace/` Linuxissa (tai `$XDG_CONFIG_HOME/devspace`, jos se on asetettu) tai kansioon `~/Library/Application Support/DevSpace/` macOS:ssä, tilatiedot kansioon `.devspace-state` sen viereen, ja käynnistää palvelimen ja tunnelin. Siirrettävää käyttöä varten aseta `devspace.toml` ohjelman viereen: silloin käytetään sitä kansiota. `--config FILE` valitsee toisen tiedoston.
4. Tunneliohjelmat: asenna `ngrok` tai `cloudflared` (`PATH`-polkuusi) tai aseta ne kansioon `tools` ohjelman tai `devspace.toml`-tiedoston viereen; pinggy käyttää `ssh`-ohjelmaa (OpenSSH).
5. Muokkaa `devspace.toml`-tiedostoa (projektikansiot kohdassa `[workspaces]`, ngrok-verkkotunnus kohdassa `[tunnel.ngrok]`), pysäytä DevSpace sitten näppäimillä Ctrl+C ja käynnistä se uudelleen. Kopioi MCP-palvelimen osoite konsolin ruudusta tekoälysovellukseesi (katso [Yhdistäminen](#chatgpt-claude-ja-gemini-yhdistäminen)).

Erot Windowsiin:

- `bash`-työkalu suorittaa kirjautumiskuoresi `bash -l` (tai `sh`, jos bashia ei ole); PowerShell 7 (`pwsh`) asetuksella `shell = 'powershell'`.
- Täysi käyttöoikeus estää myös avainnipun ja avainrenkaat (`~/Library/Keychains`, `~/.local/share/keyrings`), selainprofiilit ja DevSpacen oman asetuskansion. `devspace.toml` ja tilatiedostot ovat luettavissa vain sinulle.
- Kun komento pysäytetään, kaikki sen käynnistämä pysäytetään myös, paitsi ohjelmat, jotka poistuvat sen istunnosta tarkoituksella (taustapalvelut, `setsid`).
- Ei automaattisia päivityksiä: lataa uusi paketti ja korvaa ohjelma.
- Käynnistymistä järjestelmän mukana ei ole sisäänrakennettu. Jos haluat sen, käytä Linuxissa systemd-käyttäjäpalvelua (`~/.config/systemd/user/devspace.service`, jossa `ExecStart=/polku/devspace` ja `Restart=on-failure`, sitten `systemctl --user enable --now devspace`) tai macOS:llä LaunchAgentia, jossa on `KeepAlive`.

## Päivitys DevSpace 2.x:stä

**DevSpace 3.0.0 oli vain Windowsille.** Versiosta 3.1 lähtien Linuxilla ja macOS:llä on yllä kuvatut konsolipaketit (kokeellinen); voit edelleen käyttää DevSpace 2.x:ää myös niillä.

1. Sulje DevSpace 2.x.
2. Aseta `devspace-gui.exe` (ja `devspace.exe`, jos käytät konsolia) vanhan DevSpace-kansiosi tai uuden kansion sisään ja kaksoisnapsauta `devspace-gui.exe`.
3. **Liitä uusi osoite tekoälysovellukseesi.** DevSpace 2.x:ssä ei ollut salaista polkua, joten tekoälysovelluksesi osoite päättyy `/mcp`-polkuun eikä enää toimi tunnelin kautta. Kopioi ikkunasta uusi **MCP-palvelimen osoite** (se päättyy polkuun `/mcp/<secret>`) ja korvaa vanha osoite tekoälysovelluksessasi: poista vanha liitäntä ja lisää uusi tällä osoitteella.

Asetuksesi siirtyvät mukana: DevSpace 3 lukee ensimmäisellä käynnistyskerralla vanhan tiedoston `.devspace\config.json` kerran (kansiot, portti, käyttötila, tunneli, ngrok-verkkotunnus) ja kirjoittaa tiedoston `devspace.toml`. Kansiota `tools` (`ngrok.exe`, `cloudflared.exe`) käytetään kuten ennenkin. Jos käytät pysyvää Cloudflare-osoitetta, osoita se uuteen tunnelin porttiin (katso [Tunnelit](#tunnelit-ja-niiden-järjestys)).

## Ikkuna

**Yleiskatsaus** näyttää:

- **MCP-palvelimen osoite**: julkisen osoitteen salaisen polun kanssa. Se on piilossa, kunnes napsautat **Näytä**; **Kopioi** kopioi sen;
- käytössä olevan **Tunneli**-tunnelin ja sen tilan;
- **Paikallinen osoite** (`http://127.0.0.1:7676/mcp`) ja asetustiedoston;
- **Käynnistä**, **Pysäytä** ja **Käynnistä uudelleen** sekä **Miten yhdistän?**;
- **Loki**: yhden rivin jokaisesta tekoälyn työkalukutsusta (mitä, missä, tulos ja aika) sekä yhteysviestit ja virheet. Suodata sitä valinnoilla Kaikki / Työkalut / Yhteys / Virheet tai hae siitä.

![Näin yhdistät](../docs/img/en-help.png)

Jos samalla portilla on jo käynnissä toinen DevSpace (esimerkiksi konsoliversio), ikkuna kertoo siitä ja tarjoaa vaihtoehdot **Ota haltuun** tai **Vain katselu**.

DevSpace voi käynnistyä Windowsin mukana (pikakuvake Startup-kansiossasi) ja pysyä ilmoitusalueella. Ilmoitusalueen kuvake näyttää tilan, ja sen valikossa ovat Näytä, Kopioi osoite, Käynnistä uudelleen ja Lopeta.

## Asetukset

![Asetukset](../docs/img/en-settings-dark.png)

| Osio | Mitä asetat |
|---|---|
| Paikallinen osoite | Kuunteluosoite (`127.0.0.1` = vain tämä tietokone, suositeltu) ja portti (oletus `7676`). |
| Kansiot | Projektikansiot, joita tekoäly saa avata; ensimmäinen on oletus. **Käyttöoikeus projektin ulkopuolelle**: Koko tietokone (oletus), Valitut kansiot tai Vain projekti. |
| Ulkoasu ja kieli | 47 kieltä (tai Windowsin kieli), teema Vaalea, Tumma tai Järjestelmän ja lokin yksityiskohtaisuus. |
| Käynnistä | Palvelimen ja tunnelin käynnistys ikkunan avautuessa (oletuksena päällä); käynnistys Windowsin mukana; kuvakkeen pitäminen ilmoitusalueella. |
| Tunneli | Tunnelien järjestys, ngrok-verkkotunnus ja `ngrok.exe`-polku, pysyvä Cloudflare-osoite ja sen tunnus, salainen polku. |
| Päivitykset | Tarkista päivitykset ja tarkistetaanko käynnistyksen yhteydessä (enintään kerran päivässä). |
| Palauta | **Palauta oletusasetukset**: nykyinen tiedosto säilytetään nimellä `devspace.toml.bak-<date-time>`, ja salainen polku säilyy, ellet pyydä uutta. Jokaisella osiolla on myös oma linkkinsä **Palauta oletukset**. |

Muutokset tallennetaan painikkeella **Tallenna**. Osa niistä (portti, tunneli) tulee voimaan vasta **Käynnistä uudelleen**-toiminnon jälkeen; ikkuna kertoo, milloin.

## Tunnelit ja niiden järjestys

Tekoälysovellus toimii pilvessä, joten se tarvitsee julkisen HTTPS-osoitteen, joka johtaa tietokoneellesi. DevSpace kokeilee tunneleita listan yläosasta ja käyttää ensimmäistä toimivaa:

![Tunnelien järjestys](../docs/img/en-tunnels-dark.png)

| Tunneli | Osoite | Mitä se vaatii |
|---|---|---|
| Pysyvä Cloudflare-osoite | Oma isäntänimesi, ei muutu koskaan | Verkkotunnus Cloudflaressa ja tunnelin tunnus Cloudflare Zero Trustista; `cloudflared.exe` kansiossa `tools`. Aseta Cloudflaressa tunnelin palveluksi `http://127.0.0.1:7677` (paikallinen portti + 1). |
| **ngrok (suositeltu)** | Ilmainen staattinen verkkotunnuksesi, ei muutu koskaan | Ilmainen ngrok-tili, `ngrok.exe` kansiossa `tools`, komennolla `ngrok config add-authtoken` tallennettu authtoken ja verkkotunnus kohdassa **Asetukset**. |
| Pikainen Cloudflare-tunneli | Satunnainen, uusi joka käynnistyksellä | `cloudflared.exe` kansiossa `tools`. Ei tiliä. |
| pinggy | Satunnainen, uusi joka käynnistyksellä | `ssh.exe` (sisäänrakennettu Windowsiin). Ei tiliä; ilmaisilla istunnoilla on aikaraja. |

Vakaalla osoitteella on merkitystä: satunnaisella osoitteella joudut liittämään uuden osoitteen tekoälysovellukseesi jokaisen uudelleenkäynnistyksen jälkeen. Siksi ngrok ilmaisella staattisella verkkotunnuksella on suositeltu valinta. Poista tunnelin valinta, jos haluat ohittaa sen, käytä nuolia järjestyksen muuttamiseen tai aseta `devspace.toml`-tiedostoon `provider = 'off'`, jos haluat pitää DevSpacen vain paikallisena.

Kun tunneli katkeaa (lepotila, verkon vaihtuminen, palveluntarjoajan raja), DevSpace huomaa sen ja yhdistää uudelleen, siirtyen tarvittaessa seuraavaan tunneliin.

## ChatGPT, Claude ja Gemini yhdistäminen

Kopioi **MCP-palvelimen osoite** ikkunasta. Se näyttää tältä: `https://name.ngrok-free.app/mcp/<secret>`. Lisää se tekoälysovellukseesi etäpalvelimena MCP. DevSpace käyttää Streamable HTTP -siirtoa eikä vaadi kirjautumista (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ota Developer mode käyttöön, sitten Create → liitä osoite → Authentication: none.
- **Claude** (claude.ai tai työpöytäsovellus): Settings → Connectors → Add custom connector → liitä osoite.
- **Gemini**: Gemini CLI yhdistää MCP-palvelimiin (`"httpUrl"` sen tiedostossa `settings.json`). Gemini-verkkosovelluksessa ei ollut mukautettuja liitäntöjä, kun tämä kirjoitettiin.

Valikkojen nimet tekoälysovelluksissa voivat vaihdella version ja kielen mukaan.

DevSpacea on testattu ChatGPT:n kanssa. Claude ja Gemini noudattavat samaa MCP-standardia, mutta niitä ei ole vielä testattu DevSpacen kanssa.

## Mitä tekoäly voi tehdä

Tekoäly avaa yhden projektikansioistasi työtilaksi ja käyttää sen jälkeen näitä työkaluja:

| Työkalu | Mitä se tekee |
|---|---|
| `open_workspace`, `open_default_workspace` | Avaa projektikansion (ja lukee sen `AGENTS.md`- / `CLAUDE.md`-tiedoston). |
| `read`, `write`, `edit` | Lukee tiedostoja, kirjoittaa niihin ja muuttaa niiden osia. |
| `mkdir`, `move`, `ls` | Luo kansioita, siirtää tai nimeää uudelleen ja listaa sisältöjä. |
| `grep`, `glob` | Hakee sisällöistä ja tiedostonimistä. |
| `bash`, `bash_jobs` | Suorittaa komentoja (oletuksena PowerShell; cmd, pwsh tai bash valinnan mukaan), myös pitkiä komentoja taustalla, joita voit pysäyttää ikkunasta. |

## Turvallisuus

- **Salainen polku.** Julkinen osoite päättyy polkuun `/mcp/<secret>`. Tunnelin kautta tulevat pyynnöt ilman sitä saavat vastauksen `404`. Tämä pitää ulkopuoliset poissa, vaikka he löytäisivät tunnelin osoitteen. Käsittele koko osoitetta salasanana. Jos se vuotaa, napsauta Asetukset-kohdassa **Luo uusi** ja liitä uusi osoite tekoälysovellukseesi.
- **Koko levyn käyttöoikeus on oletus.** Tilassa "Koko tietokone" tekoäly voi lukea ja kirjoittaa mihin tahansa kansioon asemillasi, ei vain avoimessa projektissa. Tunnistetietovarastot (SSH-avaimet, selainsalasanat ja vastaavat) sekä DevSpacen omat asetukset ovat aina estettyjä. Rajoittaaksesi käyttöoikeutta valitse **Valitut kansiot** tai **Vain projekti**. Jokainen projektin ulkopuolinen käyttö kirjataan tiedostoon `.devspace-state\outside-access.log`. Tämä tarkoittaa myös, että tekoäly voi muuttaa ohjelmia, joita DevSpace käynnistää (esimerkiksi `tools\ngrok.exe`), ja suorittaa komentoja käyttäjäoikeuksillasi, joten käytä sitä vain tekoälysovellusten ja keskustelujen kanssa, joihin luotat.
- **Tunnelin liikenteellä on oma porttinsa.** Tunnelit ohjaavat liikenteen erilliseen porttiin osoitteessa `127.0.0.1` (paikallinen portti + 1, oletuksena `7677`). Kaikki sinne saapuva katsotaan internetistä tulevaksi, ja se vaatii salaisen polun riippumatta sen otsikoista. Paikallinen portti vastaa vain tämän tietokoneen ohjelmille; tunneliohjelmien pyynnöt, joissa on uudelleenohjausotsikoita tai toistuva `Host`-otsikko, hylätään tai käsitellään etäpyyntöinä. Tämä portti ei siirry koskaan itsestään: jos se on varattu, DevSpace ei käynnisty ja ilmoittaa ohjelman, joka sitä käyttää. Ikkuna ja konsoli näyttävät tunnelin portin.
- **DevSpacen omat salaisuudet on estetty.** Tiedostoa `devspace.toml` ja sen kaikkia kopioita (esimerkiksi `devspace.toml.bak-...`), kansiota `.devspace-state` ja tiedostoa `cloudflare-tunnel.json` ei voi lukea tai muuttaa tiedostotyökaluilla missään kansiossa eikä missään käyttötilassa.
- **Salaisen polun poistaminen käytöstä** tunnelin ollessa määritettynä vaatii vahvistuksen, ja ikkuna näyttää punaisen varoituksen niin kauan kuin se pysyy pois käytöstä.
- **Komennot suoritetaan sinun nimissäsi.** Työkalu `bash` suorittaa komennot Windows-tilisi oikeuksilla. Yhdistä vain tekoälysovelluksia, joihin luotat, ja seuraa lokia.
- **Vain paikallinen.** Kun `provider = 'off'`, mikään ei ole saavutettavissa ulkopuolelta; palvelin kuuntelee osoitetta `127.0.0.1`.

## Päivitykset

**Asetukset → Päivitykset → Tarkista päivitykset** tarkistaa tämän arkiston [GitHub-julkaisut](https://github.com/snakex21/devspace-go/releases). Kun "Tarkista DevSpacen käynnistyessä (enintään kerran päivässä)" on käytössä (oletus), se tarkistaa enintään kerran päivässä ja ainoastaan ilmoittaa asiasta; mitään ei asenneta ilman napsautustasi.

**Lataa ja asenna** lataa tiedostot `devspace-gui.exe`, `devspace.exe` ja `SHA256SUMS` ja tarkistaa molemmat tiedostot tarkistesummia vasten. Jos jokin summa ei täsmää, mitään ei muuteta. Muuten DevSpace sulkeutuu, korvaa tiedostonsa, säilyttää edelliset tiedostot nimellä `.old` ja käynnistyy uudelleen. **Mitä uutta** näyttää julkaisutiedot. **Palauta edellinen versio** palauttaa `.old`-tiedostot.

Tiedostoa `devspace.toml` ja kansiota `.devspace-state` ei muuteta päivityksessä. Linuxilla ja macOS:llä ei ole automaattista päivitystä: lataa uusi paketti osoitteesta Releases.

## Vianmääritys

| Ongelma | Mitä tehdä |
|---|---|
| "Port 7676 is in use" | Toinen ohjelma käyttää porttia. Ikkuna kertoo, mikä; valitse kohdassa Asetukset toinen portti tai sulje toinen ohjelma. Jos kyseessä on toinen DevSpace, käytä Ota haltuun. |
| Tunneli ei käynnisty | Tarkista loki (suodatin Yhteys). ngrokin kohdalla: onko `ngrok.exe` kansiossa `tools`, onko authtoken tallennettu, onko verkkotunnus oikein? DevSpace kokeilee silloin seuraavaa tunnelia. |
| Tekoälysovellus ei pysty yhdistämään | Kopioi osoite uudelleen (sen täytyy päättyä salaiseen polkuun), tarkista että tila on "Käynnissä" ja että tunneli näyttää "ngrok — käynnissä". Satunnaisella tunnelilla osoite vaihtuu joka käynnistyksellä. |
| Osoite vaihtui uudelleenkäynnistyksen jälkeen | Käytä vakaata tunnelia: ngrokia staattisella verkkotunnuksella tai pysyvää Cloudflare-osoitetta. |
| Asetukset menivät sekaisin | Asetukset → Palauta → Palauta oletusasetukset. Vanha tiedosto jää tiedostoksi `devspace.toml.bak-...`. |
| DevSpace kaatui | Se käynnistyy itsestään uudelleen ja näyttää seuraavalla kerralla lyhyen raportin. Koko loki on kansiossa `.devspace-state\logs`. |

## Rakentaminen lähdekoodista

DevSpace 3 on kirjoitettu kielellä [Zig](https://ziglang.org) 0.15.2 eikä sillä ole muita riippuvuuksia.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` suorittaa lukitun kääntäjän kansiosta `tools\` (katso [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- ja kestävyystestit ovat kansiossa `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ja [docs/RESILIENCE.md](../docs/RESILIENCE.md) kuvaavat suunnittelun ja testitulokset.

Versiot ennen 3.0:aa on kirjoitettu Go-kielellä. Tuo koodi on git-historiassa (tagi tai commit ennen siirtymää); DevSpace 3 lukee vanhan tiedoston `.devspace\config.json` kerran ja kirjoittaa siitä tiedoston `devspace.toml`.

Katso mukana tulevien osien lisenssit tiedostosta [NOTICE.md](../NOTICE.md).
