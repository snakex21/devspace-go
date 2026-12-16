# DevSpace

**Laissez ChatGPT, Claude ou une autre application d'IA travailler dans les projets de votre propre ordinateur.**

DevSpace est un petit serveur MCP local pour Windows (avec une fenêtre) et pour Linux et macOS (un programme en console, expérimental). Votre application d'IA s'y connecte via un tunnel public et peut alors lire, rechercher, modifier et exécuter du code dans vos dossiers locaux. Les fichiers restent sur votre ordinateur et rien n'est envoyé vers un service supplémentaire : DevSpace ouvre seulement le tunnel et répond aux requêtes de l'application d'IA.

![Fenêtre de DevSpace en cours d'exécution](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [Autres langues](../README.md)

## Sommaire

- [Démarrage rapide](#démarrage-rapide)
- [Linux et macOS (expérimental)](#linux-et-macos-expérimental)
- [Mise à niveau depuis DevSpace 2.x](#mise-à-niveau-depuis-devspace-2x)
- [La fenêtre](#la-fenêtre)
- [Paramètres](#paramètres)
- [Tunnels et leur ordre](#tunnels-et-leur-ordre)
- [Connexion de ChatGPT, Claude et Gemini](#connexion-de-chatgpt-claude-et-gemini)
- [Ce que l'IA peut faire](#ce-que-lia-peut-faire)
- [Sécurité](#sécurité)
- [Mises à jour](#mises-à-jour)
- [Dépannage](#dépannage)
- [Compilation depuis les sources](#compilation-depuis-les-sources)

## Démarrage rapide

1. Téléchargez `devspace-gui.exe` depuis [Releases](https://github.com/snakex21/devspace-go/releases) et placez-le dans son propre dossier, par exemple `C:\DevSpace`. `devspace.exe` est le même serveur sans fenêtre, pour une console.
2. Pour une adresse publique stable, créez un compte gratuit sur [ngrok](https://ngrok.com). Placez `ngrok.exe` dans un dossier `tools` à côté de DevSpace, exécutez une fois `ngrok config add-authtoken <your token>` et copiez votre domaine statique gratuit (par exemple `name.ngrok-free.app`) depuis le tableau de bord ngrok.
3. Double-cliquez sur `devspace-gui.exe`. Au premier lancement, il écrit à côté de lui un fichier `devspace.toml` commenté, puis démarre le serveur et le tunnel.
4. Dans **Paramètres**, ajoutez vos dossiers de projets et collez le domaine ngrok, puis cliquez sur **Enregistrer** et **Redémarrer**.
5. Cliquez sur **Copier** à côté de « Adresse du serveur MCP » et ajoutez cette adresse dans votre application d'IA (voir [Connexion](#connexion-de-chatgpt-claude-et-gemini)).

Aucun programme d'installation ni ligne de commande n'est nécessaire. Tous les paramètres se trouvent dans la fenêtre et dans `devspace.toml` ; les deux restent synchronisés.

## Linux et macOS (expérimental)

Depuis la 3.1, chaque version comprend aussi des paquets console : `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) et `devspace-macos-x64.tar.gz` (Intel). Il s'agit du même serveur, avec les mêmes outils et tunnels que `devspace.exe`, mais sans fenêtre : les paramètres se trouvent dans `devspace.toml`. Ces paquets sont compilés et testés automatiquement sur GitHub, mais ils ont encore peu servi sur de vraies machines ; merci donc de signaler les problèmes.

1. Téléchargez le paquet de votre système ainsi que `SHA256SUMS` depuis [Releases](https://github.com/snakex21/devspace-go/releases), vérifiez-les (`sha256sum -c SHA256SUMS --ignore-missing`, sur macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) et décompressez le paquet : `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` et, si votre outil de décompression a perdu les droits d'exécution, `chmod +x devspace`. Sur macOS, le programme n'est pas notarié ; si macOS refuse de l'ouvrir, exécutez `xattr -d com.apple.quarantine devspace` (uniquement pour un fichier dont vous avez vérifié la somme).
3. Exécutez `./devspace`. Au premier lancement, il écrit un `devspace.toml` commenté dans `~/.config/devspace/` sous Linux (ou `$XDG_CONFIG_HOME/devspace` si défini) ou dans `~/Library/Application Support/DevSpace/` sous macOS, avec son état dans `.devspace-state` à côté, puis démarre le serveur et le tunnel. Pour une installation portable, placez un `devspace.toml` à côté du programme : ce dossier sera alors utilisé. `--config FILE` choisit un autre fichier.
4. Programmes de tunnel : installez `ngrok` ou `cloudflared` (dans votre `PATH`) ou placez-les dans un dossier `tools` à côté du programme ou de `devspace.toml` ; pinggy utilise `ssh` (OpenSSH).
5. Modifiez `devspace.toml` (dossiers de projets sous `[workspaces]`, domaine ngrok sous `[tunnel.ngrok]`), puis arrêtez DevSpace avec Ctrl+C et relancez-le. Copiez l'adresse du serveur MCP depuis la console dans votre application d'IA (voir [Connexion](#connexion-de-chatgpt-claude-et-gemini)).

Différences avec Windows :

- L'outil `bash` exécute votre shell de connexion `bash -l` (ou `sh` s'il n'y a pas de bash) ; PowerShell 7 (`pwsh`) avec `shell = 'powershell'`.
- L'accès complet bloque aussi les trousseaux et keyrings (`~/Library/Keychains`, `~/.local/share/keyrings`), les profils des navigateurs et le dossier des paramètres de DevSpace. `devspace.toml` et les fichiers d'état ne sont lisibles que par vous.
- Quand une commande est arrêtée, tout ce qu'elle a lancé est arrêté avec elle, sauf les programmes qui quittent volontairement sa session (démons, `setsid`).
- Pas de mise à jour automatique : téléchargez le nouveau paquet et remplacez le programme.
- Le démarrage avec le système n'est pas intégré. Si vous le souhaitez, utilisez un service utilisateur systemd sous Linux (`~/.config/systemd/user/devspace.service` avec `ExecStart=/chemin/vers/devspace` et `Restart=on-failure`, puis `systemctl --user enable --now devspace`) ou un LaunchAgent avec `KeepAlive` sous macOS.

## Mise à niveau depuis DevSpace 2.x

**DevSpace 3.0.0 était réservé à Windows.** Depuis la 3.1, Linux et macOS disposent des paquets console ci-dessus (expérimental) ; vous pouvez aussi continuer à utiliser DevSpace 2.x sur ces systèmes.

1. Fermez DevSpace 2.x.
2. Placez `devspace-gui.exe` (et `devspace.exe` si vous utilisez la console) dans le dossier de votre ancien DevSpace, ou dans un nouveau dossier, puis double-cliquez sur `devspace-gui.exe`.
3. **Collez la nouvelle adresse dans votre application d'IA.** DevSpace 2.x n'avait pas de chemin secret : l'adresse dans votre application d'IA se termine donc par `/mcp` et ne fonctionnera plus à travers le tunnel. Copiez le nouveau **Adresse du serveur MCP** depuis la fenêtre (il se termine par `/mcp/<secret>`) et remplacez l'ancienne adresse dans votre application d'IA : supprimez l'ancien connecteur et ajoutez-en un nouveau avec cette adresse.

Vos paramètres sont conservés : au premier démarrage, DevSpace 3 lit une fois l'ancien fichier `.devspace\config.json` (dossiers, port, mode d'accès, tunnel, domaine ngrok) et écrit `devspace.toml`. Le dossier `tools` (`ngrok.exe`, `cloudflared.exe`) est utilisé comme auparavant. Si vous utilisez une adresse Cloudflare permanente, pointez-la vers le nouveau port du tunnel (voir [Tunnels](#tunnels-et-leur-ordre)).

## La fenêtre

**Aperçu** affiche :

- le **Adresse du serveur MCP** : l'adresse publique avec le chemin secret. Elle est masquée jusqu'à ce que vous cliquiez sur **Afficher** ; **Copier** la copie ;
- le **Tunnel** utilisé et son état ;
- le **Adresse locale** (`http://127.0.0.1:7676/mcp`) et le fichier de paramètres ;
- **Démarrer**, **Arrêter** et **Redémarrer**, ainsi que **Comment se connecter ?** ;
- le **Journal** : une ligne pour chaque appel d'outil effectué par l'IA (quoi, où, le résultat et l'heure), ainsi que les messages de connexion et les erreurs. Filtrez-le avec Tout / Outils / Connexion / Erreurs, ou recherchez-y du texte.

![Comment se connecter](../docs/img/en-help.png)

Si un autre DevSpace est déjà lancé sur le même port (par exemple la version console), la fenêtre le signale et propose **Reprendre** ou **Consulter seulement**.

DevSpace peut démarrer avec Windows (un raccourci dans votre dossier Démarrage) et rester dans la zone de notification. L'icône de la barre d'état affiche l'état, et son menu propose Afficher, Copier l’adresse, Redémarrer et Quitter.

## Paramètres

![Paramètres](../docs/img/en-settings-dark.png)

| Section | Ce que vous réglez |
|---|---|
| Adresse locale | Adresse d'écoute (`127.0.0.1` = cet ordinateur uniquement, recommandé) et port (par défaut `7676`). |
| Dossiers | Dossiers de projets que l'IA peut ouvrir ; le premier est celui par défaut. **Accès en dehors du projet** : Tout l'ordinateur (par défaut), Dossiers listés ou Projet uniquement. |
| Apparence et langue | 47 langues (ou la langue de Windows), thème Clair, Sombre ou Système, et niveau de détail du journal. |
| Démarrer | Démarrer le serveur et le tunnel à l'ouverture de la fenêtre (activé par défaut) ; démarrer avec Windows ; garder l'icône dans la zone de notification. |
| Tunnel | L'ordre des tunnels, le domaine ngrok et le chemin de `ngrok.exe`, une adresse Cloudflare permanente et son jeton, le chemin secret. |
| Mises à jour | Rechercher les mises à jour, et s'il faut vérifier au démarrage (au plus une fois par jour). |
| Restaurer | **Restaurer les paramètres par défaut** : le fichier actuel est conservé sous le nom `devspace.toml.bak-<date-time>`, et le chemin secret reste, sauf si vous en demandez un nouveau. Chaque section dispose aussi de son propre lien **Restaurer les valeurs par défaut**. |

Les modifications sont enregistrées avec **Enregistrer**. Certaines (port, tunnel) ne prennent effet qu'après **Redémarrer** ; la fenêtre vous l'indique.

## Tunnels et leur ordre

L'application d'IA fonctionne dans le cloud, elle a donc besoin d'une adresse HTTPS publique qui mène à votre ordinateur. DevSpace essaie les tunnels depuis le haut de la liste et utilise le premier qui fonctionne :

![Ordre des tunnels](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Ce qu'il faut |
|---|---|---|
| Adresse Cloudflare permanente | Votre propre nom d'hôte, ne change jamais | Un domaine chez Cloudflare et un jeton de tunnel depuis Cloudflare Zero Trust ; `cloudflared.exe` dans `tools`. Dans Cloudflare, réglez le service du tunnel sur `http://127.0.0.1:7677` (port local + 1). |
| **ngrok (recommandé)** | Votre domaine statique gratuit, ne change jamais | Un compte ngrok gratuit, `ngrok.exe` dans `tools`, le authtoken enregistré avec `ngrok config add-authtoken`, et le domaine dans **Paramètres**. |
| Tunnel Cloudflare rapide | Aléatoire, nouveau à chaque démarrage | `cloudflared.exe` dans `tools`. Aucun compte. |
| pinggy | Aléatoire, nouveau à chaque démarrage | `ssh.exe` (intégré à Windows). Aucun compte ; les sessions gratuites sont limitées dans le temps. |

Une adresse stable est importante : avec une adresse aléatoire, vous devez coller la nouvelle adresse dans votre application d'IA après chaque redémarrage. C'est pourquoi ngrok avec un domaine statique gratuit est le choix recommandé. Décochez un tunnel pour le sauter, utilisez les flèches pour changer l'ordre, ou réglez `provider = 'off'` dans `devspace.toml` pour garder DevSpace uniquement en local.

Lorsque le tunnel tombe (mise en veille, changement de réseau, limite du fournisseur), DevSpace s'en aperçoit et se reconnecte, en passant au tunnel suivant si nécessaire.

## Connexion de ChatGPT, Claude et Gemini

Copiez le **Adresse du serveur MCP** depuis la fenêtre. Il ressemble à `https://name.ngrok-free.app/mcp/<secret>`. Ajoutez-le à votre application d'IA comme serveur MCP distant. DevSpace utilise le transport Streamable HTTP et n'exige aucune connexion (OAuth).

- **ChatGPT** : Settings → Apps & Connectors → Advanced → activez Developer mode, puis Create → collez l'adresse → Authentication : none.
- **Claude** (claude.ai ou l'application de bureau) : Settings → Connectors → Add custom connector → collez l'adresse.
- **Gemini** : Gemini CLI se connecte aux serveurs MCP (`"httpUrl"` dans son fichier `settings.json`). L'application web Gemini ne proposait pas de connecteurs personnalisés au moment de la rédaction.

Les noms des menus dans les applications d'IA peuvent varier selon la version et la langue.

DevSpace a été testé avec ChatGPT. Claude et Gemini suivent la même norme MCP, mais n'ont pas encore été testés avec DevSpace.

## Ce que l'IA peut faire

L'IA ouvre l'un de vos dossiers de projet comme espace de travail, puis utilise ces outils :

| Outil | Ce qu'il fait |
|---|---|
| `open_workspace`, `open_default_workspace` | Ouvre un dossier de projet (et lit son `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lit des fichiers, les écrit, modifie des parties de ceux-ci. |
| `mkdir`, `move`, `ls` | Crée des dossiers, déplace ou renomme, liste le contenu. |
| `grep`, `glob` | Recherche dans les contenus et les noms de fichiers. |
| `bash`, `bash_jobs` | Exécute des commandes (PowerShell par défaut ; cmd, pwsh ou bash si vous le choisissez), y compris les longues en arrière-plan, que vous pouvez arrêter depuis la fenêtre. |

## Sécurité

- **Le chemin secret.** L'adresse publique se termine par `/mcp/<secret>`. Les requêtes passant par le tunnel sans lui reçoivent une réponse `404`. Cela tient à l'écart les inconnus qui trouveraient votre adresse de tunnel. Traitez l'adresse complète comme un mot de passe. En cas de fuite, cliquez sur **Générer un nouveau** dans Paramètres et collez la nouvelle adresse dans votre application d'IA.
- **L'accès complet au disque est la valeur par défaut.** Avec « Tout l'ordinateur », l'IA peut lire et écrire n'importe quel dossier de vos disques, et pas seulement le projet ouvert. Les coffres d'identifiants (clés SSH, mots de passe de navigateur et similaires) et les paramètres propres à DevSpace sont toujours bloqués. Pour limiter l'accès, choisissez **Dossiers listés** ou **Projet uniquement**. Chaque accès en dehors du projet est consigné dans `.devspace-state\outside-access.log`. Cela signifie aussi que l'IA peut modifier les programmes que DevSpace démarre (par exemple `tools\ngrok.exe`) et exécuter des commandes avec vos droits d'utilisateur ; ne l'utilisez donc qu'avec des applications et des conversations d'IA en lesquelles vous avez confiance.
- **Le trafic du tunnel a son propre port.** Les tunnels redirigent vers un port distinct sur `127.0.0.1` (le port local + 1, `7677` par défaut). Tout ce qui y arrive est considéré comme venant d'Internet et exige le chemin secret, quels que soient ses en-têtes. Le port local ne répond qu'aux programmes de cet ordinateur ; les requêtes provenant des programmes de tunnel, avec des en-têtes de redirection ou un en-tête `Host` répété, sont refusées ou traitées comme distantes. Ce port ne change jamais de lui-même : s'il est déjà utilisé, DevSpace ne démarre pas et indique le programme qui l'occupe. La fenêtre et la console affichent le port du tunnel.
- **Les secrets propres à DevSpace sont bloqués.** `devspace.toml` et toute copie de celui-ci (par exemple `devspace.toml.bak-...`), le dossier `.devspace-state` et `cloudflare-tunnel.json` ne peuvent être ni lus ni modifiés par les outils de fichiers, dans n'importe quel dossier et dans n'importe quel mode d'accès.
- **Désactiver le chemin secret** alors qu'un tunnel est configuré demande une confirmation, et la fenêtre affiche un avertissement rouge tant qu'il reste désactivé.
- **Les commandes s'exécutent en votre nom.** L'outil `bash` exécute les commandes avec les droits de votre compte Windows. Ne connectez que des applications d'IA en lesquelles vous avez confiance, et surveillez le journal.
- **Local uniquement.** Avec `provider = 'off'`, rien n'est accessible de l'extérieur ; le serveur écoute sur `127.0.0.1`.

## Mises à jour

**Paramètres → Mises à jour → Rechercher les mises à jour** consulte les [publications GitHub](https://github.com/snakex21/devspace-go/releases) de ce dépôt. Avec « Rechercher au démarrage de DevSpace (au plus une fois par jour) » activé (par défaut), il vérifie au plus une fois par jour et se contente de vous prévenir ; rien n'est installé sans votre clic.

**Télécharger et installer** télécharge `devspace-gui.exe`, `devspace.exe` et `SHA256SUMS`, puis vérifie les deux fichiers par rapport aux sommes de contrôle. Si une somme ne correspond pas, rien ne change. Ensuite DevSpace se ferme, remplace ses fichiers, conserve les précédents sous le nom `.old` et redémarre. **Nouveautés** affiche les notes de version. **Restaurer la version précédente** restaure les fichiers `.old`.

Votre `devspace.toml` et le dossier `.devspace-state` ne sont pas modifiés par une mise à jour. Sous Linux et macOS, il n'y a pas de mise à jour automatique : téléchargez le nouveau paquet depuis Releases.

## Dépannage

| Problème | Que faire |
|---|---|
| « Port 7676 is in use » | Un autre programme utilise le port. La fenêtre le nomme ; choisissez un autre port dans Paramètres, ou fermez l'autre programme. S'il s'agit d'un autre DevSpace, utilisez Reprendre. |
| Le tunnel ne démarre pas | Consultez le journal (filtre Connexion). Pour ngrok : `ngrok.exe` est-il dans `tools`, le authtoken est-il enregistré, le domaine est-il correct ? DevSpace essaie alors le tunnel suivant. |
| L'application d'IA ne parvient pas à se connecter | Copiez de nouveau l'adresse (elle doit se terminer par votre chemin secret), vérifiez que l'état est « En cours » et que le tunnel affiche « ngrok — en service ». Avec un tunnel aléatoire, l'adresse change à chaque démarrage. |
| L'adresse a changé après un redémarrage | Utilisez un tunnel stable : ngrok avec un domaine statique, ou une adresse Cloudflare permanente. |
| Les paramètres sont cassés | Paramètres → Restaurer → Restaurer les paramètres par défaut. L'ancien fichier reste sous le nom `devspace.toml.bak-...`. |
| DevSpace a planté | Il redémarre tout seul et affiche un court rapport la fois suivante. Le journal complet se trouve dans `.devspace-state\logs`. |

## Compilation depuis les sources

DevSpace 3 est écrit en [Zig](https://ziglang.org) 0.15.2 et n'a aucune autre dépendance.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` exécute le compilateur épinglé depuis `tools\` (voir [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Les tests de l'interface graphique et de résilience se trouvent dans `tests\` ; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) et [docs/RESILIENCE.md](../docs/RESILIENCE.md) décrivent la conception et les résultats des tests.

Les versions antérieures à la 3.0 ont été écrites en Go. Ce code se trouve dans l'historique git (une étiquette ou un commit précédant le changement) ; DevSpace 3 lit une fois l'ancien `.devspace\config.json` et en écrit le `devspace.toml`.

Consultez [NOTICE.md](../NOTICE.md) pour les licences des éléments inclus.
