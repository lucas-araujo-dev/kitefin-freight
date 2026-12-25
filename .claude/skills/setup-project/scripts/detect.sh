#!/usr/bin/env bash
# dedalo / setup-project — coletor de sinais (somente leitura).
# Uso: bash detect.sh [raiz-do-repo]
# Imprime seções em texto; o agente interpreta. Nunca escreve nada no repo.
# Chamadas de rede: só leituras via gh/glab já autenticados, com timeout.

set -u
ROOT="${1:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
cd "$ROOT" || { echo "raiz inválida: $ROOT" >&2; exit 1; }

section() { printf '\n## %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
tmo() { if have timeout; then timeout "$@"; else shift; "$@"; fi; }
exists() { for f in "$@"; do [ -e "$f" ] && echo "$f"; done; return 0; }

# Branch padrão e de onde veio a resposta. origin/HEAD só existe depois de um clone (ou de
# 'git remote set-head'); em repo criado com 'git init' ele falta.
default_branch() {
  local b
  if b=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null); then
    echo "${b#origin/} (fonte: origin/HEAD)"; return
  fi
  for b in main master; do
    if git show-ref --verify --quiet "refs/remotes/origin/$b"; then
      echo "$b (fonte: origin/$b existe; origin/HEAD não configurado)"; return
    fi
  done
  b=$(git branch --show-current 2>/dev/null)
  if [ -n "$b" ]; then echo "$b (fonte: branch atual; origin/HEAD não configurado, confirme)"
  else echo "main (fonte: fallback; nenhuma branch identificada, confirme)"; fi
}

echo "# dedalo detect — $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "root: $ROOT"

section "git"
if git rev-parse --git-dir >/dev/null 2>&1; then
  git remote -v 2>/dev/null | awk '{print $1, $2}' | sort -u
  echo "default_branch: $(default_branch)"
  echo "current_branch: $(git branch --show-current 2>/dev/null)"
  echo "--- últimos 30 commits (assunto)"
  git log -30 --format='%s' 2>/dev/null
  echo "--- merges recentes"
  git log --merges -5 --format='%s' 2>/dev/null
  echo "--- branches remotas recentes"
  git branch -r --sort=-committerdate 2>/dev/null | head -30
else
  echo "não é um repositório git"
fi

section "raiz do repositório (todos os arquivos e pastas de primeiro nível)"
n=0
for p in .[!.]* ..?* *; do
  [ -e "$p" ] || continue
  case "$p" in .git|node_modules|.venv|venv|target|dist|build|vendor) continue ;; esac
  [ -d "$p" ] && echo "$p/" || echo "$p"
  n=$((n+1)); [ "$n" -ge 80 ] && { echo "…"; break; }
done

section "clis (pistas; a lista não é exaustiva)"
for c in git gh glab az tea acli jira linear aws newrelic datadog-ci promtool docker podman make just task \
         npm pnpm yarn bun deno node python3 uv poetry pipenv bundle ruby go cargo \
         mvn gradle dotnet mix php composer swift java kotlin; do
  have "$c" && echo "$c"
done
if have gh; then
  if tmo 10 gh auth status >/dev/null 2>&1; then echo "gh: autenticado"; else echo "gh: NÃO autenticado"; fi
fi
if have glab; then
  if tmo 10 glab auth status >/dev/null 2>&1; then echo "glab: autenticado"; else echo "glab: NÃO autenticado"; fi
fi

section "manifestos e configs conhecidos (pistas; veja também a listagem da raiz)"
exists package.json pnpm-workspace.yaml turbo.json nx.json lerna.json \
  pyproject.toml setup.cfg requirements.txt tox.ini noxfile.py \
  Gemfile Rakefile .rspec go.mod Cargo.toml pom.xml build.gradle build.gradle.kts \
  mix.exs composer.json Makefile justfile Taskfile.yml \
  docker-compose.yml docker-compose.yaml compose.yml compose.yaml Dockerfile \
  .pre-commit-config.yaml .husky lefthook.yml .editorconfig \
  .eslintrc .eslintrc.js .eslintrc.json eslint.config.js eslint.config.mjs biome.json .prettierrc \
  ruff.toml .rubocop.yml .golangci.yml tsconfig.json

if [ -f package.json ]; then
  echo "--- package.json scripts"
  if have node; then
    node -e 'const p=require("./package.json");for(const [k,v] of Object.entries(p.scripts||{}))console.log(`${k}: ${v}`)' 2>/dev/null
  elif have jq; then
    jq -r '.scripts // {} | to_entries[] | "\(.key): \(.value)"' package.json 2>/dev/null
  else
    grep -A40 '"scripts"' package.json | head -40
  fi
fi
if [ -f Makefile ]; then
  echo "--- Makefile targets"
  grep -E '^[A-Za-z0-9_.-]+:' Makefile | cut -d: -f1 | sort -u | head -40
fi
if [ -f justfile ]; then
  echo "--- justfile recipes"
  grep -E '^[A-Za-z0-9_-]+.*:' justfile | cut -d: -f1 | head -40
fi
if [ -f pyproject.toml ]; then
  echo "--- pyproject (ferramentas)"
  grep -E '^\[tool\.' pyproject.toml | head -20
fi

