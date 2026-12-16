# DevSpace

[English](../README.md) · [Polski](pl.md) · [outros idiomas](../README.md)

**Deixe o ChatGPT, o Claude ou outra app de IA trabalhar nos projetos do seu computador Windows.**

O DevSpace é um pequeno servidor MCP local para Windows. A sua app de IA liga-se a ele através de um túnel público e pode então ler, pesquisar, editar e executar código nas suas pastas locais. Os ficheiros permanecem no seu computador, e nada é carregado para um serviço adicional: o DevSpace apenas abre o túnel e responde aos pedidos da app de IA.

![Janela do DevSpace, em execução](../docs/img/en-overview-dark.png)

## Índice

- [Início rápido](#início-rápido)
- [A janela](#a-janela)
- [Definições](#definições)
- [Túneis e a sua ordem](#túneis-e-a-sua-ordem)
- [Ligar o ChatGPT, o Claude e o Gemini](#ligar-o-chatgpt-o-claude-e-o-gemini)
- [O que a IA pode fazer](#o-que-a-ia-pode-fazer)
- [Segurança](#segurança)
- [Atualizações](#atualizações)
- [Resolução de problemas](#resolução-de-problemas)
- [Compilar a partir do código-fonte](#compilar-a-partir-do-código-fonte)

## Início rápido

1. Transfira o `devspace-gui.exe` a partir de [Releases](https://github.com/snakex21/devspace-go/releases) e coloque-o na sua própria pasta, por exemplo `C:\DevSpace`. O `devspace.exe` é o mesmo servidor sem janela, para consola.
2. Para um endereço público estável, obtenha uma conta gratuita no [ngrok](https://ngrok.com). Coloque o `ngrok.exe` numa pasta `tools` ao lado do DevSpace, execute `ngrok config add-authtoken <your token>` uma vez e copie o seu domínio estático gratuito (por exemplo `name.ngrok-free.app`) do painel do ngrok.
3. Faça duplo clique em `devspace-gui.exe`. No primeiro arranque, escreve ao lado dele um `devspace.toml` comentado e inicia o servidor e o túnel.
4. Em **Definições**, adicione as suas pastas de projetos e cole o domínio do ngrok; depois clique em **Guardar** e em **Reiniciar**.
5. Clique em **Copiar** ao lado de "Endereço do servidor MCP" e adicione esse endereço na sua app de IA (veja [Ligação](#ligar-o-chatgpt-o-claude-e-o-gemini)).

Não são necessários instalador nem linha de comandos. Todas as definições estão na janela e no `devspace.toml`; ambos ficam sincronizados.

## A janela

O **Resumo** mostra:

- o **Endereço do servidor MCP**: o endereço público com o caminho secreto. Fica oculto até clicar em **Mostrar**; o **Copiar** copia-o;
- o **Túnel** em utilização e o respetivo estado;
- o **Endereço local** (`http://127.0.0.1:7676/mcp`) e o ficheiro de definições;
- o **Iniciar**, o **Parar** e o **Reiniciar**, e o **Como ligar?**;
- o **Registo**: uma linha por cada chamada de ferramenta que a IA faz (o quê, onde, o resultado e a hora), mais mensagens de ligação e erros. Filtre-o com Tudo / Ferramentas / Ligação / Erros, ou pesquise nele.

![Como ligar](../docs/img/en-help.png)

Se outro DevSpace já estiver em execução na mesma porta (por exemplo, a versão de consola), a janela informa isso e oferece **Assumir** ou **Só ver**.

O DevSpace pode iniciar-se com o Windows (um atalho na pasta Iniciar) e pode ficar na área de notificação. O ícone da bandeja mostra o estado, e o respetivo menu tem Mostrar, Copiar endereço, Reiniciar e Sair.

## Definições

![Definições](../docs/img/en-settings-dark.png)

| Secção | O que define |
|---|---|
| Endereço local | Endereço de escuta (`127.0.0.1` = apenas este computador, recomendado) e porta (predefinição `7676`). |
| Pastas | As pastas de projetos que a IA pode abrir; a primeira é a predefinida. **Acesso fora do projeto**: Computador inteiro (predefinição), Pastas indicadas ou Apenas projeto. |
| Aspeto e idioma | 48 idiomas (ou o idioma do Windows), tema Claro, Escuro ou Do sistema, e o nível de detalhe do registo. |
| Iniciar | Iniciar o servidor e o túnel quando a janela abre (predefinido ativo); iniciar com o Windows; manter o ícone na área de notificação. |
| Túnel | A ordem dos túneis, o domínio do ngrok e o caminho do `ngrok.exe`, um endereço Cloudflare permanente e o respetivo token, o caminho secreto. |
| Atualizações | Verificar atualizações, e se deve verificar ao arrancar (no máximo uma vez por dia). |
| Restaurar | **Restaurar configurações padrão**: o ficheiro atual é guardado como `devspace.toml.bak-<date-time>`, e o caminho secreto mantém-se, salvo se pedir um novo. Cada secção também tem a sua própria ligação **Restaurar padrões**. |

As alterações são guardadas com **Guardar**. Algumas (porta, túnel) aplicam-se após **Reiniciar**; a janela indica quando.

## Túneis e a sua ordem

A app de IA funciona na nuvem, por isso precisa de um endereço HTTPS público que leve ao seu computador. O DevSpace tenta os túneis a partir do topo da lista e usa o primeiro que funcionar:

![Ordem dos túneis](../docs/img/en-tunnels-dark.png)

| Túnel | Endereço | O que requer |
|---|---|---|
| Endereço Cloudflare permanente | O seu próprio nome de anfitrião, nunca muda | Um domínio na Cloudflare e um token de túnel do Cloudflare Zero Trust; `cloudflared.exe` na pasta `tools`. |
| **ngrok (recomendado)** | O seu domínio estático gratuito, nunca muda | Uma conta ngrok gratuita, `ngrok.exe` em `tools`, o authtoken guardado com `ngrok config add-authtoken`, e o domínio em Definições. |
| Túnel Cloudflare rápido | Aleatório, novo em cada arranque | `cloudflared.exe` em `tools`. Sem conta. |
| pinggy | Aleatório, novo em cada arranque | `ssh.exe` (incluído no Windows). Sem conta; as sessões gratuitas têm tempo limitado. |

Um endereço estável é importante: com um aleatório, tem de colar o novo endereço na app de IA após cada reinício. É por isso que o ngrok com um domínio estático gratuito é a escolha recomendada. Desmarque um túnel para o ignorar, use as setas para alterar a ordem, ou defina `provider = 'off'` no `devspace.toml` para manter o DevSpace apenas local.

Quando o túnel cai (suspensão, mudança de rede, limite do fornecedor), o DevSpace apercebe-se e liga-se de novo, passando ao túnel seguinte se necessário.

## Ligar o ChatGPT, o Claude e o Gemini

Copie o **Endereço do servidor MCP** a partir da janela. Tem este aspeto: `https://name.ngrok-free.app/mcp/<secret>`. Adicione-o à sua app de IA como servidor MCP remoto. O DevSpace usa o transporte Streamable HTTP e não requer início de sessão (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → ative o Developer mode, depois Create → cole o endereço → Authentication: none.
- **Claude** (claude.ai ou a app de ambiente de trabalho): Settings → Connectors → Add custom connector → cole o endereço.
- **Gemini**: a Gemini CLI liga-se a servidores MCP (`"httpUrl"` no seu ficheiro `settings.json`). A aplicação web do Gemini não tinha conectores personalizados quando isto foi escrito.

Os nomes dos menus nas apps de IA podem variar consoante a versão e o idioma.

O DevSpace foi testado com o ChatGPT. O Claude e o Gemini seguem o mesmo padrão MCP, mas ainda não foram testados com o DevSpace.

## O que a IA pode fazer

A IA abre uma das suas pastas de projetos como área de trabalho e depois usa estas ferramentas:

| Ferramenta | O que faz |
|---|---|
| `open_workspace`, `open_default_workspace` | Abre uma pasta de projeto (e lê o respetivo `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Lê ficheiros, escreve-os, altera partes deles. |
| `mkdir`, `move`, `ls` | Cria pastas, move ou muda o nome, lista. |
| `grep`, `glob` | Pesquisa no conteúdo e nos nomes de ficheiros. |
| `bash`, `bash_jobs` | Executa comandos (PowerShell por predefinição; cmd, pwsh ou bash se escolher), também os longos em segundo plano, que pode parar a partir da janela. |

## Segurança

- **O caminho secreto.** O endereço público termina em `/mcp/<secret>`. Os pedidos através do túnel sem ele recebem `404`. Mantém afastados os estranhos que encontrem o endereço do seu túnel. Trate o endereço completo como uma palavra-passe. Se for divulgado, clique em **Gerar novo** em Definições e cole o novo endereço na app de IA.
- **O acesso a todo o disco é a predefinição.** Com "Computador inteiro", a IA pode ler e escrever em qualquer pasta das suas unidades, não apenas no projeto aberto. Os repositórios de credenciais (chaves SSH, palavras-passe do navegador e semelhantes) e as próprias definições do DevSpace estão sempre bloqueados. Para limitar o acesso, escolha **Pastas indicadas** ou **Apenas projeto**. Cada acesso fora do projeto é registado em `.devspace-state\outside-access.log`.
- **Os comandos executam-se como você.** A ferramenta `bash` executa comandos com os direitos da sua conta Windows. Ligue apenas apps de IA em que confie e acompanhe o registo.
- **Apenas local.** Com `provider = 'off'`, nada é acessível do exterior; o servidor escuta em `127.0.0.1`.

## Atualizações

**Definições → Atualizações → Verificar atualizações** verifica as [versões do GitHub](https://github.com/snakex21/devspace-go/releases) deste repositório. Com o "Verificar ao iniciar o DevSpace (no máximo uma vez por dia)" ativo (predefinido), verifica no máximo uma vez por dia e apenas informa; nada é instalado sem o seu clique.

O **Baixar e instalar** transfere `devspace-gui.exe`, `devspace.exe` e `SHA256SUMS`, e verifica os dois ficheiros contra as somas. Se uma soma não corresponder, nada muda. Caso contrário, o DevSpace fecha-se, substitui os seus ficheiros, guarda os anteriores como `.old` e volta a arrancar. O **Novidades** mostra as notas de lançamento. O **Restaurar a versão anterior** repõe os ficheiros `.old`.

O seu `devspace.toml` e a pasta `.devspace-state` não são alterados por uma atualização.

## Resolução de problemas

| Problema | O que fazer |
|---|---|
| "Port 7676 is in use" | Outro programa usa a porta. A janela indica qual; escolha outra porta em Definições, ou feche o outro programa. Se for outro DevSpace, use Assumir. |
| O túnel não arranca | Verifique o registo (filtro Ligação). Para o ngrok: o `ngrok.exe` está em `tools`, o authtoken está guardado, o domínio está correto? O DevSpace tenta então o túnel seguinte. |
| A app de IA não consegue ligar-se | Copie o endereço novamente (tem de terminar com o caminho secreto), confirme que o estado é "A funcionar" e que o túnel mostra "ngrok — a funcionar". Com um túnel aleatório, o endereço muda a cada arranque. |
| O endereço mudou após um reinício | Use um túnel estável: ngrok com um domínio estático, ou um endereço Cloudflare permanente. |
| As definições correram mal | Definições → Restaurar → Restaurar configurações padrão. O ficheiro antigo fica como `devspace.toml.bak-...`. |
| O DevSpace fechou-se inesperadamente | Reinicia-se sozinho e, da próxima vez, mostra um relatório curto. O registo completo está em `.devspace-state\logs`. |

## Compilar a partir do código-fonte

O DevSpace 3 está escrito em [Zig](https://ziglang.org) 0.15.2 e não tem outras dependências.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

O `zig.cmd` executa o compilador fixado a partir de `tools\` (veja [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Os testes da GUI e de resiliência estão em `tests\`; o [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), o [docs/DESIGN.md](../docs/DESIGN.md) e o [docs/RESILIENCE.md](../docs/RESILIENCE.md) descrevem o desenho e os resultados dos testes.

As versões anteriores à 3.0 foram escritas em Go. Esse código está no histórico do git (uma etiqueta ou commit anterior à mudança); o DevSpace 3 lê uma vez o antigo `.devspace\config.json` e escreve a partir dele o `devspace.toml`.

Consulte o [NOTICE.md](../NOTICE.md) para as licenças das partes incluídas.
