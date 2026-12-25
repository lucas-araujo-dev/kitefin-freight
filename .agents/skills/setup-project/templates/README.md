---
framework: dedalo
contract_version: 2
configured_at: {{YYYY-MM-DD}}
language:
  conversation: {{idioma com o usuário, ex.: pt-BR}}
  docs: {{idioma de PRDs, cards, comentários e PRs}}
  code: {{idioma de identificadores e comentários no código}}
  commits: {{idioma das mensagens de commit}}
skills_dir: {{onde as skills estão instaladas para este repo, ex.: .agents/skills | instaladas no agente de cada pessoa}}
agent_files: [{{arquivos de instrução de agente vinculados, ex.: AGENTS.md, CLAUDE.md}}]
---

# Configuração dos agentes

Fonte única da verdade para as skills do Dédalo neste repositório, válida para qualquer
agente e qualquer modelo. Edite à vontade: os agentes leem estes arquivos a cada execução.
Para redetectar tudo, rode a skill `setup-project`.

| Arquivo | Conteúdo | Lido por |
| :--- | :--- | :--- |
| [workflow.md](workflow.md) | Valores que o time ajusta (autonomia, limites, pastas) e índice dos contratos | todas |
| [contracts/](contracts/) | Regras compartilhadas entre as skills: operações, card, autonomia, bloqueios, mudança, orçamento de diff, veredictos | cada skill lê só os que usa |
| [tracker.md](tracker.md) | Onde ficam os cards e as operações `tracker.*` | shape-product, plan-cards, run-card, attack-local, watch-pr, watch-health |
| [repo.md](repo.md) | Host, branches, commits, PR, merge, orçamento de diff e as operações `host.*` | plan-cards, run-card, attack-local, watch-pr, watch-health |
| [review.md](review.md) | Quem revisa, aprovações, rodadas | run-card, watch-pr |
| [notify.md](notify.md) | Para onde vão os avisos (`notify.send`) | run-card, attack-local, watch-pr, watch-health |
| [validation.md](validation.md) | Comandos de validação e baseline | run-card, attack-local, watch-pr |
| [observability.md](observability.md) | Logs, métricas, traces e convenções | write-rules, run-card |
| [health.md](health.md) | Provedor, consultas, limites e SLOs de produção (`health.*`) | watch-health, watch-pr |

## Regras de código

`instructions.md` na raiz e em módulos contêm as regras imperativas do código (geradas por
`write-rules`). Ao alterar um arquivo, aplique as regras da raiz e de cada `instructions.md`
no caminho até o arquivo. A mais próxima prevalece quando declara que sobrescreve outra.

## Pendências da configuração

{{lista de itens marcados "TODO confirmar", ou "Nenhuma."}}
