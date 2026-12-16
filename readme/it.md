# DevSpace

**Fai in modo che ChatGPT, Claude o un'altra app AI lavori sui progetti del tuo computer.**

DevSpace è un piccolo server MCP locale per Windows (con finestra) e per Linux e macOS (programma da console, sperimentale). La tua app AI si collega ad esso tramite un tunnel pubblico e può quindi leggere, cercare, modificare ed eseguire codice nelle tue cartelle locali. I file restano sul tuo computer e nulla viene caricato su un servizio aggiuntivo: DevSpace si limita ad aprire il tunnel e a rispondere alle richieste dell'app AI.

![Finestra di DevSpace, in esecuzione](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [altre lingue](../README.md)

## Indice

- [Avvio rapido](#avvio-rapido)
- [Linux e macOS (sperimentale)](#linux-e-macos-sperimentale)
- [Aggiornamento da DevSpace 2.x](#aggiornamento-da-devspace-2x)
- [La finestra](#la-finestra)
- [Impostazioni](#impostazioni)
- [Tunnel e il loro ordine](#tunnel-e-il-loro-ordine)
- [Collegamento a ChatGPT, Claude e Gemini](#collegamento-a-chatgpt-claude-e-gemini)
- [Cosa può fare l'AI](#cosa-può-fare-lai)
- [Sicurezza](#sicurezza)
- [Aggiornamenti](#aggiornamenti)
- [Risoluzione dei problemi](#risoluzione-dei-problemi)
- [Compilazione dal codice sorgente](#compilazione-dal-codice-sorgente)

## Avvio rapido

1. Scarica `devspace-gui.exe` da [Releases](https://github.com/snakex21/devspace-go/releases) e mettilo in una cartella dedicata, ad esempio `C:\DevSpace`. `devspace.exe` è lo stesso server senza finestra, per la console.
2. Per un indirizzo pubblico stabile, ottieni un account gratuito su [ngrok](https://ngrok.com). Metti `ngrok.exe` in una cartella `tools` accanto a DevSpace, esegui una volta `ngrok config add-authtoken <your token>` e copia il tuo dominio statico gratuito (ad esempio `name.ngrok-free.app`) dalla dashboard di ngrok.
3. Fai doppio clic su `devspace-gui.exe`. Al primo avvio scrive accanto a sé un file `devspace.toml` commentato e avvia il server e il tunnel.
4. In **Impostazioni** aggiungi le cartelle dei tuoi progetti e incolla il dominio ngrok, poi fai clic su **Salva** e **Riavvia**.
5. Fai clic su **Copia** accanto a "Indirizzo del server MCP" e aggiungi quell'indirizzo nella tua app AI (vedi [Collegamento](#collegamento-a-chatgpt-claude-e-gemini)).

Non serve un programma di installazione né la riga di comando. Tutte le impostazioni si trovano nella finestra e nel file `devspace.toml`; restano sincronizzate.

## Linux e macOS (sperimentale)

Dalla 3.1 ogni release contiene anche pacchetti da console: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) e `devspace-macos-x64.tar.gz` (Intel). È lo stesso server, con gli stessi strumenti e tunnel di `devspace.exe`, ma senza finestra: le impostazioni si trovano in `devspace.toml`. Questi pacchetti vengono costruiti e testati automaticamente su GitHub, ma finora sono stati usati poco su computer reali, quindi segnala i problemi.

1. Scarica il pacchetto per il tuo sistema e `SHA256SUMS` da [Releases](https://github.com/snakex21/devspace-go/releases), verificalo (`sha256sum -c SHA256SUMS --ignore-missing`, su macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) e decompressilo: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` e, se lo strumento di decompressione ha perso i permessi, `chmod +x devspace`. Su macOS il programma non è notarizzato; se macOS non vuole aprirlo, esegui `xattr -d com.apple.quarantine devspace` (solo per un file di cui hai verificato la somma).
3. Esegui `./devspace`. Al primo avvio scrive un `devspace.toml` commentato in `~/.config/devspace/` su Linux (`$XDG_CONFIG_HOME/devspace` se impostato) oppure in `~/Library/Application Support/DevSpace/` su macOS, con il suo stato in `.devspace-state` accanto, e avvia il server e il tunnel. Per una configurazione portatile, metti un `devspace.toml` accanto al programma: in tal caso viene usata quella cartella. `--config FILE` sceglie un altro file.
4. Programmi di tunnel: installa `ngrok` o `cloudflared` (nel tuo `PATH`) oppure mettili in una cartella `tools` accanto al programma o accanto a `devspace.toml`; pinggy usa `ssh` (OpenSSH).
5. Modifica `devspace.toml` (cartelle dei progetti in `[workspaces]`, il dominio ngrok in `[tunnel.ngrok]`), poi ferma DevSpace con Ctrl+C e riavvialo. Copia l'indirizzo del server MCP dal riquadro della console e incollalo nella tua app AI (vedi [Collegamento](#collegamento-a-chatgpt-claude-e-gemini)).

Cosa cambia rispetto a Windows:

- Lo strumento `bash` esegue la tua shell di login `bash -l` (o `sh` se non c'è bash); PowerShell 7 (`pwsh`) con `shell = 'powershell'`.
- L'accesso completo blocca anche i portachiavi (`~/Library/Keychains`, `~/.local/share/keyrings`), i profili dei browser e la cartella delle impostazioni di DevSpace. `devspace.toml` e i file di stato sono leggibili solo da te.
- Quando un comando viene fermato, vengono fermati anche tutti i processi che ha avviato, tranne i programmi che lasciano di proposito la sua sessione (demoni, `setsid`).
- Nessun aggiornamento automatico: scarica il nuovo pacchetto e sostituisci il programma.
- L'avvio insieme al sistema non è integrato. Se lo vuoi, usa un servizio utente systemd su Linux (`~/.config/systemd/user/devspace.service` con `ExecStart=/percorso/di/devspace` e `Restart=on-failure`, poi `systemctl --user enable --now devspace`) oppure un LaunchAgent con `KeepAlive` su macOS.

## Aggiornamento da DevSpace 2.x

**DevSpace 3.0.0 era solo per Windows.** Dalla 3.1, Linux e macOS hanno i pacchetti da console descritti sopra (sperimentali); puoi anche continuare a usare DevSpace 2.x lì.

1. Chiudi DevSpace 2.x.
2. Metti `devspace-gui.exe` (e `devspace.exe` se usi la console) nella cartella del vecchio DevSpace, oppure in una nuova cartella, e fai doppio clic su `devspace-gui.exe`.
3. **Incolla il nuovo indirizzo nella tua app AI.** DevSpace 2.x non aveva un percorso segreto, quindi l'indirizzo nella tua app AI termina con `/mcp` e non funzionerà più attraverso il tunnel. Copia il nuovo **Indirizzo del server MCP** dalla finestra (termina con `/mcp/<secret>`) e sostituisci il vecchio indirizzo nell'app AI: rimuovi il vecchio connettore e aggiungine uno nuovo con questo indirizzo.

Le tue impostazioni vengono riprese: al primo avvio DevSpace 3 legge una volta il vecchio file `.devspace\config.json` (cartelle, porta, modalità di accesso, tunnel, dominio ngrok) e scrive `devspace.toml`. La cartella `tools` (`ngrok.exe`, `cloudflared.exe`) viene usata come prima. Se usi un indirizzo Cloudflare permanente, indirizzalo alla nuova porta del tunnel (vedi [Tunnel](#tunnel-e-il-loro-ordine)).

## La finestra

**Panoramica** mostra:

- il **Indirizzo del server MCP**: l'indirizzo pubblico con il percorso segreto. È nascosto finché non fai clic su **Mostra**; **Copia** lo copia;
- il **Tunnel** in uso e il suo stato;
- il **Indirizzo locale** (`http://127.0.0.1:7676/mcp`) e il file delle impostazioni;
- **Avvia**, **Ferma** e **Riavvia**, e **Come connettersi?**;
- il **Registro**: una riga per ogni chiamata di strumento fatta dall'AI (cosa, dove, il risultato e l'ora), più messaggi di connessione ed errori. Filtralo con Tutto / Strumenti / Connessione / Errori, oppure cercalo.

![Come collegarsi](../docs/img/en-help.png)

Se un altro DevSpace è già in esecuzione sulla stessa porta (ad esempio la versione per console), la finestra lo segnala e offre **Prendi il controllo** o **Solo visualizzazione**.

DevSpace può avviarsi insieme a Windows (un collegamento nella cartella Startup) e può restare nell'area di notifica. L'icona nella barra mostra lo stato, e il suo menu contiene Mostra, Copia indirizzo, Riavvia e Esci.

## Impostazioni

![Impostazioni](../docs/img/en-settings-dark.png)

| Sezione | Cosa imposti |
|---|---|
| Indirizzo locale | Indirizzo di ascolto (`127.0.0.1` = solo questo computer, consigliato) e porta (predefinita `7676`). |
| Cartelle | Cartelle di progetto che l'AI può aprire; la prima è quella predefinita. **Accesso al di fuori del progetto**: Intero computer (predefinita), Cartelle elencate o Solo progetto. |
| Aspetto e lingua | 47 lingue (o la lingua di Windows), tema Chiaro, Scuro o Di sistema, livello di dettaglio del log. |
| Avvia | Avvia server e tunnel all'apertura della finestra (predefinito attivo); avvio con Windows; tieni l'icona nell'area di notifica. |
| Tunnel | L'ordine dei tunnel, il dominio ngrok e il percorso di `ngrok.exe`, un indirizzo Cloudflare permanente e il suo token, il percorso segreto. |
| Aggiornamenti | Controlla aggiornamenti e se controllare all'avvio (al massimo una volta al giorno). |
| Ripristina | **Ripristina impostazioni predefinite**: il file attuale viene conservato come `devspace.toml.bak-<data-ora>`, e il percorso segreto resta invariato a meno che non ne chieda uno nuovo. Ogni sezione ha anche un proprio collegamento **Ripristina predefiniti**. |

Le modifiche si salvano con **Salva**. Alcune (porta, tunnel) si applicano dopo **Riavvia**; la finestra ti avvisa quando serve.

## Tunnel e il loro ordine

L'app AI viene eseguita nel cloud, quindi ha bisogno di un indirizzo HTTPS pubblico che porti al tuo computer. DevSpace prova i tunnel dall'inizio dell'elenco e usa il primo che funziona:

![Ordine dei tunnel](../docs/img/en-tunnels-dark.png)

| Tunnel | Indirizzo | Cosa serve |
|---|---|---|
| Indirizzo Cloudflare permanente | Il tuo hostname, non cambia mai | Un dominio su Cloudflare e un token del tunnel da Cloudflare Zero Trust; `cloudflared.exe` in `tools`. In Cloudflare imposta il servizio del tunnel su `http://127.0.0.1:7677` (porta locale + 1). |
| **ngrok (consigliato)** | Il tuo dominio statico gratuito, non cambia mai | Un account ngrok gratuito, `ngrok.exe` in `tools`, l'authtoken salvato con `ngrok config add-authtoken`, e il dominio in Impostazioni. |
| Tunnel Cloudflare rapido | Casuale, nuovo a ogni avvio | `cloudflared.exe` in `tools`. Nessun account. |
| pinggy | Casuale, nuovo a ogni avvio | `ssh.exe` (incluso in Windows). Nessun account; le sessioni gratuite hanno una durata limitata. |

Un indirizzo stabile è importante: con uno casuale devi incollare il nuovo indirizzo nell'app AI dopo ogni riavvio. Per questo ngrok con un dominio statico gratuito è la scelta consigliata. Deseleziona un tunnel per saltarlo, usa le frecce per cambiare l'ordine, oppure imposta `provider = 'off'` in `devspace.toml` per tenere DevSpace solo in locale.

Quando il tunnel cade (sospensione, cambio di rete, limite del provider), DevSpace se ne accorge e si riconnette, passando al tunnel successivo se necessario.

## Collegamento a ChatGPT, Claude e Gemini

Copia il **Indirizzo del server MCP** dalla finestra. Ha l'aspetto di `https://name.ngrok-free.app/mcp/<secret>`. Aggiungilo alla tua app AI come server MCP remoto. DevSpace usa il trasporto Streamable HTTP e non richiede accesso (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → attiva Developer mode, poi Create → incolla l'indirizzo → Authentication: none.
- **Claude** (claude.ai o app desktop): Settings → Connectors → Add custom connector → incolla l'indirizzo.
- **Gemini**: Gemini CLI si collega ai server MCP (`"httpUrl"` nel suo `settings.json`). L'app web di Gemini non aveva connettori personalizzati al momento della stesura.

I nomi dei menu nelle app AI possono variare in base alla versione e alla lingua.

DevSpace è stato testato con ChatGPT. Claude e Gemini seguono lo stesso standard MCP ma non sono ancora stati testati con DevSpace.

## Cosa può fare l'AI

L'AI apre una delle tue cartelle di progetto come spazio di lavoro, poi usa questi strumenti:

| Strumento | Cosa fa |
|---|---|
| `open_workspace`, `open_default_workspace` | Apre una cartella di progetto (e legge il suo `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Legge i file, li scrive, ne modifica parti. |
| `mkdir`, `move`, `ls` | Crea cartelle, sposta o rinomina, elenca. |
| `grep`, `glob` | Cerca nei contenuti e nei nomi dei file. |
| `bash`, `bash_jobs` | Esegue comandi (PowerShell per impostazione predefinita; cmd, pwsh o bash se scegli), anche quelli lunghi in background, che puoi fermare dalla finestra. |

## Sicurezza

- **Il percorso segreto.** L'indirizzo pubblico termina con `/mcp/<secret>`. Le richieste attraverso il tunnel senza di esso ricevono `404`. Impedisce agli estranei che trovano il tuo indirizzo del tunnel di accedere. Tratta l'indirizzo completo come una password. Se trapela, fai clic su **Genera nuovo** in Impostazioni e incolla il nuovo indirizzo nell'app AI.
- **L'accesso a tutto il disco è l'impostazione predefinita.** Con "Intero computer" l'AI può leggere e scrivere qualsiasi cartella dei tuoi dischi, non solo il progetto aperto. Gli archivi di credenziali (chiavi SSH, password del browser e simili) e le impostazioni di DevSpace stesso sono sempre bloccati. Per limitare l'accesso, scegli **Cartelle elencate** o **Solo progetto**. Ogni accesso fuori dal progetto viene registrato in `.devspace-state\outside-access.log`. Significa anche che l'AI può modificare i programmi che DevSpace avvia (ad esempio `tools\ngrok.exe`) ed eseguire comandi con i diritti del tuo account, quindi usalo solo con app AI e chat di cui ti fidi.
- **Il traffico del tunnel ha una porta propria.** I tunnel inoltrano a una porta separata su `127.0.0.1` (porta locale + 1, predefinita `7677`). Tutto ciò che arriva lì è considerato proveniente da Internet e richiede il percorso segreto, qualunque cosa dicano le sue intestazioni. La porta locale risponde solo ai programmi di questo computer; le richieste dei programmi di tunnel, con intestazioni di inoltro o con un'intestazione `Host` ripetuta, vengono rifiutate o trattate come remote. Questa porta non si sposta mai da sola: se è occupata, DevSpace non si avvia e indica il programma che la sta usando. La finestra e la console mostrano la porta del tunnel.
- **I segreti di DevSpace sono bloccati.** `devspace.toml` e ogni sua copia (ad esempio `devspace.toml.bak-...`), la cartella `.devspace-state` e `cloudflare-tunnel.json` non possono essere letti o modificati con gli strumenti per i file, in qualsiasi cartella e in qualsiasi modalità di accesso.
- **Disattivare il percorso segreto** con un tunnel configurato richiede conferma, e la finestra mostra un avviso rosso finché resta disattivato.
- **I comandi vengono eseguiti come te.** Lo strumento `bash` esegue i comandi con i diritti del tuo account Windows. Collega solo app AI di cui ti fidi, e controlla il log.
- **Solo locale.** Con `provider = 'off'` non è raggiungibile nulla dall'esterno; il server ascolta su `127.0.0.1`.

## Aggiornamenti

**Impostazioni → Aggiornamenti → Controlla aggiornamenti** controlla le [release GitHub](https://github.com/snakex21/devspace-go/releases) di questo repository. Con "Controlla all'avvio di DevSpace (al massimo una volta al giorno)" attivo (predefinito), controlla al massimo una volta al giorno e si limita a segnalare; nulla viene installato senza il tuo clic.

**Scarica e installa** scarica `devspace-gui.exe`, `devspace.exe` e `SHA256SUMS`, e verifica i due file con le somme. Se una somma non corrisponde, non cambia nulla. Altrimenti DevSpace si chiude, sostituisce i suoi file, conserva i precedenti come `.old` e si riavvia. **Novità** mostra le note di rilascio. **Ripristina la versione precedente** ripristina i file `.old`.

Il tuo `devspace.toml` e la cartella `.devspace-state` non vengono toccati da un aggiornamento. Su Linux e macOS non c'è aggiornamento automatico: scarica il nuovo pacchetto da Releases.

## Risoluzione dei problemi

| Problema | Cosa fare |
|---|---|
| "Port 7676 is in use" | Un altro programma usa la porta. La finestra ne indica il nome; scegli un'altra porta in Impostazioni, oppure chiudi l'altro programma. Se è un altro DevSpace, usa Prendi il controllo. |
| Il tunnel non si avvia | Controlla il log (filtro Connessione). Per ngrok: `ngrok.exe` è in `tools`, l'authtoken è salvato, il dominio è giusto? DevSpace prova allora il tunnel successivo. |
| L'app AI non riesce a collegarsi | Copia di nuovo l'indirizzo (deve terminare con il tuo percorso segreto), verifica che lo stato sia "In esecuzione" e che il tunnel mostri "ngrok — attivo". Con un tunnel casuale l'indirizzo cambia a ogni avvio. |
| L'indirizzo è cambiato dopo un riavvio | Usa un tunnel stabile: ngrok con un dominio statico, oppure un indirizzo Cloudflare permanente. |
| Le impostazioni si sono rovinate | Impostazioni → Ripristina → Ripristina impostazioni predefinite. Il file vecchio resta come `devspace.toml.bak-...`. |
| DevSpace si è bloccato | Si riavvia da solo e, la volta successiva, mostra un breve rapporto. Il log completo è in `.devspace-state\logs`. |

## Compilazione dal codice sorgente

DevSpace 3 è scritto in [Zig](https://ziglang.org) 0.15.2 e non ha altre dipendenze.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` esegue il compilatore fissato nella cartella `tools\` (vedi [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). La GUI e i test di resilienza si trovano in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) e [docs/RESILIENCE.md](../docs/RESILIENCE.md) descrivono il progetto e i risultati dei test.

Le versioni precedenti alla 3.0 erano scritte in Go. Quel codice è nella cronologia di git (il tag o il commit prima del passaggio); DevSpace 3 legge una volta il vecchio `.devspace\config.json` di quelle versioni e da esso scrive `devspace.toml`.

Per le licenze delle parti incluse vedi [NOTICE.md](../NOTICE.md).
