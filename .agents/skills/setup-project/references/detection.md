# Heurísticas de detecção

Princípio: descubra o que o projeto **usa**, em qualquer linguagem e com qualquer ferramenta.
As tabelas abaixo são pistas frequentes, não uma lista fechada. Algo que não aparece aqui
continua válido se a evidência mostrar que o projeto usa.

## Sumário
1. Tracker
2. Repo e host
3. Review
4. Notificador
5. Validação
6. Labels
7. Observabilidade
8. Idioma
9. Agentes (arquivos de instrução e skills)

## 1. Tracker

Sinais em ordem de força:
1. Links para cards em PRs/commits recentes (`/issues/`, `/browse/ABC-1`, `linear.app`,
   `trello.com/c/`, `dev.azure.com/.../_workitems`).
2. Padrão de ID em branches e commits: `#123` (issues do host) ou `ABC-123` (Jira, Linear,
   YouTrack e outros; desempate pelos links).
3. Templates de issue no repo; issues abertas no host.
4. CLIs, APIs ou servidores MCP de tracker disponíveis.
5. Nada disso → `local` (cards em `docs/cards/`).

Estados: liste as colunas/status reais e associe aos 6 estados do contrato. Sem quadro,
estado é label (`status:*`, nomes em § 6), com `done` = card fechado.

## 2. Repo e host

- Host: URL do remote. Branch padrão: `git symbolic-ref refs/remotes/origin/HEAD`. Em repo novo,
  sem `origin/HEAD`: `origin/main` ou `origin/master`, se existir; senão a branch atual
  (`git branch --show-current`); em último caso, `main`. Fora do primeiro caso, confirme na rodada
  de perguntas.
- Padrão de branch: `git branch -r --sort=-committerdate`.
- Convenção de commit: nos últimos 30 assuntos, ≥ 70% `tipo(escopo): ...` → conventional;
  `ABC-123 ...` → ticket-prefix.
- Estratégia de merge: commits de merge na branch padrão vs. assuntos com `(#123)`
  (squash), ou as configurações do host, quando legíveis.
- Template de PR: procure `*pull_request_template*`, `*merge_request_templates*`,
  `PULL_REQUEST_TEMPLATE*` em qualquer pasta de configuração do host. Sem um no repo, veja se há
  padrão da organização (no GitHub, o repositório `<org>/.github`: `gh api
  repos/<org>/.github/contents/PULL_REQUEST_TEMPLATE.md`, ou o mesmo arquivo em `.github/` e
  `docs/`; no GitLab, o template do grupo). Nenhum dos dois: `none`, e o `run-card` usa o modelo
  padrão dele. Não crie um template no repo sem o time pedir.

## 3. Review

- `CODEOWNERS` (qualquer local que o host aceite). Áreas com owners são candidatas a
  `protected_paths`, só se o time confirmar.
- Bots: arquivos de config na raiz ou na pasta do host; autores `*[bot]` em reviews recentes.
- Aprovações exigidas: proteção da branch, quando legível; senão pergunte (default 1).

## 4. Notificador

Preferência: o que o time já usa (chat, e-mail) via CLI/API/MCP → comentário no card ou no
PR, que sempre funciona e é o default seguro. Quem acompanha o agente pela própria conversa, ou por
um orquestrador, pode usar o canal `manual`: o aviso vai no chat, sem webhook. Nunca grave URL de webhook ou token no repo.

## 5. Validação

1. Extraia os comandos dos workflows de CI (`run:`, `script:`, `steps`, `command:`...).
2. Associe cada um a uma etapa: format, lint, typecheck, test, integration, build, security.
3. Ache o **comando focado** (um arquivo ou diretório). Todo runner de teste tem um: procure
   na documentação do runner que o projeto usa. Exemplos ilustrativos:

| Runner (exemplo) | test_focused |
| :--- | :--- |
| Jest / Vitest | `npx vitest run {path}` |
| pytest | `pytest {path} -q` |
| RSpec | `bundle exec rspec {path}` |
| go test | `go test ./{dir}/...` |
| cargo | `cargo test <filtro>` |
| Gradle / Maven | `./gradlew test --tests '<Classe>'` / `mvn -Dtest=<Classe> test` |
| dotnet | `dotnet test --filter <filtro>` |
| ExUnit | `mix test {path}` |
| PHPUnit | `vendor/bin/phpunit {path}` |

4. Serviços locais: arquivos de compose/containers, `services:` no CI, bibliotecas de
   containers efêmeros nas dependências de teste.
5. Comandos que precisam de segredo ou rede privada ficam vazios, com explicação.

## 6. Labels