section "ci (arquivos completos, até 150 linhas cada)"
CI_FILES=$( { ls .github/workflows/*.y*ml .forgejo/workflows/*.y*ml .gitea/workflows/*.y*ml .woodpecker/*.y*ml 2>/dev/null
              exists .gitlab-ci.yml .circleci/config.yml Jenkinsfile bitbucket-pipelines.yml azure-pipelines.yml \
                     .buildkite/pipeline.yml .drone.yml .travis.yml cloudbuild.yaml buildspec.yml .woodpecker.yml; } )
if [ -n "$CI_FILES" ]; then
  for f in $CI_FILES; do
    echo "--- $f"
    head -150 "$f"
  done
else
  echo "nenhum arquivo de CI conhecido; procure na listagem da raiz"
fi

section "review"
exists .github/CODEOWNERS CODEOWNERS docs/CODEOWNERS .gitlab/CODEOWNERS
exists .coderabbit.yaml .coderabbit.yml .github/copilot-instructions.md sonar-project.properties \
  .deepsource.toml codecov.yml .codecov.yml .github/dependabot.yml renovate.json .github/renovate.json

section "templates de PR e issue"
exists .github/pull_request_template.md .github/PULL_REQUEST_TEMPLATE.md docs/pull_request_template.md \
  .github/PULL_REQUEST_TEMPLATE .gitlab/merge_request_templates .github/ISSUE_TEMPLATE .gitlab/issue_templates

section "ids de ticket no histórico"
if git rev-parse --git-dir >/dev/null 2>&1; then
  { git log -200 --format='%s %b' 2>/dev/null; git branch -a 2>/dev/null; } \
    | grep -oE '\b[A-Z][A-Z0-9]{1,9}-[0-9]+\b|#[0-9]+|trello\.com/c/[A-Za-z0-9]+|atlassian\.net|linear\.app' \
    | sed -E 's/-[0-9]+$/-N/; s/#[0-9]+/#N/; s#(trello\.com/c/).*#\1…#' \
    | sort | uniq -c | sort -rn | head -10
fi

section "agentes (arquivos de instrução, skills, mcp)"
exists AGENTS.md CLAUDE.md GEMINI.md CONVENTIONS.md .github/copilot-instructions.md \
  .cursor/rules .cursorrules .windsurf/rules .windsurfrules .clinerules .roo/rules \
  .agents .agents/skills .claude/skills .codex docs/agents instructions.md .mcp.json
echo "--- AGENTS.md aninhados"
find . -mindepth 2 -name AGENTS.md -not -path '*/node_modules/*' -not -path './.git/*' 2>/dev/null | head -20
if [ -f .mcp.json ]; then
  echo "--- servidores MCP do projeto"
  if have jq; then jq -r '.mcpServers // {} | keys[]' .mcp.json 2>/dev/null; else grep -oE '"[a-zA-Z0-9_-]+"\s*:\s*\{' .mcp.json | head -20; fi
fi
echo "--- instructions.md existentes"
find . -name instructions.md -not -path '*/node_modules/*' -not -path './.git/*' 2>/dev/null | head -20

section "observabilidade (dependências)"
DEP_FILES=$(exists package.json pyproject.toml requirements.txt Gemfile Gemfile.lock go.mod Cargo.toml pom.xml build.gradle build.gradle.kts mix.exs composer.json)
if [ -n "$DEP_FILES" ]; then
  # shellcheck disable=SC2086
  grep -HoiE 'opentelemetry[a-z0-9_./@-]*|dd-trace|ddtrace|datadog[a-z0-9_-]*|newrelic|new_relic|elastic-apm|sentry[a-z0-9_/@-]*|rollbar|bugsnag|honeybadger|prom-client|prometheus[a-z0-9_-]*|micrometer|statsd|pino|winston|structlog|lograge|semantic_logger|zerolog|go\.uber\.org/zap|log/slog' \
    $DEP_FILES 2>/dev/null | sort -u | head -30
fi

section "saúde em produção (provedor e SLOs)"
exists newrelic.yml config/newrelic.yml newrelic.js newrelic.ini datadog.yaml serverless.yml template.yaml samconfig.toml cdk.json terraform infra
git grep -IlE 'datadog_monitor|datadog_service_level_objective|newrelic_(nrql_alert_condition|service_level)|aws_cloudwatch_metric_alarm|AWS::CloudWatch::Alarm|ServiceMonitor|PrometheusRule' 2>/dev/null | head -20
# Só o NOME das variáveis definidas; o valor nunca é impresso.
echo "--- variáveis de leitura definidas nesta sessão (só nomes)"
for v in DD_SITE DD_BEARER_TOKEN DD_API_KEY DD_APP_KEY DD_APPLICATION_KEY NEW_RELIC_API_KEY NEW_RELIC_ACCOUNT_ID NEW_RELIC_REGION AWS_PROFILE AWS_REGION PROMETHEUS_URL; do
  [ -n "${!v:-}" ] && echo "$v"
done

section "labels do host"
REMOTE=$(git remote get-url origin 2>/dev/null || true)
case "$REMOTE" in
  *github.com*)
    if have gh; then tmo 15 gh label list -L 200 --json name -q '.[].name' 2>&1 | head -60; else echo "gh ausente"; fi ;;
  *gitlab*)
    if have glab; then tmo 15 glab label list 2>&1 | head -60; else echo "glab ausente"; fi ;;
  *) echo "host não suportado para listagem automática ($REMOTE)";;
esac

section "idioma (amostra do README)"
for f in README.md README.pt-BR.md readme.md README; do
  if [ -f "$f" ]; then head -15 "$f"; break; fi
done

echo
echo "# fim"
