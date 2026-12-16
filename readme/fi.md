# DevSpace

**Anna ChatGPT:n, Clauden tai jonkin muun tekoälysovelluksen työskennellä oman Windows-tietokoneesi projekteissa.**

DevSpace on pieni paikallinen MCP-palvelin Windowsille. Tekoälysovelluksesi yhdistää siihen julkisen tunnelin kautta, ja sen jälkeen se voi lukea, hakea, muokata ja suorittaa koodia paikallisissa kansioissasi. Tiedostot pysyvät tietokoneellasi, eikä mitään ladata ylimääräiseen palveluun: DevSpace avaa vain tunnelin ja vastaa tekoälysovelluksen pyyntöihin.

![DevSpace-ikkuna käynnissä](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [muut kielet](../README.md)

## Sisällys

- [Pikaopas](#pikaopas)
- [Ikkuna](#ikkuna)
- [Asetukset](#asetukset)
- [Tunnelit ja niiden järjestys](#tunnelit-ja-niiden-järjestys)
- [ChatGPT-, Claude- ja Gemini-yhteys](#chatgpt--claude--ja-gemini-yhteys)
- [Mitä tekoäly voi tehdä](#mitä-tekoäly-voi-tehdä)
- [Turvallisuus](#turvallisuus)
- [Päivitykset](#päivitykset)
- [Vianetsintä](#vianetsintä)
- [Rakentaminen lähdekoodista](#rakentaminen-lähdekoodista)

## Pikaopas

1. Lataa `devspace-gui.exe` sivulta [Releases](https://github.com/snakex21/devspace-go/releases) ja sijoita se omaan kansioonsa, esimerkiksi `C:\DevSpace`. `devspace.exe` on sama palvelin ilman ikkunaa, konsolia varten.
2. Pysyvää julkista osoitetta varten luo ilmainen [ngrok](https://ngrok.com)-tili. Sijoita `ngrok.exe` DevSpacen viereen kansioon `tools`, suorita kerran komento `ngrok config add-authtoken <tunnuksesi>` ja kopioi ngrok-hallintanäkymästä ilmainen kiinteä verkkotunnuksesi (esimerkiksi `name.ngrok-free.app`).
3. Kaksoisnapsauta `devspace-gui.exe`-tiedostoa. Ensimmäisellä käynnistyskerralla se kirjoittaa viereensä kommentoidun `devspace.toml`-tiedoston ja käynnistää palvelimen ja tunnelin.
4. Lisää **Asetukset**-välilehdellä projektikansiosi ja liitä ngrok-verkkotunnus, ja napsauta sitten **Tallenna** ja **Käynnistä uudelleen**.
5. Napsauta **Kopioi** kohdan "MCP-palvelimen osoite" vierestä ja lisää osoite tekoälysovellukseesi (katso [Yhdistäminen](#chatgpt--claude--ja-gemini-yhteys)).

Asennusohjelmaa tai komentoriviä ei tarvita. Kaikki asetukset ovat ikkunassa ja tiedostossa `devspace.toml`; nämä pysyvät synkronoituina.

## Ikkuna

**Yleiskatsaus** näyttää:

- **MCP-palvelimen osoite**: julkisen osoitteen salaisen polun kanssa. Se on piilotettu, kunnes napsautat **Näytä**; **Kopioi** kopioi sen;
- käytössä olevan **Tunneli**-tunnelin ja sen tilan;
- **Paikallinen osoite**-osoitteen (`http://127.0.0.1:7676/mcp`) ja asetustiedoston;
- **Käynnistä**, **Pysäytä** ja **Käynnistä uudelleen**, sekä **Miten yhdistän?**;
- **Loki**: yhden rivin jokaisesta tekoälyn työkalukutsusta (mitä, missä, tulos ja aika), sekä yhteysilmoitukset ja virheet. Suodata sitä valinnoilla Kaikki / Työkalut / Yhteys / Virheet tai hae siitä.

![Näin yhdistät](../docs/img/en-help.png)

Jos samalla portilla on jo käynnissä toinen DevSpace (esimerkiksi konsoliversio), ikkuna ilmoittaa siitä ja tarjoaa **Ota haltuun**- tai **Vain katselu**-vaihtoehdon.

DevSpace voi käynnistyä Windowsin mukana (pikakuvake Käynnistys-kansiossa) ja jäädä ilmoitusalueelle. Ilmoitusalueen kuvake näyttää tilan, ja sen valikossa ovat Näytä, Kopioi osoite, Käynnistä uudelleen ja Lopeta.

## Asetukset

![Asetukset](../docs/img/en-settings-dark.png)

| Osio | Mitä asetat |
|---|---|
| Paikallinen osoite | Kuunteluosoite (`127.0.0.1` = vain tämä tietokone, suositeltu) ja portti (oletus `7676`). |
| Kansiot | Projektikansiot, jotka tekoäly saa avata; ensimmäinen on oletus. **Käyttöoikeus projektin ulkopuolelle**: Koko tietokone (oletus), Valitut kansiot tai Vain projekti. |
| Ulkoasu ja kieli | 48 kieltä (tai Windowsin kieli), teema Vaalea, Tumma tai Järjestelmän, lokin yksityiskohtaisuus. |
| Käynnistä | Palvelimen ja tunnelin käynnistys ikkunan avautuessa (oletuksena päällä); käynnistys Windowsin mukana; kuvakkeen pitäminen ilmoitusalueella. |
| Tunneli | Tunnelien järjestys, ngrok-verkkotunnus ja `ngrok.exe`-polku, pysyvä Cloudflare-osoite ja sen tunnus, salainen polku. |
| Päivitykset | Tarkista päivitykset ja se, tarkistetaanko käynnistyksen yhteydessä (enintään kerran päivässä). |
| Palauta | **Palauta oletusasetukset**: nykyinen tiedosto säilytetään nimellä `devspace.toml.bak-<päivämäärä-aika>`; salainen polku säilyy, ellet pyydä uutta. Jokaisella osiolla on myös oma linkki **Palauta oletukset**. |

Muutokset tallennetaan napsauttamalla **Tallenna**. Osa muutoksista (portti, tunneli) tulee voimaan **Käynnistä uudelleen**-napsautuksen jälkeen; ikkuna kertoo tästä.

## Tunnelit ja niiden järjestys

Tekoälysovellus toimii pilvessä, joten se tarvitsee julkisen HTTPS-osoitteen, joka johtaa tietokoneellesi. DevSpace kokeilee tunneleita listan yläosasta ja käyttää ensimmäistä toimivaa:

![Tunnelien järjestys](../docs/img/en-tunnels-dark.png)

| Tunneli | Osoite | Mitä se vaatii |
|---|---|---|
| Pysyvä Cloudflare-osoite | Oma isäntänimesi, ei muutu koskaan | Verkkotunnus Cloudflaressa ja tunnelin tunnus Cloudflare Zero Trustista; `cloudflared.exe` kansiossa `tools`. |
| **ngrok (suositeltu)** | Ilmainen kiinteä verkkotunnuksesi, ei muutu koskaan | Ilmainen ngrok-tili, `ngrok.exe` kansiossa `tools`, komennolla `ngrok config add-authtoken` tallennettu authtoken ja verkkotunnus kohdassa Asetukset. |
| Nopea Cloudflare-tunneli | Satunnainen, uusi jokaisella käynnistyksellä | `cloudflared.exe` kansiossa `tools`. Ei tiliä. |
| pinggy | Satunnainen, uusi jokaisella käynnistyksellä | `ssh.exe` (sisäänrakennettu Windowsiin). Ei tiliä; ilmaisilla istunnoilla on aikaraja. |

Vakaa osoite on tärkeä: satunnaisen osoitteen kanssa uusi osoite pitää liittää tekoälysovellukseen jokaisen uudelleenkäynnistyksen jälkeen. Siksi suositeltu valinta on ngrok ilmaisella kiinteällä verkkotunnuksella. Ohita tunneli poistamalla sen valinta, muuta järjestystä nuolilla tai aseta `devspace.toml`-tiedostossa `provider = 'off'`, jolloin DevSpace on vain paikallinen.

Kun tunneli katkeaa (lepotila, verkonvaihto, palveluntarjoajan raja), DevSpace huomaa sen ja yhdistää uudelleen tarvittaessa siirtyen seuraavaan tunneliin.

## ChatGPT-, Claude- ja Gemini-yhteys

Kopioi **MCP-palvelimen osoite** ikkunasta. Se näyttää tältä: `https://name.ngrok-free.app/mcp/<secret>`. Lisää se tekoälysovellukseesi etäpalvelimena (MCP). DevSpace käyttää Streamable HTTP -siirtoa eikä vaadi kirjautumista (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ota Developer mode käyttöön, sitten Create → liitä osoite → Authentication: none.
- **Claude** (claude.ai tai työpöytäsovellus): Settings → Connectors → Add custom connector → liitä osoite.
- **Gemini**: Gemini CLI yhdistää MCP-palvelimiin (`"httpUrl"` sen tiedostossa `settings.json`). Gemini-verkkosovelluksessa ei ollut mukautettuja liittimiä tämän kirjoittamisen aikaan.

Valikkojen nimet tekoälysovelluksissa voivat vaihdella version ja kielen mukaan.

DevSpace on testattu ChatGPT:n kanssa. Claude ja Gemini noudattavat samaa MCP-standardia, mutta niitä ei ole vielä testattu DevSpacen kanssa.

## Mitä tekoäly voi tehdä

Tekoäly avaa yhden projektikansioistasi työtilaksi ja käyttää sitten näitä työkaluja:

| Työkalu | Mitä se tekee |
|---|---|
| `open_workspace`, `open_default_workspace` | Avaa projektikansion (ja lukee sen `AGENTS.md`- / `CLAUDE.md`-tiedoston). |
| `read`, `write`, `edit` | Lukee tiedostoja, kirjoittaa niitä ja muuttaa niiden osia. |
| `mkdir`, `move`, `ls` | Luo kansioita, siirtää tai nimeää uudelleen, listaa sisällön. |
| `grep`, `glob` | Hakee sisällöstä ja tiedostonimistä. |
| `bash`, `bash_jobs` | Suorittaa komentoja (oletuksena PowerShell; cmd, pwsh tai bash valinnan mukaan), myös pitkiä taustalla, joita voit pysäyttää ikkunasta. |

## Turvallisuus

- **Salainen polku.** Julkinen osoite päättyy `/mcp/<secret>`-osaan. Tunnelin kautta tulevat pyynnöt ilman sitä saavat vastauksen `404`. Tämä pitää loitolla tuntemattomat, jotka löytävät tunnelin osoitteen. Käsittele koko osoitetta salasanana. Jos se vuotaa, napsauta Asetukset-kohdassa **Luo uusi** ja liitä uusi osoite tekoälysovellukseen.
- **Koko levyn käyttöoikeus on oletus.** Tilassa "Koko tietokone" tekoäly voi lukea ja kirjoittaa mihin tahansa kansioon asemillasi, ei vain avoimessa projektissa. Tunnistetietovarastot (SSH-avaimet, selaimen salasanat ja vastaavat) sekä DevSpacen omat asetukset ovat aina estettyjä. Rajoittaaksesi käyttöoikeutta valitse **Valitut kansiot** tai **Vain projekti**. Jokainen käyttö projektin ulkopuolella kirjataan tiedostoon `.devspace-state\outside-access.log`.
- **Komennot suoritetaan sinun nimissäsi.** `bash`-työkalu suorittaa komennot Windows-tilisi oikeuksilla. Yhdistä vain tekoälysovelluksia, joihin luotat, ja seuraa lokia.
- **Vain paikallinen.** Kun `provider = 'off'`, mikään ei ole tavoitettavissa ulkopuolelta; palvelin kuuntelee osoitteessa `127.0.0.1`.

## Päivitykset

**Asetukset → Päivitykset → Tarkista päivitykset** tarkistaa tämän arkiston [GitHub-julkaisut](https://github.com/snakex21/devspace-go/releases). Kun "Tarkista DevSpacen käynnistyessä (enintään kerran päivässä)" on päällä (oletus), se tarkistaa enintään kerran päivässä ja vain ilmoittaa; mitään ei asenneta ilman napsautustasi.

**Lataa ja asenna** lataa tiedostot `devspace-gui.exe`, `devspace.exe` ja `SHA256SUMS` ja tarkistaa molemmat tiedostot tarkistussummia vasten. Jos summa ei täsmää, mikään ei muutu. Muuten DevSpace sulkeutuu, korvaa tiedostonsa, säilyttää vanhat tiedostot nimellä `.old` ja käynnistyy uudelleen. **Mitä uutta** näyttää julkaisutiedot. **Palauta edellinen versio** palauttaa `.old`-tiedostot.

Päivitys ei muuta tiedostoa `devspace.toml` eikä kansiota `.devspace-state`.

## Vianetsintä

| Ongelma | Mitä tehdä |
|---|---|
| "Port 7676 is in use" | Toinen ohjelma käyttää porttia. Ikkuna kertoo, mikä; valitse toinen portti kohdassa Asetukset tai sulje toinen ohjelma. Jos kyseessä on toinen DevSpace, käytä Ota haltuun. |
| Tunneli ei käynnisty | Tarkista loki (suodatin Yhteys). ngrok-tunnelin kohdalla: onko `ngrok.exe` kansiossa `tools`, onko authtoken tallennettu, onko verkkotunnus oikea? DevSpace kokeilee sitten seuraavaa tunnelia. |
| Tekoälysovellus ei pysty yhdistämään | Kopioi osoite uudelleen (sen on päätyttävä salaiseen polkuusi), tarkista että tila on "Käynnissä" ja että tunneli näyttää "ngrok — käynnissä". Satunnaisella tunnelilla osoite vaihtuu joka käynnistyksellä. |
| Osoite vaihtui uudelleenkäynnistyksen jälkeen | Käytä vakaata tunnelia: ngrokia kiinteällä verkkotunnuksella tai pysyvää Cloudflare-osoitetta. |
| Asetukset menivät sekaisin | Asetukset → Palauta → Palauta oletusasetukset. Vanha tiedosto jää tiedostoksi `devspace.toml.bak-...`. |
| DevSpace kaatui | Se käynnistyy itsestään uudelleen ja näyttää seuraavalla kerralla lyhyen raportin. Koko loki on kansiossa `.devspace-state\logs`. |

## Rakentaminen lähdekoodista

DevSpace 3 on kirjoitettu [Zig](https://ziglang.org)-kielellä versiolla 0.15.2 eikä sillä ole muita riippuvuuksia.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` suorittaa kansiosta `tools\` lukitun kääntäjän (katso [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). GUI- ja kestävyystestit ovat kansiossa `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) ja [docs/RESILIENCE.md](../docs/RESILIENCE.md) kuvaavat suunnittelun ja testitulokset.

Versiot ennen 3.0:aa on kirjoitettu Go-kielellä. Tuo koodi on git-historiassa (tagi tai commit ennen siirtymää); DevSpace 3 lukee vanhan `.devspace\config.json`-tiedoston kerran ja luo siitä `devspace.toml`-tiedoston.

Katso [NOTICE.md](../NOTICE.md) mukana tulevien osien lisenssit.
