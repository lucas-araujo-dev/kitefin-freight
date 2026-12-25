---
host: {{github | gitlab | bitbucket | azure-devops | gitea | other}}
remote: {{origin}}
default_branch: {{main}}
branch_pattern: '{type}/{card}-{slug}'          # default; type = feat|fix|chore|refactor|test
commit_convention: {{conventional | ticket-prefix | free}}
commit_example: '{{exemplo real tirado do histórico}}'
pr_template: {{caminho no repo, URL do padrão da organização, ou none}}   # none: modelo padrão do run-card
pr_title_pattern: '[{card}] {title}'            # default
pr_labels: [agent:pr]
draft_first: {{false}}           # abrir PR como draft até o watch-pr confirmar CI verde
merge_strategy: {{squash | rebase | merge}}
merge_policy: {{human}}          # human: só humanos mergeiam | auto-merge: agente liga o auto-merge após aprovação | agent: agente mergeia quando todos os gates passam
delete_branch_after_merge: {{true}}
diff_budget_lines: {{300}}       # linhas adicionadas + removidas por PR; o card pode baixar; subir exige autorização humana
diff_budget_count_tests: {{true}}   # false: só produção conta. Regressões do attack-local são sempre isentas
diff_budget_exclude:             # globs: lockfiles, gerados, snapshots da stack do projeto
  - '{{ex.: *.lock}}'
  - '{{ex.: *generated*}}'
protected_paths: []              # caminhos que sempre exigem decisão humana (B6)
---

# Repositório

{{Uma frase sobre o host e o fluxo (ex.: trunk-based, PRs curtos para main, squash).}}

## Operações

Ligações testadas no setup (ver `contracts/operations.md`). "PR" aqui vale para pull
request, merge request ou equivalente do host. `{pr}`, `{run}`, `{thread}`, `{comment}`,
`{body_file}`, `{label}` e `{branch}` são substituídos pelo agente.

| Operação | Meio | Como |
| :--- | :--- | :--- |
| `host.pr.create` (título, corpo, base, labels, reviewers, draft) | {{cli/mcp/api/manual}} | {{...}} |
| `host.pr.snapshot` (estado, mergeável, checks, se há CI, último relatório de ataque, reviews, threads não resolvidas com IDs, comentários gerais) | | {{...}} |
| `host.pr.search` (PRs abertos por termo ou arquivo) | | {{...}} |
| `host.pr.comment` (criar ou editar comentário geral) | | {{...}} |
| `host.pr.reply` (responder numa thread de review) | | {{...}} |
| `host.pr.resolve` (resolver thread) | | {{...}} |
| `host.pr.draft` / `host.pr.ready` | | {{...}} |
| `host.pr.label` (adicionar/remover) | | {{...}} |
| `host.pr.reviewers` (pedir revisão) | | {{...}} |
| `host.pr.update_branch` (atualizar com a base) | | {{...}} |
| `host.pr.merge` (com `merge_strategy`; variante auto-merge) | | {{...}} |
| `host.ci.logs` (logs do job que falhou) | | {{...}} |
| `host.ci.rerun` (reexecutar só o que falhou) | | {{...}} |
| `host.label.create` | | {{...}} |
| `host.security.private_report` (canal privado para vulnerabilidade) | | {{...}} |

## Observações

{{Ex.: "CI só roda em PRs não-draft", "main exige 1 aprovação e os checks X e Y",
"hooks de pre-commit instalados".}}
