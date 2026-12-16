# DevSpace

[English](../README.md) · [Polski](pl.md) · [altre lingue](../README.md)

**Fate lavorare ChatGPT, Claude o un'altra app AI sui progetti del vostro computer Windows.**

DevSpace è un piccolo server MCP locale per Windows. La vostra app AI si collega a esso tramite un tunnel pubblico e può quindi leggere, cercare, modificare ed eseguire codice nelle vostre cartelle locali. I file restano sul vostro computer e nulla viene caricato su un servizio aggiuntivo: DevSpace si limita ad aprire il tunnel e a rispondere alle richieste dell'app AI.

![Finestra di DevSpace, in esecuzione](../docs/img/en-overview-dark.png)

## Indice

- [Avvio rapido](#avvio-rapido)
- [La finestra](#la-finestra)
- [Impostazioni](#impostazioni)
- [Tunnel e il loro ordine](#tunnel-e-il-loro-ordine)
- [Collegare ChatGPT, Claude e Gemini](#collegare-chatgpt-claude-e-gemini)
- [Cosa può fare l'AI](#cosa-può-fare-lai)
- [Sicurezza](#sicurezza)
- [Aggiornamenti](#aggiornamenti)
- [Risoluzione dei problemi](#risoluzione-dei-problemi)
- [Compilazione dal codice sorgente](#compilazione-dal-codice-sorgente)

## Avvio rapido

1. Scaricate `devspace-gui.exe` da [Releases](https://github.com/snakex21/devspace-go/releases) e mettetelo in una cartella dedicata, per esempio `C:\DevSpace`. `devspace.exe` è lo stesso server senza finestra, per la console.
2. Per un indirizzo pubblico stabile, ottenete un account gratuito su [ngrok](https://ngrok.com). Mettete `ngrok.exe` in una cartella `tools` accanto a DevSpace, eseguite una volta `ngrok config add-authtoken <your token>` e copiate il vostro dominio statico gratuito (per esempio `name.ngrok-free.app`) dalla dashboard di ngrok.
3. Fate doppio clic su `devspace-gui.exe`. Al primo avvio scrive accanto a sé un file `devspace.toml` commentato e avvia il server e il tunnel.
4. In **Impostazioni** aggiungete le cartelle dei vostri progetti e incollate il dominio ngrok, poi fate clic su **Salva** e su **Riavvia**.
5. Fate clic su **Copia** accanto a "Indirizzo del server MCP" e aggiungete quell'indirizzo nella vostra app AI (vedi [Collegamento](#collegare-chatgpt-claude-e-gemini)).

Non servono né un programma di installazione né la riga di comando. Tutte le impostazioni si trovano nella finestra e in `devspace.toml`; le due sono sempre sincronizzate.

## La finestra

**Panoramica** mostra:

- il **Indirizzo del server MCP**: l'indirizzo pubblico con il percorso segreto. È nascosto finché non fate clic su **Mostra**; **Copia** lo copia;
- il **Tunnel** in uso e il suo stato;
- il **Indirizzo locale** (`http://127.0.0.1:7676/mcp`) e il file delle impostazioni;
- **Avvia**, **Ferma** e **Riavvia**, e **Come connettersi?**;
- il **Registro**: una riga per ogni chiamata di strumento fatta dall'AI (cosa, dove, il risultato e l'ora), oltre ai messaggi di connessione e agli errori. Filtratelo con Tutto / Strumenti / Connessione / Errori, oppure cercatelo.

![Come collegarsi](../docs/img/en-help.png)

Se un altro DevSpace è già in esecuzione sulla stessa porta (per esempio la versione da console), la finestra lo segnala e propone **Prendi il controllo** o **Solo visualizzazione**.

DevSpace può avviarsi con Windows (un collegamento nella vostra cartella Esecuzione automatica) e può restare nell'area di notifica. L'icona nell'area di notifica mostra lo stato, e il suo menu contiene Mostra, Copia indirizzo, Riavvia e Esci.

## Impostazioni

![Impostazioni](../docs/img/en-settings-dark.png)

| Sezione | Cosa impostate |
|---|---|
| Indirizzo locale | Indirizzo di ascolto (`127.0.0.1` = solo questo computer, consigliato) e porta (predefinita `7676`). |
| Cartelle | Cartelle dei progetti che l'AI può aprire; la prima è quella predefinita. **Accesso al di fuori del progetto**: Intero computer (predefinita), Cartelle elencate oppure Solo progetto. |
| Aspetto e lingua | 48 lingue (o la lingua di Windows), tema Chiaro, Scuro o Di sistema, livello di dettaglio del log. |
| Avvia | Avvio di server e tunnel all'apertura della finestra (predefinito attivo); avvio con Windows; icona nell'area di notifica. |
| Tunnel | Ordine dei tunnel, dominio ngrok e percorso di `ngrok.exe`, indirizzo Cloudflare permanente e il suo token, percorso segreto. |
| Aggiornamenti | Controlla aggiornamenti, e se controllare all'avvio (al massimo una volta al giorno). |
| Ripristina | **Ripristina impostazioni predefinite**: il file attuale viene conservato come `devspace.toml.bak-<date-time>`, e il percorso segreto resta invariato a meno che non ne chiediate uno nuovo. Ogni sezione ha anche il proprio collegamento **Ripristina predefiniti**. |

Le modifiche si salvano con **Salva**. Alcune (porta, tunnel) si applicano dopo **Riavvia**; la finestra vi avvisa quando serve.

## Tunnel e il loro ordine

L'app AI funziona nel cloud, quindi ha bisogno di un indirizzo HTTPS pubblico che porti al vostro computer. DevSpace prova i tunnel dall'alto dell'elenco e usa il primo che funziona:

![Ordine dei tunnel](../docs/img/en-tunnels-dark.png)

| Tunnel | Indirizzo | Cosa richiede |
|---|---|---|
| Indirizzo Cloudflare permanente | Il vostro hostname, non cambia mai | Un dominio su Cloudflare e un token del tunnel da Cloudflare Zero Trust; `cloudflared.exe` nella cartella `tools`. |
| **ngrok (consigliato)** | Il vostro dominio statico gratuito, non cambia mai | Un account ngrok gratuito, `ngrok.exe` nella cartella `tools`, l'authtoken salvato con `ngrok config add-authtoken` e il dominio in Impostazioni. |
| Tunnel Cloudflare rapido | Casuale, nuovo a ogni avvio | `cloudflared.exe` nella cartella `tools`. Nessun account. |
| pinggy | Casuale, nuovo a ogni avvio | `ssh.exe` (integrato in Windows). Nessun account; le sessioni gratuite hanno una durata limitata. |

Un indirizzo stabile è importante: con uno casuale dovete incollare il nuovo indirizzo nell'app AI dopo ogni riavvio. Per questo ngrok con un dominio statico gratuito è la scelta consigliata. Deselezionate un tunnel per saltarlo, usate le frecce per cambiare l'ordine, oppure impostate `provider = 'off'` in `devspace.toml` per tenere DevSpace solo in locale.

Quando il tunnel cade (sospensione, cambio di rete, limite del fornitore), DevSpace se ne accorge e si riconnette, passando al tunnel successivo se necessario.

## Collegare ChatGPT, Claude e Gemini

Copiate il **Indirizzo del server MCP** dalla finestra. Ha un aspetto simile a `https://name.ngrok-free.app/mcp/<secret>`. Aggiungetelo alla vostra app AI come server MCP remoto. DevSpace usa il trasporto Streamable HTTP e non richiede accesso (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → attivate Developer mode, poi Create → incollate l'indirizzo → Authentication: none.
- **Claude** (claude.ai o l'app desktop): Settings → Connectors → Add custom connector → incollate l'indirizzo.
- **Gemini**: la Gemini CLI si collega ai server MCP (`"httpUrl"` nel suo file `settings.json`). L'app web Gemini non aveva connettori personalizzati al momento della stesura.

I nomi dei menu nelle app AI possono variare in base alla versione e alla lingua.

DevSpace è stato testato con ChatGPT. Claude e Gemini seguono lo stesso standard MCP, ma non sono ancora stati testati con DevSpace.

## Cosa può fare l'AI

L'AI apre una delle cartelle dei vostri progetti come area di lavoro e poi usa questi strumenti:

| Strumento | Cosa fa |
|---|---|
| `open_workspace`, `open_default_workspace` | Apre una cartella di progetto (e legge il suo `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Legge i file, li scrive, modifica parti di essi. |
| `mkdir`, `move`, `ls` | Crea cartelle, sposta o rinomina, elenca. |
| `grep`, `glob` | Cerca nei contenuti e nei nomi dei file. |
| `bash`, `bash_jobs` | Esegue comandi (PowerShell per impostazione predefinita; cmd, pwsh o bash se scegliete), anche quelli lunghi in background, che potete fermare dalla finestra. |

## Sicurezza

- **Il percorso segreto.** L'indirizzo pubblico termina con `/mcp/<secret>`. Le richieste attraverso il tunnel senza di esso ricevono `404`. Tiene lontani gli estranei che trovano l'indirizzo del vostro tunnel. Trattate l'indirizzo completo come una password. Se viene divulgato, fate clic su **Genera nuovo** in Impostazioni e incollate il nuovo indirizzo nell'app AI.
- **L'accesso a tutto il disco è predefinito.** Con "Intero computer", l'AI può leggere e scrivere in qualsiasi cartella dei vostri dischi, non solo nel progetto aperto. Gli archivi di credenziali (chiavi SSH, password del browser e simili) e le impostazioni di DevSpace stesso sono sempre bloccati. Per limitare l'accesso, scegliete **Cartelle elencate** o **Solo progetto**. Ogni accesso al di fuori del progetto viene registrato in `.devspace-state\outside-access.log`.
- **I comandi vengono eseguiti con il vostro account.** Lo strumento `bash` esegue i comandi con i diritti del vostro account Windows. Collegate solo app AI di cui vi fidate e controllate il log.
- **Solo locale.** Con `provider = 'off'`, nulla è raggiungibile dall'esterno; il server ascolta su `127.0.0.1`.

## Aggiornamenti

**Impostazioni → Aggiornamenti → Controlla aggiornamenti** controlla le [release GitHub](https://github.com/snakex21/devspace-go/releases) di questo repository. Con "Controlla all'avvio di DevSpace (al massimo una volta al giorno)" attivo (predefinito), controlla al massimo una volta al giorno e si limita a segnalarlo; nulla viene installato senza il vostro clic.

**Scarica e installa** scarica `devspace-gui.exe`, `devspace.exe` e `SHA256SUMS`, e verifica entrambi i file rispetto alle somme. Se una somma non corrisponde, non cambia nulla. Poi DevSpace si chiude, sostituisce i propri file, conserva i precedenti come `.old` e si riavvia. **Novità** mostra le note di rilascio. **Ripristina la versione precedente** ripristina i file `.old`.

Il vostro `devspace.toml` e la cartella `.devspace-state` non vengono toccati da un aggiornamento.

## Risoluzione dei problemi

| Problema | Cosa fare |
|---|---|
| "Port 7676 is in use" | Un altro programma usa la porta. La finestra ne indica il nome; scegliete un'altra porta in Impostazioni, oppure chiudete l'altro programma. Se si tratta di un altro DevSpace, usate Prendi il controllo. |
| Il tunnel non si avvia | Controllate il log (filtro Connessione). Per ngrok: `ngrok.exe` è nella cartella `tools`, l'authtoken è salvato, il dominio è corretto? DevSpace proverà poi il tunnel successivo. |
| L'app AI non riesce a collegarsi | Copiate di nuovo l'indirizzo (deve terminare con il vostro percorso segreto), verificate che lo stato sia "In esecuzione" e che il tunnel mostri "ngrok — attivo". Con un tunnel casuale l'indirizzo cambia a ogni avvio. |
| L'indirizzo è cambiato dopo un riavvio | Usate un tunnel stabile: ngrok con un dominio statico, oppure un indirizzo Cloudflare permanente. |
| Le impostazioni sono andate storte | Impostazioni → Ripristina → Ripristina impostazioni predefinite. Il file vecchio resta come `devspace.toml.bak-...`. |
| DevSpace si è bloccato | Si riavvia da solo e la volta successiva mostra un breve rapporto. Il log completo è in `.devspace-state\logs`. |

## Compilazione dal codice sorgente

DevSpace 3 è scritto in [Zig](https://ziglang.org) 0.15.2 e non ha altre dipendenze.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` esegue il compilatore fissato dalla cartella `tools\` (vedi [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). I test della GUI e di resilienza si trovano in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) e [docs/RESILIENCE.md](../docs/RESILIENCE.md) descrivono il progetto e i risultati dei test.

Le versioni precedenti alla 3.0 erano scritte in Go. Quel codice è nella cronologia di git (tag o commit precedente al passaggio); DevSpace 3 legge una volta il vecchio file `.devspace\config.json` e ne scrive `devspace.toml`.

Per le licenze delle parti incluse vedete [NOTICE.md](../NOTICE.md).