Liste as labels do host (`host.label.*` ou leitura direta) e compare com `contracts/card.md`.
Cores sugeridas: `agent:*` FBCA04, `attack:survived` B60205, `type:fix` D93F0B, `size:*`
C5DEF5, `risk:high` B60205.

**Labels de estado**, só quando `state_mechanism: label`:

| Estado (contrato) | Label | Cor |
| :--- | :--- | :--- |
| `backlog` | `status:backlog` | EDEDED |
| `ready` | `status:ready` | 0E8A16 |
| `in_progress` | `status:in-progress` | 1D76DB |
| `in_review` | `status:in-review` | 5319E7 |
| `parked` | `status:parked` | D93F0B |
| `done` | nenhuma: a issue fechada já diz isso | |

Se o time quiser ver `done` como label, use `status:done` (cor 8250DF), aplicada ao fechar.

Host sem labels: registre o equivalente (tags, prefixo no título)
na seção Observações do `repo.md`.

## 7. Observabilidade

Procure nas dependências e no código bibliotecas de logs estruturados, métricas, tracing e
rastreamento de erros. Pistas comuns: OpenTelemetry, Prometheus/StatsD, Datadog, New Relic,
Elastic APM, Sentry/Rollbar/Bugsnag, e loggers estruturados da stack. Depois abra o wrapper
de logger/métricas do projeto e registre as convenções reais, com âncoras `file:line`.

**Provedor de saúde (`health.md`).** Dependência no código diz para onde o serviço *envia* dados, e
não que há acesso para *ler*. Procure os dois:

| Provedor | Sinal de envio | Sinal de leitura (só o nome da variável) |
| :--- | :--- | :--- |
| Datadog | `dd-trace`, `ddtrace`, agente ou `DD_SERVICE` no deploy | `DD_SITE` + `DD_BEARER_TOKEN` ou par de chaves |
| New Relic | `newrelic`, `newrelic.yml`, `newrelic.js` | CLI `newrelic`; `NEW_RELIC_API_KEY`, `NEW_RELIC_ACCOUNT_ID` |
| CloudWatch | Infra na AWS (Terraform, CDK, SAM, `serverless.yml`) | CLI `aws` com perfil de leitura |
| Prometheus | `/metrics`, `prom-client`, `ServiceMonitor` | URL da API de consulta |

SLOs e alertas já versionados (Terraform, `monitors/`, `slo.yaml`) são a melhor fonte de limites. Sem
acesso de leitura, registre o provedor com `health.query` em `manual`. Sem provedor, `provider: none`.

## 8. Idioma

- Conversa: a língua em que o usuário escreve.
- Docs: língua do README e dos PRs recentes.
- Código: língua dos identificadores.
- Commits: língua dos últimos 30 assuntos.

## 9. Agentes

### Arquivos de instrução

| Arquivo | Lido por (exemplos) | Como vincular |
| :--- | :--- | :--- |
| `AGENTS.md` | padrão aberto, lido pela maioria dos agentes de código | **canônico**: bloco completo |
| `CLAUDE.md` | Claude Code | bloco curto com `@AGENTS.md` (inclusão nativa) |
| `GEMINI.md` | Gemini CLI | bloco curto apontando para `AGENTS.md`, ou configurar o agente para ler `AGENTS.md` |
| `.github/copilot-instructions.md` | GitHub Copilot | bloco curto apontando para `AGENTS.md` |
| `.cursor/rules/*.mdc`, `.windsurf/rules/*` | Cursor, Windsurf | regra curta "sempre aplicar" apontando para `AGENTS.md` |
| `CONVENTIONS.md` | Aider (via configuração de leitura) | bloco curto apontando para `AGENTS.md` |

Vincule só os arquivos que já existem, além do `AGENTS.md`. A tabela envelhece rápido: se o
agente do time usa outro arquivo, siga a mesma regra (bloco curto que aponta para o
canônico).

### Onde ficam as skills

`skills_dir` diz onde qualquer agente encontra os `SKILL.md`. Opções:
- **No repo, `.agents/skills/`** (recomendado): é o diretório de projeto lido pela maioria
  dos agentes (Codex, Cursor, Gemini CLI, GitHub Copilot, OpenCode e outros). O Claude Code
  lê `.claude/skills/` (instale nos dois com `npx dedalo-cli install --agent all`). Versionado e
  igual para todos. Funciona até com agentes sem suporte nativo a skills, que leem o
  `SKILL.md` pelo caminho indicado no `AGENTS.md`.
- **No agente de cada pessoa** (`~/.agents/skills/`, `~/.claude/skills/`): o repo fica mais
  limpo, mas cada pessoa precisa instalar (`npx dedalo-cli install -g`).
- **Como dependência npm** (`npm i -D dedalo-cli` + `npx skills sync`): as skills acompanham a
  versão do pacote no `package.json` do projeto.
