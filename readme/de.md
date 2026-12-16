# DevSpace

**Lassen Sie ChatGPT, Claude oder eine andere KI-App in den Projekten auf Ihrem eigenen Computer arbeiten.**

DevSpace ist ein kleiner lokaler MCP-Server für Windows (mit Fenster) und für Linux und macOS (ein Konsolenprogramm, experimentell). Ihre KI-App verbindet sich über einen öffentlichen Tunnel damit und kann dann Code in Ihren lokalen Ordnern lesen, durchsuchen, bearbeiten und ausführen. Die Dateien bleiben auf Ihrem Computer, und es wird nichts in einen zusätzlichen Dienst hochgeladen: DevSpace öffnet nur den Tunnel und beantwortet die Anfragen der KI-App.

![DevSpace-Fenster, läuft](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Andere Sprachen](../README.md)

## Inhalt

- [Schnellstart](#schnellstart)
- [Linux und macOS (experimentell)](#linux-und-macos-experimentell)
- [Upgrade von DevSpace 2.x](#upgrade-von-devspace-2x)
- [Das Fenster](#das-fenster)
- [Einstellungen](#einstellungen)
- [Tunnel und ihre Reihenfolge](#tunnel-und-ihre-reihenfolge)
- [ChatGPT, Claude und Gemini verbinden](#chatgpt-claude-und-gemini-verbinden)
- [Was die KI kann](#was-die-ki-kann)
- [Sicherheit](#sicherheit)
- [Updates](#updates)
- [Fehlerbehebung](#fehlerbehebung)
- [Aus dem Quellcode bauen](#aus-dem-quellcode-bauen)

## Schnellstart

1. Laden Sie `devspace-gui.exe` von [Releases](https://github.com/snakex21/devspace-go/releases) herunter und legen Sie es in einen eigenen Ordner, zum Beispiel `C:\DevSpace`. `devspace.exe` ist derselbe Server ohne Fenster, für eine Konsole.
2. Für eine stabile öffentliche Adresse holen Sie sich ein kostenloses Konto bei [ngrok](https://ngrok.com). Legen Sie `ngrok.exe` in einen Ordner `tools` neben DevSpace, führen Sie einmalig `ngrok config add-authtoken <your token>` aus und kopieren Sie Ihre kostenlose statische Domain (zum Beispiel `name.ngrok-free.app`) aus dem ngrok-Dashboard.
3. Doppelklicken Sie auf `devspace-gui.exe`. Beim ersten Start schreibt es eine kommentierte `devspace.toml` neben sich selbst und startet Server und Tunnel.
4. Fügen Sie unter **Einstellungen** Ihre Projektordner hinzu und tragen Sie die ngrok-Domain ein. Klicken Sie dann auf **Speichern** und **Neu starten**.
5. Klicken Sie neben "MCP-Serveradresse" auf **Kopieren** und fügen Sie diese Adresse in Ihrer KI-App hinzu (siehe [Verbinden](#chatgpt-claude-und-gemini-verbinden)).

Es wird weder ein Installationsprogramm noch eine Kommandozeile benötigt. Alle Einstellungen befinden sich im Fenster und in `devspace.toml`; beide bleiben synchron.

## Linux und macOS (experimentell)

Seit 3.1 gibt es bei jeder Veröffentlichung auch Konsolenpakete: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple Silicon) und `devspace-macos-x64.tar.gz` (Intel). Es ist derselbe Server mit denselben Werkzeugen und Tunneln wie `devspace.exe`, nur ohne Fenster: Die Einstellungen stehen in `devspace.toml`. Diese Pakete werden auf GitHub automatisch gebaut und getestet, wurden aber auf echten Rechnern noch wenig genutzt. Melden Sie deshalb bitte Probleme.

1. Laden Sie das Paket für Ihr System und `SHA256SUMS` von [Releases](https://github.com/snakex21/devspace-go/releases) herunter, prüfen Sie es (`sha256sum -c SHA256SUMS --ignore-missing`, unter macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) und entpacken Sie es: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` und, falls Ihr Entpackprogramm die Berechtigung verloren hat, `chmod +x devspace`. Unter macOS ist das Programm nicht notarisiert; wenn macOS das Öffnen verweigert, führen Sie `xattr -d com.apple.quarantine devspace` aus (nur für eine Datei, deren Prüfsumme Sie kontrolliert haben).
3. Starten Sie `./devspace`. Beim ersten Start schreibt es eine kommentierte `devspace.toml` nach `~/.config/devspace/` unter Linux (`$XDG_CONFIG_HOME/devspace`, falls gesetzt) oder nach `~/Library/Application Support/DevSpace/` unter macOS; der Zustand liegt daneben in `.devspace-state`, und Server und Tunnel starten. Für eine portable Einrichtung legen Sie eine `devspace.toml` neben das Programm: Dann wird dieser Ordner verwendet. `--config FILE` wählt eine andere Datei.
4. Tunnelprogramme: Installieren Sie `ngrok` oder `cloudflared` (in Ihrem `PATH`) oder legen Sie sie in einen Ordner `tools` neben dem Programm oder neben `devspace.toml`; pinggy verwendet `ssh` (OpenSSH).
5. Bearbeiten Sie `devspace.toml` (Projektordner unter `[workspaces]`, die ngrok-Domain unter `[tunnel.ngrok]`), beenden Sie DevSpace dann mit Strg+C und starten Sie es neu. Kopieren Sie die MCP-Serveradresse aus dem Kasten in der Konsole in Ihre KI-App (siehe [Verbinden](#chatgpt-claude-und-gemini-verbinden)).

Was sich von Windows unterscheidet:

- Das Werkzeug `bash` startet Ihre Anmeldeshell `bash -l` (oder `sh`, wenn es kein bash gibt); PowerShell 7 (`pwsh`) bei `shell = 'powershell'`.
- Der Vollzugriff blockiert außerdem die Schlüsselbunde (`~/Library/Keychains`, `~/.local/share/keyrings`), Browserprofile und den Einstellungsordner von DevSpace selbst. `devspace.toml` und die Zustandsdateien sind nur für Sie lesbar.
- Wenn ein Befehl gestoppt wird, wird alles gestoppt, was er gestartet hat, außer Programmen, die absichtlich seine Sitzung verlassen (Daemons, `setsid`).
- Keine automatischen Updates: Laden Sie das neue Paket herunter und ersetzen Sie das Programm.
- Der Start zusammen mit dem System ist nicht eingebaut. Wenn Sie ihn wollen, verwenden Sie unter Linux einen systemd-Benutzerdienst (`~/.config/systemd/user/devspace.service` mit `ExecStart=/path/to/devspace` und `Restart=on-failure`, dann `systemctl --user enable --now devspace`) oder unter macOS einen LaunchAgent mit `KeepAlive`.

## Upgrade von DevSpace 2.x

**DevSpace 3.0.0 war nur für Windows.** Ab 3.1 gibt es für Linux und macOS die oben beschriebenen Konsolenpakete (experimentell); dort können Sie auch weiterhin DevSpace 2.x verwenden.

1. Beenden Sie DevSpace 2.x.
2. Legen Sie `devspace-gui.exe` (und `devspace.exe`, falls Sie die Konsole nutzen) in den Ordner Ihres alten DevSpace oder in einen neuen Ordner und doppelklicken Sie auf `devspace-gui.exe`.
3. **Fügen Sie die neue Adresse in Ihre KI-App ein.** DevSpace 2.x hatte keinen geheimen Pfad, daher endet die Adresse in Ihrer KI-App auf `/mcp` und funktioniert über den Tunnel nicht mehr. Kopieren Sie den neuen **MCP-Serveradresse** aus dem Fenster (er endet auf `/mcp/<secret>`) und ersetzen Sie die alte Adresse in Ihrer KI-App: Entfernen Sie den alten Connector und fügen Sie einen neuen mit dieser Adresse hinzu.

Ihre Einstellungen werden übernommen: Beim ersten Start liest DevSpace 3 die alte Datei `.devspace\config.json` einmalig ein (Ordner, Port, Zugriffsmodus, Tunnel, ngrok-Domain) und schreibt `devspace.toml`. Der Ordner `tools` (`ngrok.exe`, `cloudflared.exe`) wird wie bisher verwendet. Wenn Sie eine dauerhafte Cloudflare-Adresse nutzen, richten Sie sie auf den neuen Tunnelport aus (siehe [Tunnel](#tunnel-und-ihre-reihenfolge)).

## Das Fenster

**Übersicht** zeigt:

- den **MCP-Serveradresse**: die öffentliche Adresse mit dem geheimen Pfad. Sie ist ausgeblendet, bis Sie auf **Anzeigen** klicken; **Kopieren** kopiert sie;
- den verwendeten **Tunnel** und seinen Status;
- das **Lokale Adresse** (`http://127.0.0.1:7676/mcp`) und die Einstellungsdatei;
- **Starten**, **Beenden** und **Neu starten** sowie **Wie verbinde ich mich?**;
- das **Protokoll**: eine Zeile für jeden Werkzeugaufruf der KI (was, wo, das Ergebnis und die Uhrzeit) sowie Verbindungsmeldungen und Fehler. Filtern Sie es mit Alle / Tools / Verbindung / Fehler oder durchsuchen Sie es.

![So verbinden Sie sich](../docs/img/en-help.png)

Läuft bereits ein anderes DevSpace auf demselben Port (zum Beispiel die Konsolenversion), zeigt das Fenster dies an und bietet **Übernehmen** oder **Nur ansehen** an.

DevSpace kann zusammen mit Windows starten (eine Verknüpfung in Ihrem Autostart-Ordner) und im Benachrichtigungsbereich bleiben. Das Symbol im Infobereich zeigt den Status, und sein Menü enthält Anzeigen, Adresse kopieren, Neu starten und Beenden.

## Einstellungen

![Einstellungen](../docs/img/en-settings-dark.png)

| Abschnitt | Was Sie einstellen |
|---|---|
| Lokale Adresse | Lauschadresse (`127.0.0.1` = nur dieser Computer, empfohlen) und Port (Standard `7676`). |
| Ordner | Projektordner, die die KI öffnen darf; der erste ist der Standard. **Zugriff außerhalb des Projekts**: Ganzer Computer (Standard), Aufgeführte Ordner oder Nur Projekt. |
| Darstellung und Sprache | 47 Sprachen (oder die Windows-Sprache), das Design Hell, Dunkel oder System sowie der Detailgrad des Protokolls. |
| Starten | Server und Tunnel beim Öffnen des Fensters starten (Standard: ein); mit Windows starten; das Symbol im Benachrichtigungsbereich behalten. |
| Tunnel | Die Tunnelreihenfolge, die ngrok-Domain und den Pfad zu `ngrok.exe`, eine dauerhafte Cloudflare-Adresse und ihr Token sowie den geheimen Pfad. |
| Updates | Nach Updates suchen und ob beim Start geprüft wird (höchstens einmal pro Tag). |
| Wiederherstellen | **Standardeinstellungen wiederherstellen**: Die aktuelle Datei wird als `devspace.toml.bak-<date-time>` aufbewahrt, und der geheime Pfad bleibt erhalten, außer Sie fordern einen neuen an. Jeder Abschnitt hat außerdem einen eigenen Link **Standardwerte wiederherstellen**. |

Änderungen werden mit **Speichern** gespeichert. Einige davon (Port, Tunnel) gelten erst nach **Neu starten**; das Fenster zeigt Ihnen an, wann das der Fall ist.

## Tunnel und ihre Reihenfolge

Die KI-App läuft in der Cloud, daher braucht sie eine öffentliche HTTPS-Adresse, die zu Ihrem Computer führt. DevSpace probiert die Tunnel von oben nach unten in der Liste aus und verwendet den ersten, der funktioniert:

![Tunnelreihenfolge](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Was er benötigt |
|---|---|---|
| Dauerhafte Cloudflare-Adresse | Ihr eigener Hostname, ändert sich nie | Eine Domain bei Cloudflare und ein Tunnel-Token aus Cloudflare Zero Trust; `cloudflared.exe` in `tools`. Stellen Sie in Cloudflare den Dienst des Tunnels auf `http://127.0.0.1:7677` ein (lokaler Port + 1). |
| **ngrok (empfohlen)** | Ihre kostenlose statische Domain, ändert sich nie | Ein kostenloses ngrok-Konto, `ngrok.exe` in `tools`, das mit `ngrok config add-authtoken` gespeicherte Authtoken und die Domain unter **Einstellungen**. |
| Schneller Cloudflare-Tunnel | Zufällig, bei jedem Start neu | `cloudflared.exe` in `tools`. Kein Konto nötig. |
| pinggy | Zufällig, bei jedem Start neu | `ssh.exe` (in Windows integriert). Kein Konto nötig; kostenlose Sitzungen sind zeitlich begrenzt. |

Eine stabile Adresse ist wichtig: Bei einer zufälligen Adresse müssen Sie nach jedem Neustart die neue Adresse in Ihrer KI-App einfügen. Deshalb ist ngrok mit einer kostenlosen statischen Domain die empfohlene Wahl. Entfernen Sie das Häkchen bei einem Tunnel, um ihn zu überspringen, verwenden Sie die Pfeile, um die Reihenfolge zu ändern, oder setzen Sie `provider = 'off'` in `devspace.toml`, um DevSpace nur lokal zu betreiben.

Wenn der Tunnel abbricht (Ruhezustand, Netzwerkwechsel, Limit des Anbieters), bemerkt DevSpace das, verbindet sich erneut und weicht bei Bedarf auf den nächsten Tunnel aus.

## ChatGPT, Claude und Gemini verbinden

Kopieren Sie den **MCP-Serveradresse** aus dem Fenster. Er sieht so aus: `https://name.ngrok-free.app/mcp/<secret>`. Fügen Sie ihn in Ihrer KI-App als entfernten MCP-Server hinzu. DevSpace verwendet den Streamable-HTTP-Transport und benötigt keine Anmeldung (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → Developer mode einschalten, dann Create → Adresse einfügen → Authentication: none.
- **Claude** (claude.ai oder die Desktop-App): Settings → Connectors → Add custom connector → Adresse einfügen.
- **Gemini**: Die Gemini CLI verbindet sich mit MCP-Servern (`"httpUrl"` in ihrer `settings.json`). Die Gemini-Weboberfläche hatte zum Zeitpunkt der Erstellung keine eigenen Connectors.

Menünamen in den KI-Apps können je nach Version und Sprache abweichen.

DevSpace wurde mit ChatGPT getestet. Claude und Gemini folgen demselben MCP-Standard, wurden aber noch nicht mit DevSpace getestet.

## Was die KI kann

Die KI öffnet einen Ihrer Projektordner als Arbeitsbereich und verwendet dann diese Werkzeuge:

| Werkzeug | Was es tut |
|---|---|
| `open_workspace`, `open_default_workspace` | Öffnet einen Projektordner (und liest dessen `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Liest Dateien, schreibt sie und ändert Teile davon. |
| `mkdir`, `move`, `ls` | Erstellt Ordner, verschiebt oder benennt um, listet Inhalte auf. |
| `grep`, `glob` | Durchsucht Inhalte und Dateinamen. |
| `bash`, `bash_jobs` | Führt Befehle aus (standardmäßig PowerShell; cmd, pwsh oder bash, wenn Sie es wählen), auch lange Befehle im Hintergrund, die Sie im Fenster stoppen können. |

## Sicherheit

- **Der geheime Pfad.** Die öffentliche Adresse endet auf `/mcp/<secret>`. Anfragen über den Tunnel ohne ihn erhalten `404`. So bleiben Fremde, die Ihre Tunneladresse finden, ausgeschlossen. Behandeln Sie die vollständige Adresse wie ein Passwort. Falls sie durchsickert, klicken Sie in **Einstellungen** auf **Neu erzeugen** und fügen Sie die neue Adresse in Ihrer KI-App ein.
- **Vollständiger Datenträgerzugriff ist der Standard.** Im Modus "Ganzer Computer" kann die KI jeden Ordner auf Ihren Laufwerken lesen und beschreiben, nicht nur das geöffnete Projekt. Speicher für Zugangsdaten (SSH-Schlüssel, Browser-Passwörter und Ähnliches) und die eigenen Einstellungen von DevSpace sind immer gesperrt. Um den Zugriff einzuschränken, wählen Sie **Aufgeführte Ordner** oder **Nur Projekt**. Jeder Zugriff außerhalb des Projekts wird in `.devspace-state\outside-access.log` protokolliert. Es bedeutet auch, dass die KI die von DevSpace gestarteten Programme ändern kann (zum Beispiel `tools\ngrok.exe`) und Befehle mit Ihren Benutzerrechten ausführen kann; verwenden Sie ihn daher nur mit KI-Apps und Chats, denen Sie vertrauen.
- **Der Tunnelverkehr hat einen eigenen Port.** Tunnel leiten an einen separaten Port auf `127.0.0.1` weiter (lokaler Port + 1, standardmäßig `7677`). Alles, was dort ankommt, gilt als aus dem Internet kommend und benötigt den geheimen Pfad, unabhängig von seinen Headern. Der lokale Port antwortet nur Programmen auf diesem Computer; Anfragen von Tunnelprogrammen mit Weiterleitungs-Headern oder mit einem wiederholten `Host`-Header werden abgelehnt oder als extern behandelt. Dieser Port wechselt nie von selbst: Ist er belegt, startet DevSpace nicht und nennt das Programm, das ihn verwendet. Das Fenster und die Konsole zeigen den Tunnel-Port.
- **Die eigenen Geheimnisse von DevSpace sind gesperrt.** `devspace.toml` und jede Kopie davon (zum Beispiel `devspace.toml.bak-...`), der Ordner `.devspace-state` und `cloudflare-tunnel.json` können über die Dateiwerkzeuge weder gelesen noch geändert werden, in jedem Ordner und in jedem Zugriffsmodus.
- **Das Abschalten des geheimen Pfads** bei eingerichtetem Tunnel verlangt eine Bestätigung, und das Fenster zeigt so lange eine rote Warnung, wie er ausgeschaltet bleibt.
- **Befehle laufen in Ihrem Namen.** Das Werkzeug `bash` führt Befehle mit den Rechten Ihres Windows-Kontos aus. Verbinden Sie nur KI-Apps, denen Sie vertrauen, und behalten Sie das Protokoll im Blick.
- **Nur lokal.** Mit `provider = 'off'` ist von außen nichts erreichbar; der Server lauscht auf `127.0.0.1`.

## Updates

**Einstellungen → Updates → Nach Updates suchen** sieht in den [GitHub-Releases](https://github.com/snakex21/devspace-go/releases) dieses Repositorys nach. Ist "Beim Start von DevSpace prüfen (höchstens einmal täglich)" eingeschaltet (Standard), prüft es höchstens einmal täglich und teilt Ihnen nur mit, dass es Neuigkeiten gibt; ohne Ihren Klick wird nichts installiert.

**Herunterladen und installieren** lädt `devspace-gui.exe`, `devspace.exe` und `SHA256SUMS` herunter und prüft beide Dateien anhand der Prüfsummen. Stimmt eine Summe nicht, bleibt alles unverändert. Andernfalls beendet sich DevSpace, ersetzt seine Dateien, behält die bisherigen als `.old` und startet neu. **Neuerungen** zeigt die Versionshinweise. **Vorherige Version wiederherstellen** stellt die `.old`-Dateien wieder her.

Ihre `devspace.toml` und der Ordner `.devspace-state` werden durch ein Update nicht verändert. Unter Linux und macOS gibt es keine automatische Aktualisierung: Laden Sie das neue Paket von Releases herunter.

## Fehlerbehebung

| Problem | Was zu tun ist |
|---|---|
| "Port 7676 is in use" | Ein anderes Programm verwendet den Port. Das Fenster nennt es; wählen Sie in Einstellungen einen anderen Port oder schließen Sie das andere Programm. Handelt es sich um ein anderes DevSpace, verwenden Sie Übernehmen. |
| Der Tunnel startet nicht | Prüfen Sie das Protokoll (Filter Verbindung). Bei ngrok: Liegt `ngrok.exe` in `tools`, ist das Authtoken gespeichert, stimmt die Domain? DevSpace versucht dann den nächsten Tunnel. |
| Die KI-App kann sich nicht verbinden | Kopieren Sie die Adresse erneut (sie muss auf Ihren geheimen Pfad enden), prüfen Sie, ob der Status "Läuft" lautet und der Tunnel "ngrok — aktiv" anzeigt. Bei einem zufälligen Tunnel ändert sich die Adresse bei jedem Start. |
| Adresse hat sich nach einem Neustart geändert | Verwenden Sie einen stabilen Tunnel: ngrok mit einer statischen Domain oder eine dauerhafte Cloudflare-Adresse. |
| Die Einstellungen sind durcheinander | Einstellungen → Wiederherstellen → Standardeinstellungen wiederherstellen. Die alte Datei bleibt als `devspace.toml.bak-...` erhalten. |
| DevSpace ist abgestürzt | Es startet selbstständig neu und zeigt beim nächsten Mal einen kurzen Bericht. Das vollständige Protokoll liegt in `.devspace-state\logs`. |

## Aus dem Quellcode bauen

DevSpace 3 ist in [Zig](https://ziglang.org) 0.15.2 geschrieben und hat keine weiteren Abhängigkeiten.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` startet den festgelegten Compiler aus `tools\` (siehe [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Die GUI- und Robustheitstests liegen in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) und [docs/RESILIENCE.md](../docs/RESILIENCE.md) beschreiben das Design und die Testergebnisse.

Versionen vor 3.0 wurden in Go geschrieben. Dieser Code befindet sich in der Git-Historie (ein Tag oder Commit vor der Umstellung); DevSpace 3 liest die alte `.devspace\config.json` einmalig und schreibt daraus `devspace.toml`.

Die Lizenzen der mitgelieferten Teile finden Sie in [NOTICE.md](../NOTICE.md).
