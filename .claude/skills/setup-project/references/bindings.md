# Ligações conhecidas para as operações

Pontos de partida para as tabelas "Operações" de `tracker.md`, `repo.md` e `notify.md`. As de
`health.md` estão em `watch-health/references/providers.md`.
**Teste cada ligação antes de gravar.** CLIs mudam de versão. Ferramenta que não está aqui
também serve: o que importa é cumprir o contrato da operação. Sem meio automático, use
`manual`.

## Sumário
1. Hosts de código: GitHub, GitLab, Azure DevOps, Bitbucket, Gitea/Forgejo
2. Trackers: issues do host, Linear, Jira, Trello, Azure Boards, local
3. Notificação
4. Ligações via MCP

## 1. Hosts de código

### GitHub (`gh`)

| Operação | Como |
| :--- | :--- |
| `host.pr.create` | `gh pr create --base <default_branch> --title "{title}" --body-file {body_file} --label {label} [--reviewer <r>] [--draft]` |
| `host.pr.snapshot` | Adaptador: `bash <skills_dir>/watch-pr/scripts/github-pr-snapshot.sh {pr}`. Sem bash: `gh pr view {pr} --json state,isDraft,mergeable,mergeStateStatus,reviewDecision,reviews,mergedAt,headRefOid`, `gh pr checks {pr} --json name,state,bucket,link`, `gh api graphql` (reviewThreads com `isResolved`) e `gh api repos/{owner}/{repo}/issues/{pr}/comments` |
| `host.pr.search` | `gh pr list --state open --search "{text}" --json number,title,files` |
| `host.pr.comment` | `gh pr comment {pr} --body-file {body_file}`; editar: `gh api -X PATCH repos/{owner}/{repo}/issues/comments/{comment} -F body=@{body_file}` |
| `host.pr.reply` | `gh api repos/{owner}/{repo}/pulls/{pr}/comments/{comment}/replies -F body=@{body_file}` |
| `host.pr.resolve` | `gh api graphql -f query='mutation($id:ID!){resolveReviewThread(input:{threadId:$id}){thread{isResolved}}}' -f id={thread}` |
| `host.pr.draft` / `ready` | `gh pr ready {pr} --undo` / `gh pr ready {pr}` |
| `host.pr.label` | `gh pr edit {pr} --add-label {label}` / `--remove-label` |
| `host.pr.reviewers` | `gh pr edit {pr} --add-reviewer <login ou org/time>` |
| `host.pr.update_branch` | `gh pr update-branch {pr} [--rebase]` |
| `host.pr.merge` | `gh pr merge {pr} --<merge_strategy> [--delete-branch]`; auto: `gh pr merge {pr} --auto --<merge_strategy>` |
| `host.ci.logs` | `gh run view {run} --log-failed` |
| `host.ci.rerun` | `gh run rerun {run} --failed` |
| `host.label.create` | `gh label create "{label}" --color <hex> --description "<texto>"` |
| `host.security.private_report` | Security advisory privado: `gh api -X POST repos/{owner}/{repo}/security-advisories ...` ou `manual` (aba Security) |

Em comentários de linha, o `databaseId` (número) é usado para responder e o ID de nó
(GraphQL) para resolver a thread.

### GitLab (`glab`)

| Operação | Como |
| :--- | :--- |
| `host.pr.create` | `glab mr create -b <default_branch> -t "{title}" -d "$(cat {body_file})" -l {label} [--reviewer <r>] [--draft]` |
| `host.pr.snapshot` | `glab mr view {pr} --output json` + `glab api projects/:id/merge_requests/{pr}/discussions --paginate` (filtrar `resolvable && !resolved`) + `glab ci status` |
| `host.pr.search` | `glab mr list --search "{text}"` |
| `host.pr.comment` | `glab mr note {pr} -m "<texto>"` |
| `host.pr.reply` | `glab api -X POST projects/:id/merge_requests/{pr}/discussions/{thread}/notes -f body="<texto>"` |
| `host.pr.resolve` | `glab api -X PUT projects/:id/merge_requests/{pr}/discussions/{thread} -f resolved=true` |
| `host.pr.draft` / `ready` | `glab mr update {pr} --draft` / `--ready` |
| `host.pr.label` | `glab mr update {pr} --label {label}` / `--unlabel` |
| `host.pr.update_branch` | `glab mr rebase {pr}` |
| `host.pr.merge` | `glab mr merge {pr} [--squash]`; auto: `--when-pipeline-succeeds` |
| `host.ci.logs` | `glab ci trace <job>` |
| `host.ci.rerun` | `glab ci retry <job>` |
| `host.label.create` | `glab label create -n "{label}" -c "#<hex>"` |

