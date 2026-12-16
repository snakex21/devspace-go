# DevSpace

**Lass ChatGPT, Claude oder eine andere KI-App in den Projekten auf deinem eigenen Windows-Computer arbeiten.**

DevSpace ist ein kleiner lokaler MCP-Server für Windows. Deine KI-App verbindet sich über einen öffentlichen Tunnel damit und kann dann Code in deinen lokalen Ordnern lesen, durchsuchen, bearbeiten und ausführen. Die Dateien bleiben auf deinem Computer, und nichts wird zu einem zusätzlichen Dienst hochgeladen: DevSpace öffnet nur den Tunnel und beantwortet die Anfragen der KI-App.

![DevSpace-Fenster, läuft](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [weitere Sprachen](../README.md)

## Inhalt

- [Schnellstart](#schnellstart)
- [Das Fenster](#das-fenster)
- [Einstellungen](#einstellungen)
- [Tunnel und ihre Reihenfolge](#tunnel-und-ihre-reihenfolge)
- [Verbindung mit ChatGPT, Claude und Gemini](#verbindung-mit-chatgpt-claude-und-gemini)
- [Was die KI tun kann](#was-die-ki-tun-kann)
- [Sicherheit](#sicherheit)
- [Updates](#updates)
- [Fehlerbehebung](#fehlerbehebung)
- [Aus dem Quellcode erstellen](#aus-dem-quellcode-erstellen)

## Schnellstart

1. Lade `devspace-gui.exe` von [Releases](https://github.com/snakex21/devspace-go/releases) herunter und lege sie in einen eigenen Ordner, zum Beispiel `C:\DevSpace`. `devspace.exe` ist derselbe Server ohne Fenster, für eine Konsole.
2. Für eine stabile öffentliche Adresse richte ein kostenloses [ngrok](https://ngrok.com)-Konto ein. Lege `ngrok.exe` in einen Ordner `tools` neben DevSpace, führe einmal `ngrok config add-authtoken <dein Token>` aus und kopiere deine kostenlose feste Domain (zum Beispiel `name.ngrok-free.app`) aus dem ngrok-Dashboard.
3. Doppelklicke auf `devspace-gui.exe`. Beim ersten Start schreibt es eine kommentierte `devspace.toml` neben sich selbst und startet den Server und den Tunnel.
4. Füge im Reiter **Einstellungen** deine Projektordner hinzu und trage die ngrok-Domain ein. Klicke dann auf **Speichern** und **Neu starten**.
5. Klicke neben „MCP-Serveradresse“ auf **Kopieren** und füge diese Adresse in deiner KI-App hinzu (siehe [Verbindung](#verbindung-mit-chatgpt-claude-und-gemini)).

Es ist weder ein Installationsprogramm noch eine Kommandozeile nötig. Alle Einstellungen befinden sich im Fenster und in `devspace.toml`; beide bleiben synchron.

## Das Fenster

**Übersicht** zeigt:

- die **MCP-Serveradresse**: die öffentliche Adresse mit dem geheimen Pfad. Sie bleibt verborgen, bis du auf **Anzeigen** klickst; **Kopieren** kopiert sie;
- den verwendeten **Tunnel** und seinen Zustand;
- die **Lokale Adresse** (`http://127.0.0.1:7676/mcp`) und die Einstellungsdatei;
- **Starten**, **Beenden** und **Neu starten** sowie **Wie verbinde ich mich?**;
- das **Protokoll**: eine Zeile für jeden Werkzeugaufruf der KI (was, wo, Ergebnis und Uhrzeit), dazu Verbindungsmeldungen und Fehler. Filtere mit Alle / Tools / Verbindung / Fehler oder durchsuche es.

![So verbindest du dich](../docs/img/en-help.png)

Läuft bereits eine andere DevSpace-Instanz auf demselben Port (zum Beispiel die Konsolenversion), meldet das Fenster dies und bietet **Übernehmen** oder **Nur ansehen** an.

DevSpace kann mit Windows starten (eine Verknüpfung im Autostart-Ordner) und im Benachrichtigungsbereich bleiben. Das Tray-Symbol zeigt den Zustand, und sein Menü enthält Anzeigen, Adresse kopieren, Neu starten und Beenden.

## Einstellungen

![Einstellungen](../docs/img/en-settings-dark.png)

| Abschnitt | Was du einstellst |
|---|---|
| Lokale Adresse | Listen-Adresse (`127.0.0.1` = nur dieser Computer, empfohlen) und Port (Standard `7676`). |
| Ordner | Projektordner, die die KI öffnen darf; der erste ist der Standard. **Zugriff außerhalb des Projekts**: Ganzer Computer (Standard), Aufgeführte Ordner oder Nur Projekt. |
| Darstellung und Sprache | 48 Sprachen (oder die Windows-Sprache), Design Hell, Dunkel oder System, Detailgrad des Protokolls. |
| Starten | Server und Tunnel starten, wenn sich das Fenster öffnet (Standard: ein); mit Windows starten; Symbol im Benachrichtigungsbereich behalten. |
| Tunnel | Die Tunnelreihenfolge, die ngrok-Domain und der Pfad zu `ngrok.exe`, eine dauerhafte Cloudflare-Adresse mit Token, der geheime Pfad. |
| Updates | Nach Updates suchen, und ob beim Start geprüft wird (höchstens einmal am Tag). |
| Wiederherstellen | **Standardeinstellungen wiederherstellen**: Die aktuelle Datei wird als `devspace.toml.bak-<Datum-Uhrzeit>` gesichert; der geheime Pfad bleibt erhalten, sofern du keinen neuen verlangst. Jeder Abschnitt hat außerdem einen eigenen Link **Standardwerte wiederherstellen**. |

Änderungen werden mit **Speichern** gespeichert. Einige davon (Port, Tunnel) gelten erst nach **Neu starten**; das Fenster sagt dir Bescheid.

## Tunnel und ihre Reihenfolge

Die KI-App läuft in der Cloud und braucht deshalb eine öffentliche HTTPS-Adresse, die zu deinem Computer führt. DevSpace probiert die Tunnel von oben nach unten aus und verwendet den ersten, der funktioniert:

![Tunnelreihenfolge](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Was er braucht |
|---|---|---|
| Dauerhafte Cloudflare-Adresse | Dein eigener Hostname, ändert sich nie | Eine Domain bei Cloudflare und ein Tunnel-Token aus Cloudflare Zero Trust; `cloudflared.exe` in `tools`. |
| **ngrok (empfohlen)** | Deine kostenlose feste Domain, ändert sich nie | Ein kostenloses ngrok-Konto, `ngrok.exe` in `tools`, das mit `ngrok config add-authtoken` gespeicherte Authtoken und die Domain in Einstellungen. |
| Schneller Cloudflare-Tunnel | Zufällig, bei jedem Start neu | `cloudflared.exe` in `tools`. Kein Konto. |
| pinggy | Zufällig, bei jedem Start neu | `ssh.exe` (in Windows integriert). Kein Konto; kostenlose Sitzungen sind zeitlich begrenzt. |

Eine stabile Adresse ist wichtig: Bei einer zufälligen musst du nach jedem Neustart die neue Adresse in deiner KI-App eintragen. Deshalb ist ngrok mit einer kostenlosen festen Domain die empfohlene Wahl. Entferne das Häkchen bei einem Tunnel, um ihn zu überspringen, verwende die Pfeile, um die Reihenfolge zu ändern, oder setze `provider = 'off'` in `devspace.toml`, damit DevSpace nur lokal läuft.

Bricht der Tunnel ab (Ruhezustand, Netzwerkwechsel, Limit des Anbieters), bemerkt DevSpace das und verbindet sich erneut; bei Bedarf wechselt es zum nächsten Tunnel.

## Verbindung mit ChatGPT, Claude und Gemini

Kopiere die **MCP-Serveradresse** aus dem Fenster. Sie sieht etwa so aus: `https://name.ngrok-free.app/mcp/<secret>`. Füge sie in deiner KI-App als entfernten MCP-Server hinzu. DevSpace verwendet den Streamable-HTTP-Transport und braucht keine Anmeldung (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → Developer mode einschalten, dann Create → Adresse einfügen → Authentication: none.
- **Claude** (claude.ai oder die Desktop-App): Settings → Connectors → Add custom connector → Adresse einfügen.
- **Gemini**: Die Gemini CLI verbindet sich mit MCP-Servern (`"httpUrl"` in ihrer `settings.json`). Die Gemini-Web-App hatte zum Zeitpunkt der Erstellung keine eigenen Connectors.

Menünamen in den KI-Apps können je nach Version und Sprache abweichen.

DevSpace wurde mit ChatGPT getestet. Claude und Gemini folgen demselben MCP-Standard, wurden mit DevSpace aber noch nicht getestet.

## Was die KI tun kann

Die KI öffnet einen deiner Projektordner als Arbeitsbereich und verwendet dann diese Werkzeuge:

| Werkzeug | Was es tut |
|---|---|
| `open_workspace`, `open_default_workspace` | Einen Projektordner öffnen (und dessen `AGENTS.md` / `CLAUDE.md` lesen). |
| `read`, `write`, `edit` | Dateien lesen, schreiben, Teile davon ändern. |
| `mkdir`, `move`, `ls` | Ordner anlegen, verschieben oder umbenennen, auflisten. |
| `grep`, `glob` | Inhalte und Dateinamen durchsuchen. |
| `bash`, `bash_jobs` | Befehle ausführen (standardmäßig PowerShell; cmd, pwsh oder bash nach Wahl), auch lange Befehle im Hintergrund, die du im Fenster stoppen kannst. |

## Sicherheit

- **Der geheime Pfad.** Die öffentliche Adresse endet mit `/mcp/<secret>`. Anfragen über den Tunnel ohne ihn erhalten `404`. So bleiben Fremde fern, die deine Tunneladresse finden. Behandle die vollständige Adresse wie ein Passwort. Wenn sie durchsickert, klicke in Einstellungen auf **Neu erzeugen** und füge die neue Adresse in deiner KI-App ein.
- **Vollzugriff auf die Festplatte ist der Standard.** Im Modus „Ganzer Computer“ kann die KI jeden Ordner auf deinen Laufwerken lesen und beschreiben, nicht nur das geöffnete Projekt. Speicher für Zugangsdaten (SSH-Schlüssel, Browserpasswörter und Ähnliches) sowie die eigenen Einstellungen von DevSpace sind immer gesperrt. Um den Zugriff einzuschränken, wähle **Aufgeführte Ordner** oder **Nur Projekt**. Jeder Zugriff außerhalb des Projekts wird in `.devspace-state\outside-access.log` protokolliert.
- **Befehle laufen als du.** Das Werkzeug `bash` führt Befehle mit den Rechten deines Windows-Kontos aus. Verbinde nur KI-Apps, denen du vertraust, und behalte das Protokoll im Auge.
- **Nur lokal.** Mit `provider = 'off'` ist von außen nichts erreichbar; der Server lauscht auf `127.0.0.1`.

## Updates

**Einstellungen → Updates → Nach Updates suchen** prüft die [GitHub-Releases](https://github.com/snakex21/devspace-go/releases) dieses Repositorys. Mit eingeschalteter Option „Beim Start von DevSpace prüfen (höchstens einmal täglich)“ (Standard) wird höchstens einmal am Tag geprüft, und DevSpace meldet nur; ohne deinen Klick wird nichts installiert.

**Herunterladen und installieren** lädt `devspace-gui.exe`, `devspace.exe` und `SHA256SUMS` herunter und prüft beide Programmdateien anhand der Summen. Stimmt eine Summe nicht, ändert sich nichts. Andernfalls schließt sich DevSpace, ersetzt seine Dateien, behält die bisherigen als `.old` und startet neu. **Neuerungen** zeigt die Versionshinweise. **Vorherige Version wiederherstellen** stellt die `.old`-Dateien wieder her.

Deine `devspace.toml` und der Ordner `.devspace-state` werden durch ein Update nicht verändert.

## Fehlerbehebung

| Problem | Was zu tun ist |
|---|---|
| „Port 7676 ist belegt“ | Ein anderes Programm nutzt den Port. Das Fenster nennt es; wähle in Einstellungen einen anderen Port oder schließe das andere Programm. Ist es eine andere DevSpace-Instanz, verwende Übernehmen. |
| Der Tunnel startet nicht | Prüfe das Protokoll (Filter Verbindung). Bei ngrok: Liegt `ngrok.exe` in `tools`, ist das Authtoken gespeichert, stimmt die Domain? DevSpace probiert danach den nächsten Tunnel. |
| Die KI-App kann keine Verbindung herstellen | Kopiere die Adresse erneut (sie muss mit deinem geheimen Pfad enden), prüfe, ob der Zustand „Läuft“ ist und der Tunnel „ngrok — aktiv“ anzeigt. Bei einem zufälligen Tunnel ändert sich die Adresse bei jedem Start. |
| Adresse nach Neustart geändert | Verwende einen stabilen Tunnel: ngrok mit fester Domain oder eine dauerhafte Cloudflare-Adresse. |
| Einstellungen sind schiefgelaufen | Einstellungen → Wiederherstellen → Standardeinstellungen wiederherstellen. Die alte Datei bleibt als `devspace.toml.bak-...` erhalten. |
| DevSpace ist abgestürzt | Es startet von selbst neu und zeigt beim nächsten Mal einen kurzen Bericht. Das vollständige Protokoll liegt in `.devspace-state\logs`. |

## Aus dem Quellcode erstellen

DevSpace 3 ist in [Zig](https://ziglang.org) 0.15.2 geschrieben und hat keine weiteren Abhängigkeiten.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` startet den festgelegten Compiler aus `tools\` (siehe [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Die GUI- und Resilienztests liegen in `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) und [docs/RESILIENCE.md](../docs/RESILIENCE.md) beschreiben Entwurf und Testergebnisse.

Versionen vor 3.0 waren in Go geschrieben. Dieser Code steht in der Git-Historie (Tag oder Commit vor dem Wechsel); DevSpace 3 liest deren alte `.devspace\config.json` einmalig ein und erzeugt daraus `devspace.toml`.

Die Lizenzen der mitgelieferten Teile stehen in [NOTICE.md](../NOTICE.md).
