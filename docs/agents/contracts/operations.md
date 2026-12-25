---
framework: dedalo
contract: operations
version: 1
used_by: [setup-project, write-rules, shape-product, plan-cards, run-card, attack-local, watch-pr, watch-health]
---

# Operações, capacidades e portabilidade

As skills não presumem modelo, agente, linguagem de programação nem ferramenta. O que é
específico do projeto ou do ambiente está em `docs/agents/` e é resolvido em tempo de execução
pelas regras abaixo.

## Operações

As skills pedem **operações abstratas** (`tracker.create`, `host.pr.create`, `notify.send`…),
nunca o comando de uma ferramenta. Cada operação é ligada a um meio concreto nas tabelas
"Operações" de `tracker.md`, `repo.md`, `notify.md` e `health.md`. Uma operação pode ter várias
ligações, em ordem de preferência.

| Meio | Significado |
| :--- | :--- |
| `cli` | Comando de terminal (ex.: CLI do host ou do tracker) |
| `mcp` | Ferramenta de um servidor MCP: `<servidor>.<ferramenta>` |
| `api` | Chamada HTTP; a credencial vem de uma variável de ambiente nomeada |
| `file` | Editar arquivo no repositório (ex.: tracker local) |
| `manual` | O agente prepara o conteúdo exato e um humano executa |

Para executar uma operação:
1. Use a primeira ligação cujo meio existe nesta sessão: CLI instalada e autenticada,
   ferramenta MCP presente ou variável de ambiente definida.
2. Se nenhuma estiver disponível, use `manual`: mostre exatamente o que fazer (texto pronto e
   destino) e peça a um humano. Em sessão não interativa, isso é **B7**.
3. Não improvise outra integração. Se um meio que não está na tabela resolveria, proponha-o e espere o
   "ok" antes de usar; aprovado, inclua-o no arquivo. Em sessão não interativa, vale a regra 2.

## Capacidades do agente

| Capacidade | Usada por | Se o agente não tiver |
| :--- | :--- | :--- |
| Ler/escrever arquivos e executar comandos | todas | Obrigatória. Sem ela, a skill só produz instruções para um humano executar |
| Perguntar ao usuário | setup-project, write-rules, shape-product, plan-cards | Termine a resposta com as perguntas numeradas e retome quando vierem as respostas |
| Sessão interativa | todas | Em sessão não interativa (CI, background), decisão que exigiria pergunta vira park **B6** |
| Invocar outra skill pelo nome | run-card → attack-local, watch-pr | Leia `<skills_dir>/<nome>/SKILL.md` (ver `README.md`) e siga-o |
| Contexto isolado (subagente) | attack-local | Mesmo contexto, mas escreva as hipóteses a partir do diff, do card e das regras *antes* de reler a implementação |
| Agendamento / espera longa | watch-pr, watch-health | Polling com backoff até o timeout; depois salve o estado e saia com a instrução de retomada |
| Shell POSIX (bash) | scripts auxiliares | Os scripts são atalhos. Siga o algoritmo descrito na skill com as ferramentas que tiver |

## Idioma

- Todo texto para humanos (PRDs, cards, comentários, PRs, commits, notificações) usa o idioma
  de `README.md` → `language`. Os rótulos dos templates deste contrato são traduzidos.
- Não se traduzem: marcadores (`[dedalo:…]`), IDs (`B1`, `RF-1`, `R-ARQ-001`, `A-3`), chaves
  de frontmatter, nomes de estados do contrato e veredictos (`KILLED`, `SURVIVED`,
  `INCONCLUSIVE`, `OK`, `BREACH`, `UNKNOWN`). É isso que mantém as skills interoperáveis entre times e agentes.

## Stack

Comandos de build, teste e lint vêm só de `validation.md`. Regras de código vêm só de
`instructions.md`. Caminhos, comandos e bibliotecas nos exemplos das skills são ilustrativos:
traduza para a stack do projeto. Não introduza ferramenta, linguagem ou dependência que o
projeto não usa sem decisão humana (**B6**).