### Azure DevOps (`az repos`, `az pipelines`)

`az repos pr create --title ... --description ... --source-branch ... --target-branch ... [--draft]`,
`az repos pr show --id {pr}`, `az repos pr update --id {pr} --status completed` (merge),
`az repos pr reviewer add`, `az pipelines runs list/show`. Threads e respostas pela API REST
(`.../pullRequests/{pr}/threads`). Verifique a versão da extensão `azure-devops`.

### Bitbucket, Gitea/Forgejo e outros

Bitbucket: API REST com token em variável de ambiente. Gitea/Forgejo: CLI `tea` (`tea pr
create`, `tea pr list`) ou API REST. Sem CLI ou API utilizável: `manual`.

## 2. Trackers

### Issues do host (GitHub/GitLab)
| Operação | GitHub | GitLab |
| :--- | :--- | :--- |
| `tracker.read` | `gh issue view {id} --comments` | `glab issue view {id} --comments` |
| `tracker.search` | `gh issue list --search "{text}" --state all -L 20` | `glab issue list --search "{text}" --all` |
| `tracker.list_ready` | `gh issue list --label "<label do ready>"` (ou campo do Projects) | `glab issue list --label "<label>"` |
| `tracker.create` | `gh issue create --title "{title}" --body-file {body_file} --label {label}` | `glab issue create -t "{title}" -d "$(cat {body_file})" -l {label}` |
| `tracker.move` | troca de label; Projects v2: `gh project item-edit ...`; `done` = `gh issue close` | troca de label/board; `done` = `glab issue close` |
| `tracker.comment` | `gh issue comment {id} --body-file {body_file}` | `glab issue note {id} -m "<texto>"` |
| `tracker.label` | `gh issue edit {id} --add-label/--remove-label {label}` | `glab issue update {id} --label/--unlabel {label}` |
| `tracker.assign` | `gh issue edit {id} --add-assignee @me` | `glab issue update {id} --assignee @me` |
| `tracker.create_epic` | issue com label `epic` + sub-issues, ou milestone | epic (se disponível) ou milestone |

### Linear
API GraphQL (`https://api.linear.app/graphql`, credencial em variável de ambiente), CLI da
comunidade ou servidor MCP. Estados = workflow states do time; labels nativas; épico =
project ou parent issue.

### Jira
CLI oficial da Atlassian (`acli`), CLIs da comunidade, API REST v3 ou servidor MCP. Mover de
estado é *transition*: liste as transições disponíveis e associe aos estados do contrato.

### Trello
API REST (key + token em variáveis de ambiente) ou servidor MCP. Estado = lista (coluna);
labels = labels do board, criadas com os nomes do contrato; épico = card com checklist de
links.

### Azure Boards
`az boards work-item show/create/update`, `az boards query`. Estado = campo `System.State`.

### Local (sem tracker)
Meio `file`. Cards em `docs/cards/<id>-<slug>.md` com frontmatter `id`, `state`, `labels`,
`depends_on`, `lock`; IDs sequenciais `C-001`. Mover/rotular = editar o frontmatter.
Comentar = acrescentar à seção `## Log` no fim do arquivo. Buscar = busca textual na pasta.

## 3. Notificação

| Meio | Exemplo |
| :--- | :--- |
| Comentário (fallback universal) | `tracker.comment` no card ou `host.pr.comment` no PR, mencionando o responsável |
| Webhook de chat | `curl -sS -X POST "$<SECRET_ENV>" -H 'Content-Type: application/json' --data @{body_file}` |
| CLI/MCP de chat ou e-mail | ferramenta equivalente disponível ao time |
| `manual` | o agente escreve o aviso na conversa, ou o devolve ao orquestrador que o chamou; sem webhook nem segredo |

## 4. Ligações via MCP

Servidores MCP são um meio válido (`mcp`), mas existem só nos agentes configurados para
eles. Registre a ferramenta (`<servidor>.<ferramenta>`) e, sempre que possível, uma
alternativa `cli` ou `api` logo abaixo, para que agentes sem esse servidor também funcionem.
