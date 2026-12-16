# DevSpace

**Laissez ChatGPT, Claude ou une autre application d'IA travailler dans les projets de votre propre ordinateur Windows.**

DevSpace est un petit serveur MCP local pour Windows. Votre application d'IA s'y connecte via un tunnel public, puis peut lire, rechercher, modifier et exécuter du code dans vos dossiers locaux. Les fichiers restent sur votre ordinateur et rien n'est envoyé vers un service supplémentaire : DevSpace ouvre seulement le tunnel et répond aux requêtes de l'application d'IA.

![Fenêtre de DevSpace, en cours d'exécution](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [autres langues](../README.md)

## Sommaire

- [Démarrage rapide](#démarrage-rapide)
- [La fenêtre](#la-fenêtre)
- [Paramètres](#paramètres)
- [Tunnels et leur ordre](#tunnels-et-leur-ordre)
- [Connecter ChatGPT, Claude et Gemini](#connecter-chatgpt-claude-et-gemini)
- [Ce que l'IA peut faire](#ce-que-lia-peut-faire)
- [Sécurité](#sécurité)
- [Mises à jour](#mises-à-jour)
- [Dépannage](#dépannage)
- [Compiler depuis les sources](#compiler-depuis-les-sources)

## Démarrage rapide

1. Téléchargez `devspace-gui.exe` depuis les [Releases](https://github.com/snakex21/devspace-go/releases) et placez-le dans son propre dossier, par exemple `C:\DevSpace`. `devspace.exe` est le même serveur sans fenêtre, pour une console.
2. Pour une adresse publique stable, créez un compte [ngrok](https://ngrok.com) gratuit. Placez `ngrok.exe` dans un dossier `tools` à côté de DevSpace, exécutez une fois `ngrok config add-authtoken <votre jeton>`, puis copiez votre domaine statique gratuit (par exemple `name.ngrok-free.app`) depuis le tableau de bord ngrok.
3. Double-cliquez sur `devspace-gui.exe`. Au premier lancement, il écrit un fichier `devspace.toml` commenté à côté de lui, puis démarre le serveur et le tunnel.
4. Dans l'onglet **Paramètres**, ajoutez vos dossiers de projets et collez le domaine ngrok, puis cliquez sur **Enregistrer** et **Redémarrer**.
5. Cliquez sur **Copier** à côté de « Adresse du serveur MCP » et ajoutez cette adresse dans votre application d'IA (voir [Connexion](#connecter-chatgpt-claude-et-gemini)).

Aucun programme d'installation ni ligne de commande n'est nécessaire. Tous les réglages se trouvent dans la fenêtre et dans `devspace.toml` ; les deux restent synchronisés.

## La fenêtre

**Aperçu** affiche :

- la **Adresse du serveur MCP** : l'adresse publique avec le chemin secret. Elle reste masquée jusqu'à ce que vous cliquiez sur **Afficher** ; **Copier** la copie ;
- le **Tunnel** utilisé et son état ;
- le **Adresse locale** (`http://127.0.0.1:7676/mcp`) et le fichier de configuration ;
- **Démarrer**, **Arrêter** et **Redémarrer**, ainsi que **Comment se connecter ?** ;
- le **Journal** : une ligne pour chaque appel d'outil effectué par l'IA (quoi, où, résultat et heure), ainsi que les messages de connexion et les erreurs. Filtrez-le avec Tout / Outils / Connexion / Erreurs, ou recherchez-y du texte.

![Comment se connecter](../docs/img/en-help.png)

Si une autre instance de DevSpace tourne déjà sur le même port (par exemple la version console), la fenêtre le signale et propose **Reprendre** ou **Consulter seulement**.

DevSpace peut démarrer avec Windows (un raccourci dans votre dossier Démarrage) et rester dans la zone de notification. L'icône de la barre système indique l'état, et son menu contient Afficher, Copier l’adresse, Redémarrer et Quitter.

## Paramètres

![Paramètres](../docs/img/en-settings-dark.png)

| Section | Ce que vous réglez |
|---|---|
| Adresse locale | Adresse d'écoute (`127.0.0.1` = cet ordinateur uniquement, recommandé) et port (par défaut `7676`). |
| Dossiers | Dossiers de projets que l'IA peut ouvrir ; le premier est celui par défaut. **Accès en dehors du projet** : Tout l'ordinateur (par défaut), Dossiers listés ou Projet uniquement. |
| Apparence et langue | 48 langues (ou la langue de Windows), thème Clair, Sombre ou Système, niveau de détail du journal. |
| Démarrer | Démarrer le serveur et le tunnel à l'ouverture de la fenêtre (activé par défaut) ; démarrer avec Windows ; garder l'icône dans la zone de notification. |
| Tunnel | L'ordre des tunnels, le domaine ngrok et le chemin de `ngrok.exe`, une adresse Cloudflare permanente et son jeton, le chemin secret. |
| Mises à jour | Rechercher les mises à jour, et s'il faut vérifier au démarrage (au plus une fois par jour). |
| Restaurer | **Restaurer les paramètres par défaut** : le fichier actuel est conservé sous le nom `devspace.toml.bak-<date-heure>` ; le chemin secret est conservé, sauf si vous en demandez un nouveau. Chaque section a aussi son propre lien **Restaurer les valeurs par défaut**. |

Les modifications sont enregistrées avec **Enregistrer**. Certaines (port, tunnel) ne prennent effet qu'après **Redémarrer** ; la fenêtre vous l'indique.

## Tunnels et leur ordre

L'application d'IA fonctionne dans le cloud : elle a donc besoin d'une adresse HTTPS publique qui mène à votre ordinateur. DevSpace essaie les tunnels en commençant par le haut de la liste et utilise le premier qui fonctionne :

![Ordre des tunnels](../docs/img/en-tunnels-dark.png)

| Tunnel | Adresse | Ce qu'il faut |
|---|---|---|
| Adresse Cloudflare permanente | Votre propre nom d'hôte, ne change jamais | Un domaine sur Cloudflare et un jeton de tunnel depuis Cloudflare Zero Trust ; `cloudflared.exe` dans `tools`. |
| **ngrok (recommandé)** | Votre domaine statique gratuit, ne change jamais | Un compte ngrok gratuit, `ngrok.exe` dans `tools`, le jeton enregistré avec `ngrok config add-authtoken`, et le domaine dans Paramètres. |
| Tunnel Cloudflare rapide | Aléatoire, nouveau à chaque démarrage | `cloudflared.exe` dans `tools`. Aucun compte. |
| pinggy | Aléatoire, nouveau à chaque démarrage | `ssh.exe` (intégré à Windows). Aucun compte ; les sessions gratuites sont limitées dans le temps. |

Une adresse stable compte : avec une adresse aléatoire, il faut coller la nouvelle adresse dans votre application d'IA après chaque redémarrage. C'est pourquoi ngrok avec un domaine statique gratuit est le choix recommandé. Décochez un tunnel pour le ignorer, utilisez les flèches pour changer l'ordre, ou réglez `provider = 'off'` dans `devspace.toml` pour que DevSpace reste uniquement local.

Lorsque le tunnel tombe (veille, changement de réseau, limite du fournisseur), DevSpace le remarque et se reconnecte, en passant au tunnel suivant si nécessaire.

## Connecter ChatGPT, Claude et Gemini

Copiez la **Adresse du serveur MCP** depuis la fenêtre. Elle ressemble à `https://name.ngrok-free.app/mcp/<secret>`. Ajoutez-la à votre application d'IA comme serveur MCP distant. DevSpace utilise le transport Streamable HTTP et n'a pas besoin de connexion (OAuth).

- **ChatGPT** : Settings → Apps & Connectors → Advanced → activez Developer mode, puis Create → collez l'adresse → Authentication: none.
- **Claude** (claude.ai ou l'application de bureau) : Settings → Connectors → Add custom connector → collez l'adresse.
- **Gemini** : la Gemini CLI se connecte aux serveurs MCP (`"httpUrl"` dans son `settings.json`). L'application web Gemini ne proposait pas de connecteurs personnalisés au moment de la rédaction.

Les noms des menus dans les applications d'IA peuvent varier selon la version et la langue.

DevSpace a été testé avec ChatGPT. Claude et Gemini suivent le même standard MCP, mais n'ont pas encore été testés avec DevSpace.

## Ce que l'IA peut faire

L'IA ouvre l'un de vos dossiers de projet comme espace de travail, puis utilise ces outils :

| Outil | Ce qu'il fait |
|---|---|
| `open_workspace`, `open_default_workspace` | Ouvrir un dossier de projet (et lire son `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lire des fichiers, les écrire, modifier des parties. |
| `mkdir`, `move`, `ls` | Créer des dossiers, déplacer ou renommer, lister. |
| `grep`, `glob` | Rechercher dans le contenu et les noms de fichiers. |
| `bash`, `bash_jobs` | Exécuter des commandes (PowerShell par défaut ; cmd, pwsh ou bash si vous le choisissez), y compris les longues en arrière-plan, que vous pouvez arrêter depuis la fenêtre. |

## Sécurité

- **Le chemin secret.** L'adresse publique se termine par `/mcp/<secret>`. Les requêtes passant par le tunnel sans lui reçoivent `404`. Cela écarte les inconnus qui trouveraient votre adresse de tunnel. Traitez l'adresse complète comme un mot de passe. En cas de fuite, cliquez sur **Générer un nouveau** dans Paramètres et collez la nouvelle adresse dans votre application d'IA.
- **L'accès complet au disque est la valeur par défaut.** En mode « Tout l'ordinateur », l'IA peut lire et écrire dans n'importe quel dossier de vos disques, pas seulement dans le projet ouvert. Les coffres d'identifiants (clés SSH, mots de passe de navigateur et similaires) ainsi que les réglages propres de DevSpace sont toujours bloqués. Pour limiter l'accès, choisissez **Dossiers listés** ou **Projet uniquement**. Chaque accès hors du projet est enregistré dans `.devspace-state\outside-access.log`.
- **Les commandes s'exécutent avec vos droits.** L'outil `bash` exécute les commandes avec les droits de votre compte Windows. Ne connectez que des applications d'IA en lesquelles vous avez confiance, et surveillez le journal.
- **Local uniquement.** Avec `provider = 'off'`, rien n'est accessible depuis l'extérieur ; le serveur écoute sur `127.0.0.1`.

## Mises à jour

**Paramètres → Mises à jour → Rechercher les mises à jour** consulte les [releases GitHub](https://github.com/snakex21/devspace-go/releases) de ce dépôt. Avec « Rechercher au démarrage de DevSpace (au plus une fois par jour) » activé (par défaut), la vérification a lieu au plus une fois par jour et se contente de vous informer ; rien n'est installé sans votre clic.

**Télécharger et installer** télécharge `devspace-gui.exe`, `devspace.exe` et `SHA256SUMS`, puis vérifie les deux fichiers par rapport aux sommes. Si une somme ne correspond pas, rien ne change. Sinon, DevSpace se ferme, remplace ses fichiers, conserve les anciens sous le nom `.old` et redémarre. **Nouveautés** affiche les notes de version. **Restaurer la version précédente** restaure les fichiers `.old`.

Votre `devspace.toml` et le dossier `.devspace-state` ne sont pas modifiés par une mise à jour.

## Dépannage

| Problème | Que faire |
|---|---|
| « Port 7676 is in use » | Un autre programme utilise le port. La fenêtre indique lequel ; choisissez un autre port dans Paramètres, ou fermez l'autre programme. S'il s'agit d'une autre instance de DevSpace, utilisez Reprendre. |
| Le tunnel ne démarre pas | Consultez le journal (filtre Connexion). Pour ngrok : `ngrok.exe` est-il dans `tools`, le jeton est-il enregistré, le domaine est-il correct ? DevSpace essaie ensuite le tunnel suivant. |
| L'application d'IA ne parvient pas à se connecter | Copiez à nouveau l'adresse (elle doit se terminer par votre chemin secret), vérifiez que l'état est « En cours » et que le tunnel affiche « ngrok — en service ». Avec un tunnel aléatoire, l'adresse change à chaque démarrage. |
| Adresse modifiée après un redémarrage | Utilisez un tunnel stable : ngrok avec un domaine statique, ou une adresse Cloudflare permanente. |
| Les réglages sont défaillants | Paramètres → Restaurer → Restaurer les paramètres par défaut. L'ancien fichier reste disponible sous `devspace.toml.bak-...`. |
| DevSpace a planté | Il redémarre automatiquement et affiche un bref rapport la fois suivante. Le journal complet se trouve dans `.devspace-state\logs`. |

## Compiler depuis les sources

DevSpace 3 est écrit en [Zig](https://ziglang.org) 0.15.2 et n'a aucune autre dépendance.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd` exécute le compilateur épinglé depuis `tools\` (voir [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Les tests de l'interface et de résilience se trouvent dans `tests\` ; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) et [docs/RESILIENCE.md](../docs/RESILIENCE.md) décrivent la conception et les résultats des tests.

Les versions antérieures à 3.0 étaient écrites en Go. Ce code se trouve dans l'historique git (tag ou commit précédant le changement) ; DevSpace 3 lit une seule fois l'ancien `.devspace\config.json` et en génère `devspace.toml`.

Consultez [NOTICE.md](../NOTICE.md) pour les licences des composants intégrés.
