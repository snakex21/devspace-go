# DevSpace

**Deixe o ChatGPT, o Claude ou outra app de IA trabalhar nos projetos do seu próprio computador.**

O DevSpace é um pequeno servidor MCP local para Windows (com janela) e para Linux e macOS (um programa de consola, experimental). A sua app de IA liga-se a ele através de um túnel público e pode então ler, pesquisar, editar e executar código nas suas pastas locais. Os ficheiros ficam no seu computador e nada é enviado para um serviço adicional: o DevSpace apenas abre o túnel e responde aos pedidos da app de IA.

![Janela do DevSpace, em execução](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [outros idiomas](../README.md)

## Índice

- [Início rápido](#início-rápido)
- [Linux e macOS (experimental)](#linux-e-macos-experimental)
- [Atualizar a partir do DevSpace 2.x](#atualizar-a-partir-do-devspace-2x)
- [A janela](#a-janela)
- [Definições](#definições)
- [Túneis e a respetiva ordem](#túneis-e-a-respetiva-ordem)
- [Ligar o ChatGPT, o Claude e o Gemini](#ligar-o-chatgpt-o-claude-e-o-gemini)
- [O que a IA pode fazer](#o-que-a-ia-pode-fazer)
- [Segurança](#segurança)
- [Atualizações](#atualizações)
- [Resolução de problemas](#resolução-de-problemas)
- [Compilar a partir do código-fonte](#compilar-a-partir-do-código-fonte)

## Início rápido

1. Transfira o `devspace-gui.exe` a partir de [Releases](https://github.com/snakex21/devspace-go/releases) e coloque-o numa pasta própria, por exemplo `C:\DevSpace`. O `devspace.exe` é o mesmo servidor sem janela, para consola.
2. Para um endereço público fixo, crie uma conta gratuita no [ngrok](https://ngrok.com). Coloque o `ngrok.exe` numa pasta `tools` ao lado do DevSpace, execute uma vez `ngrok config add-authtoken <your token>` e copie o seu domínio estático gratuito (por exemplo `name.ngrok-free.app`) a partir do painel do ngrok.
3. Clique duas vezes no `devspace-gui.exe`. Na primeira execução, escreve ao lado um `devspace.toml` com comentários e inicia o servidor e o túnel.
4. Em **Definições**, adicione as suas pastas de projetos e cole o domínio do ngrok; depois clique em **Guardar** e **Reiniciar**.
5. Clique em **Copiar** ao lado de "Endereço do servidor MCP" e adicione esse endereço na sua app de IA (veja [Ligação](#ligar-o-chatgpt-o-claude-e-o-gemini)).

Não é necessário instalador nem linha de comandos. Todas as definições estão na janela e no `devspace.toml`; os dois mantêm-se sincronizados.

## Linux e macOS (experimental)

Desde a 3.1, cada versão tem também pacotes de consola: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) e `devspace-macos-x64.tar.gz` (Intel). É o mesmo servidor, com as mesmas ferramentas e túneis que o `devspace.exe`, mas sem janela: as definições estão no `devspace.toml`. Estes pacotes são criados e testados automaticamente no GitHub, mas ainda foram pouco usados em computadores reais, por isso comunique os problemas.

1. Transfira o pacote para o seu sistema e o `SHA256SUMS` a partir de [Releases](https://github.com/snakex21/devspace-go/releases), verifique-os (`sha256sum -c SHA256SUMS --ignore-missing`; no macOS, `shasum -a 256 -c SHA256SUMS --ignore-missing`) e descompacte: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` e, se a ferramenta de descompactação perdeu a permissão, `chmod +x devspace`. No macOS, o programa não é notarizado; se o macOS recusar abri-lo, execute `xattr -d com.apple.quarantine devspace` (apenas para um ficheiro cuja soma verificou).
3. Execute `./devspace`. Na primeira execução, escreve um `devspace.toml` com comentários em `~/.config/devspace/` no Linux (`$XDG_CONFIG_HOME/devspace`, se definido) ou em `~/Library/Application Support/DevSpace/` no macOS, com o estado em `.devspace-state` ao lado, e inicia o servidor e o túnel. Para uma configuração portátil, coloque um `devspace.toml` ao lado do programa: essa pasta passa a ser usada. `--config FICHEIRO` escolhe outro ficheiro.
4. Programas de túnel: instale o `ngrok` ou o `cloudflared` (no seu `PATH`) ou coloque-os numa pasta `tools` ao lado do programa ou do `devspace.toml`; o pinggy usa o `ssh` (OpenSSH).
5. Edite o `devspace.toml` (pastas de projetos em `[workspaces]`, o domínio do ngrok em `[tunnel.ngrok]`), pare o DevSpace com Ctrl+C e volte a iniciá-lo. Copie o endereço do servidor MCP da caixa na consola para a sua app de IA (veja [Ligação](#ligar-o-chatgpt-o-claude-e-o-gemini)).

O que é diferente do Windows:

- A ferramenta `bash` executa a sua shell de início de sessão `bash -l` (ou `sh`, se não houver bash); PowerShell 7 (`pwsh`) com `shell = 'powershell'`.
- O acesso total também bloqueia os repositórios de chaves (`~/Library/Keychains`, `~/.local/share/keyrings`), os perfis do navegador e a pasta de definições do próprio DevSpace. O `devspace.toml` e os ficheiros de estado só são legíveis por si.
- Quando um comando é parado, tudo o que ele iniciou também é parado, exceto os programas que saem da sua sessão de propósito (daemons, `setsid`).
- Sem atualizações automáticas: transfira o novo pacote e substitua o programa.
- Arrancar com o sistema não está incluído. Se o quiser, use um serviço de utilizador do systemd no Linux (`~/.config/systemd/user/devspace.service` com `ExecStart=/caminho/para/devspace` e `Restart=on-failure`, depois `systemctl --user enable --now devspace`) ou um LaunchAgent com `KeepAlive` no macOS.

## Atualizar a partir do DevSpace 2.x

**O DevSpace 3.0.0 era apenas para Windows.** A partir da 3.1, Linux e macOS têm os pacotes de consola acima (experimental); aí pode continuar a usar o DevSpace 2.x.

1. Feche o DevSpace 2.x.
2. Coloque o `devspace-gui.exe` (e o `devspace.exe`, se usar a consola) na pasta do seu DevSpace antigo, ou numa pasta nova, e clique duas vezes no `devspace-gui.exe`.
3. **Cole o novo endereço na sua app de IA.** O DevSpace 2.x não tinha caminho secreto, por isso o endereço na sua app de IA termina em `/mcp` e deixa de funcionar através do túnel. Copie o novo **Endereço do servidor MCP** da janela (termina em `/mcp/<secret>`) e substitua o endereço antigo na app de IA: remova o conector antigo e adicione um novo com este endereço.

As suas definições são transferidas: na primeira execução, o DevSpace 3 lê uma vez o `.devspace\config.json` antigo (pastas, porta, modo de acesso, túnel, domínio do ngrok) e escreve o `devspace.toml`. A pasta `tools` (`ngrok.exe`, `cloudflared.exe`) é usada como antes. Se usar um endereço Cloudflare permanente, aponte-o para a nova porta do túnel (veja [Túneis](#túneis-e-a-respetiva-ordem)).

## A janela

O **Resumo** mostra:

- o **Endereço do servidor MCP**: o endereço público com o caminho secreto. Fica oculto até clicar em **Mostrar**; **Copiar** copia-o;
- o **Túnel** em uso e o respetivo estado;
- o **Endereço local** (`http://127.0.0.1:7676/mcp`) e o ficheiro de definições;
- **Iniciar**, **Parar** e **Reiniciar**, e ainda **Como ligar?**;
- o **Registo**: uma linha por cada chamada de ferramenta que a IA faz (o quê, onde, o resultado e a hora), além de mensagens de ligação e erros. Filtre-o com Tudo / Ferramentas / Ligação / Erros, ou pesquise-o.

![Como ligar](../docs/img/en-help.png)

Se outro DevSpace já estiver em execução na mesma porta (por exemplo, a versão de consola), a janela informa e oferece **Assumir** ou **Só ver**.

O DevSpace pode iniciar-se com o Windows (um atalho na pasta Iniciar) e pode ficar na área de notificação. O ícone na bandeja mostra o estado, e o respetivo menu tem Mostrar, Copiar endereço, Reiniciar e Sair.

## Definições

![Definições](../docs/img/en-settings-dark.png)

| Secção | O que define |
|---|---|
| Endereço local | Endereço de escuta (`127.0.0.1` = só este computador, recomendado) e porta (predefinida `7676`). |
| Pastas | Pastas de projetos que a IA pode abrir; a primeira é a predefinida. **Acesso fora do projeto**: Computador inteiro (predefinido), Pastas indicadas ou Apenas projeto. |
| Aspeto e idioma | 47 idiomas (ou o idioma do Windows), tema Claro, Escuro ou Do sistema, nível de detalhe do registo. |
| Iniciar | Iniciar o servidor e o túnel quando a janela abre (predefinido ativo); iniciar com o Windows; manter o ícone na área de notificação. |
| Túnel | A ordem dos túneis, o domínio do ngrok e o caminho do `ngrok.exe`, um endereço Cloudflare permanente e o respetivo token, o caminho secreto. |
| Atualizações | Verificar atualizações, e se deve verificar ao iniciar (no máximo uma vez por dia). |
| Restaurar | **Restaurar configurações padrão**: o ficheiro atual é guardado como `devspace.toml.bak-<data-hora>`, e o caminho secreto mantém-se, a menos que peça um novo. Cada secção tem também a sua própria ligação **Restaurar padrões**. |

As alterações são guardadas com **Guardar**. Algumas (porta, túnel) aplicam-se após **Reiniciar**; a janela indica quando é necessário.

## Túneis e a respetiva ordem

A app de IA funciona na nuvem, por isso precisa de um endereço HTTPS público que leve ao seu computador. O DevSpace tenta os túneis desde o topo da lista e usa o primeiro que funcionar:

![Ordem dos túneis](../docs/img/en-tunnels-dark.png)

| Túnel | Endereço | O que é necessário |
|---|---|---|
| Endereço Cloudflare permanente | O seu próprio nome de anfitrião, nunca muda | Um domínio na Cloudflare e um token de túnel do Cloudflare Zero Trust; `cloudflared.exe` em `tools`. No Cloudflare, defina o serviço do túnel como `http://127.0.0.1:7677` (porta local + 1). |
| **ngrok (recomendado)** | O seu domínio estático gratuito, nunca muda | Uma conta gratuita no ngrok, `ngrok.exe` em `tools`, o authtoken guardado com `ngrok config add-authtoken`, e o domínio em Definições. |
| Túnel Cloudflare rápido | Aleatório, novo em cada arranque | `cloudflared.exe` em `tools`. Sem conta. |
| pinggy | Aleatório, novo em cada arranque | `ssh.exe` (incluído no Windows). Sem conta; as sessões gratuitas têm tempo limitado. |

Um endereço estável é importante: com um aleatório, tem de colar o novo endereço na app de IA após cada reinício. Por isso, o ngrok com um domínio estático gratuito é a escolha recomendada. Desmarque um túnel para o ignorar, use as setas para alterar a ordem, ou defina `provider = 'off'` no `devspace.toml` para manter o DevSpace apenas local.

Quando o túnel cai (suspensão, mudança de rede, limite do fornecedor), o DevSpace repara e liga-se novamente, passando ao túnel seguinte se for necessário.

## Ligar o ChatGPT, o Claude e o Gemini

Copie o **Endereço do servidor MCP** da janela. Tem o aspeto de `https://name.ngrok-free.app/mcp/<secret>`. Adicione-o à sua app de IA como servidor MCP remoto. O DevSpace usa o transporte Streamable HTTP e não precisa de iniciar sessão (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ative o Developer mode, depois Create → cole o endereço → Authentication: none.
- **Claude** (claude.ai ou a app de ambiente de trabalho): Settings → Connectors → Add custom connector → cole o endereço.
- **Gemini**: o Gemini CLI liga-se a servidores MCP (`"httpUrl"` no seu `settings.json`). A aplicação web do Gemini não tinha conectores personalizados na altura em que isto foi escrito.

Os nomes dos menus nas apps de IA podem variar consoante a versão e o idioma.

O DevSpace foi testado com o ChatGPT. O Claude e o Gemini seguem a mesma norma MCP, mas ainda não foram testados com o DevSpace.

## O que a IA pode fazer

A IA abre uma das suas pastas de projetos como área de trabalho e depois usa estas ferramentas:

| Ferramenta | O que faz |
|---|---|
| `open_workspace`, `open_default_workspace` | Abre uma pasta de projeto (e lê o respetivo `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lê ficheiros, escreve-os, altera partes deles. |
| `mkdir`, `move`, `ls` | Cria pastas, move ou muda o nome, lista. |
| `grep`, `glob` | Pesquisa conteúdos e nomes de ficheiros. |
| `bash`, `bash_jobs` | Executa comandos (PowerShell por predefinição; cmd, pwsh ou bash, se escolher), também os longos em segundo plano, que pode parar a partir da janela. |

## Segurança

- **O caminho secreto.** O endereço público termina em `/mcp/<secret>`. Os pedidos através do túnel sem ele recebem `404`. Impede que estranhos que encontrem o endereço do túnel entrem. Trate o endereço completo como uma palavra-passe. Se vazar, clique em **Gerar novo** em Definições e cole o novo endereço na app de IA.
- **O acesso a todo o disco é o predefinido.** Com "Computador inteiro", a IA pode ler e escrever em qualquer pasta das suas unidades, não só no projeto aberto. Os repositórios de credenciais (chaves SSH, palavras-passe do navegador e semelhantes) e as próprias definições do DevSpace ficam sempre bloqueados. Para limitar o acesso, escolha **Pastas indicadas** ou **Apenas projeto**. Cada acesso fora do projeto é registado em `.devspace-state\outside-access.log`. Isto significa também que a IA pode alterar os programas que o DevSpace inicia (por exemplo `tools\ngrok.exe`) e executar comandos com os seus direitos de utilizador, por isso use-o apenas com apps e chats de IA em que confie.
- **O tráfego do túnel tem porta própria.** Os túneis encaminham para uma porta separada em `127.0.0.1` (porta local + 1, predefinida `7677`). Tudo o que chega lá é considerado proveniente da internet e exige o caminho secreto, quaisquer que sejam os respetivos cabeçalhos. A porta local responde apenas a programas deste computador; os pedidos de programas de túnel, com cabeçalhos de encaminhamento ou com um cabeçalho `Host` repetido, são recusados ou tratados como remotos. Esta porta nunca muda sozinha: se estiver ocupada, o DevSpace não arranca e indica o programa que a está a usar. A janela e a consola mostram a porta do túnel.
- **Os segredos do próprio DevSpace estão bloqueados.** O `devspace.toml` e todas as cópias dele (por exemplo `devspace.toml.bak-...`), a pasta `.devspace-state` e o `cloudflare-tunnel.json` não podem ser lidos nem alterados pelas ferramentas de ficheiros, em qualquer pasta e em qualquer modo de acesso.
- **Desativar o caminho secreto** com um túnel configurado pede confirmação, e a janela mostra um aviso vermelho enquanto estiver desativado.
- **Os comandos são executados como você.** A ferramenta `bash` executa comandos com os direitos da sua conta Windows. Ligue apenas apps de IA em que confie, e acompanhe o registo.
- **Só local.** Com `provider = 'off'`, nada é acessível do exterior; o servidor escuta em `127.0.0.1`.

## Atualizações

**Definições → Atualizações → Verificar atualizações** verifica as [versões do GitHub](https://github.com/snakex21/devspace-go/releases) deste repositório. Com "Verificar ao iniciar o DevSpace (no máximo uma vez por dia)" ativo (predefinido), verifica no máximo uma vez por dia e apenas informa; nada é instalado sem o seu clique.

**Baixar e instalar** transfere o `devspace-gui.exe`, o `devspace.exe` e o `SHA256SUMS`, e verifica os dois ficheiros contra as somas. Se uma soma não corresponder, nada muda. Caso contrário, o DevSpace fecha-se, substitui os seus ficheiros, guarda os anteriores como `.old` e volta a arrancar. **Novidades** mostra as notas da versão. **Restaurar a versão anterior** repõe os ficheiros `.old`.

O `devspace.toml` e a pasta `.devspace-state` não são afetados por uma atualização. No Linux e no macOS não há atualização automática: transfira o novo pacote em Releases.

## Resolução de problemas

| Problema | O que fazer |
|---|---|
| "Port 7676 is in use" | Outro programa usa a porta. A janela indica qual; escolha outra porta em Definições, ou feche o outro programa. Se for outro DevSpace, use Assumir. |
| O túnel não arranca | Verifique o registo (filtro Ligação). No caso do ngrok: o `ngrok.exe` está em `tools`, o authtoken está guardado, o domínio está correto? O DevSpace tenta então o túnel seguinte. |
| A app de IA não consegue ligar | Copie o endereço novamente (tem de terminar no seu caminho secreto), confirme que o estado é "A funcionar" e que o túnel mostra "ngrok — a funcionar". Com um túnel aleatório, o endereço muda a cada arranque. |
| O endereço mudou após um reinício | Use um túnel estável: ngrok com um domínio estático ou um endereço Cloudflare permanente. |
| As definições ficaram erradas | Definições → Restaurar → Restaurar configurações padrão. O ficheiro antigo fica como `devspace.toml.bak-...`. |
| O DevSpace fechou-se inesperadamente | Arranca de novo sozinho e mostra um relatório curto na vez seguinte. O registo completo está em `.devspace-state\logs`. |

## Compilar a partir do código-fonte

O DevSpace 3 está escrito em [Zig](https://ziglang.org) 0.15.2 e não tem outras dependências.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

O `zig.cmd` executa o compilador fixado em `tools\` (veja [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). A GUI e os testes de resiliência estão em `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) e [docs/RESILIENCE.md](../docs/RESILIENCE.md) descrevem o design e os resultados dos testes.

As versões anteriores à 3.0 foram escritas em Go. Esse código está no histórico do git (a etiqueta ou o commit anterior à mudança); o DevSpace 3 lê uma vez o `.devspace\config.json` antigo dessas versões e escreve a partir dele o `devspace.toml`.

Para as licenças das partes incluídas, veja [NOTICE.md](../NOTICE.md).
