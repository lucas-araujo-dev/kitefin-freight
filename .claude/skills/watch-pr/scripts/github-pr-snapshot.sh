#!/usr/bin/env bash
# dedalo / watch-pr — ADAPTADOR OPCIONAL da operação host.pr.snapshot para GitHub
# (somente leitura). Outros hosts ligam a operação em docs/agents/repo.md; ver
# setup-project/references/bindings.md.
# Uso: github-pr-snapshot.sh [<número|url>]   (sem argumento: PR da branch atual)
# Requer: gh autenticado. Não precisa de jq (usa o --jq embutido do gh).
# Saída: seções em JSON — pr, reviews, checks, ci, attack_report, unresolved_threads, comments.
#   ci.checks_status: passing | failing | pending
#                     absent        sem checks e sem CI configurado no commit do PR
#                     not_reported  há CI configurado, mas nenhum check apareceu (ainda, ou o
#                                   workflow não dispara para este PR)
#                     unknown       a leitura falhou; não conclua nada
#   attack_report:    último relatório do attack-local. coversHead diz se o commit auditado é o
#                     headSha atual (null = o relatório não informa o commit).

set -u
command -v gh >/dev/null 2>&1 || { echo "gh não encontrado" >&2; exit 1; }

ERR=$(mktemp) || exit 1
trap 'rm -f "$ERR"' EXIT

# Executa gh e repassa o stderr, menos a dica de 'gh event listen' que ele imprime a cada
# leitura quando roda dentro de um agente (aqui é leitura pontual, não espera).
ghq() {
  local rc
  gh "$@" 2>"$ERR"; rc=$?
  awk '/^hint: .*instead of polling/ {skip=1; next} skip && /^[[:space:]]/ {next} {skip=0; print}' "$ERR" >&2
  return "$rc"
}

PR="${1:-}"
URL=$(ghq pr view ${PR:+"$PR"} --json url -q .url 2>/dev/null) || { echo "PR não encontrado: ${PR:-branch atual}" >&2; exit 1; }
# https://<host>/<owner>/<repo>/pull/<n>
IFS=/ read -r _ _ _ OWNER REPO _ NUM <<< "$URL"
[ -n "$OWNER" ] && [ -n "$REPO" ] && [ -n "$NUM" ] || { echo "URL de PR inesperada: $URL" >&2; exit 1; }
export GH_REPO="$OWNER/$REPO"
HEAD_SHA=$(ghq pr view "$NUM" --json headRefOid -q .headRefOid) || exit 1

echo "## pr"
ghq pr view "$NUM" --json number,url,title,state,isDraft,mergeable,mergeStateStatus,reviewDecision,headRefName,baseRefName,headRefOid,mergedAt,labels,reviewRequests \
  --jq '{number,url,title,state,isDraft,mergeable,mergeStateStatus,reviewDecision,head:.headRefName,base:.baseRefName,headSha:.headRefOid,mergedAt,labels:[.labels[].name],pendingReviewers:[.reviewRequests[] | (.login // .name // .slug)]}'

echo
echo "## reviews"
ghq pr view "$NUM" --json reviews \
  --jq '[.reviews[] | {id, author:.author.login, state, submittedAt, body}] | map(select(.body != "" or .state == "CHANGES_REQUESTED" or .state == "APPROVED"))'

echo
echo "## checks"
# 'gh pr checks' sai com 8 quando há checks pendentes e com 1 quando não há nenhum; nenhum dos
# dois é erro de leitura.
CHECKS=$(gh pr checks "$NUM" --json name,state,bucket,link,workflow \
  --jq 'map({name, workflow, bucket, state, link})' 2>"$ERR"); rc=$?
checks_read=1
if [ "$rc" -ne 0 ] && [ "$rc" -ne 8 ] && ! grep -qi 'no checks reported' "$ERR"; then
  checks_read=0; cat "$ERR" >&2
fi
[ -n "$CHECKS" ] || CHECKS="[]"
echo "$CHECKS"

echo
echo "## ci"
# Procura configuração de CI na árvore do commit do PR. CI ligado só do lado do serviço, sem
# arquivo no repositório, não é detectado.
if [ "$CHECKS" != "[]" ]; then
  configured=true
else
  # shellcheck disable=SC2016
  configured=$(ghq api graphql -F owner="$OWNER" -F repo="$REPO" -f root="$HEAD_SHA:" -f wf="$HEAD_SHA:.github/workflows" -f query='
query($owner:String!,$repo:String!,$root:String!,$wf:String!){
  repository(owner:$owner,name:$repo){
    root:object(expression:$root){ ... on Tree{ entries{ name } } }
    wf:object(expression:$wf){ ... on Tree{ entries{ name } } }
  }
}' --jq '.data.repository
    | if .root == null then "null" else
        ([.wf.entries[]?.name | select(test("\\.ya?ml$"))]
         + [.root.entries[].name | select(test("^(\\.circleci|\\.buildkite|\\.woodpecker|\\.gitlab-ci\\.yml|\\.travis\\.yml|\\.drone\\.yml|\\.cirrus\\.yml|\\.woodpecker\\.yml|Jenkinsfile|azure-pipelines\\.yml|bitbucket-pipelines\\.yml|cloudbuild\\.yaml|buildspec\\.yml)$"))]
         | length > 0) end') || configured=null
fi
case "$checks_read:$CHECKS" in
  0:*) checks_status=unknown ;;
  *'"bucket":"fail"'*|*'"bucket":"cancel"'*) checks_status=failing ;;
  *'"bucket":"pending"'*) checks_status=pending ;;
  *:'[]') case "$configured" in true) checks_status=not_reported ;; false) checks_status=absent ;; *) checks_status=unknown ;; esac ;;
  *) checks_status=passing ;;
esac
[ "$checks_read" -eq 1 ] || [ "$configured" = true ] || configured=null
printf '{"ci_configured":%s,"checks_status":"%s"}\n' "$configured" "$checks_status"

echo
echo "## attack_report"
# O SHA vem da linha head_sha. Relatórios antigos traziam só "HEAD <sha>" ou "@ <sha>".
# shellcheck disable=SC2016
REPORT_JQ='def report($head):
    ((.body | capture("head_sha[\"`*:= ]*(?<s>[0-9a-f]{7,40})\\b").s)
      // (.body[0:3000] | capture("(HEAD|@)[`*: ]+(?<s>[0-9a-f]{7,40})\\b").s)
      // null) as $sha
    | {source, id, author, authorAssociation, createdAt, updatedAt, url,
       title: ([.body | split("\n")[] | select(startswith("#")) | rtrimstr("\r")][0] // null),
       auditedSha: $sha, headSha: $head,
       coversHead: (if $sha == null then null else ($head | startswith($sha)) end)};
  def is_report: (.body // "") | contains("<!-- dedalo:attack-report");'
# Uma linha por relatório, "data<TAB>json", porque --paginate aplica o filtro página a página.
REPORT=$(ghq api "repos/$OWNER/$REPO/issues/$NUM/comments?per_page=100" --paginate --jq "$REPORT_JQ"'
  .[] | select(is_report)
  | {source:"comment", id, author:.user.login, authorAssociation:.author_association,
     createdAt:.created_at, updatedAt:.updated_at, url:.html_url, body}
  | "\(.updatedAt)\t\(report("'"$HEAD_SHA"'") | tojson)"'); rc=$?
REPORT=$(printf '%s\n' "$REPORT" | sort | tail -n 1 | cut -f2-)
if [ "$rc" -eq 0 ] && [ -z "$REPORT" ]; then
  REPORT=$(ghq pr view "$NUM" --json body,url,author,createdAt --jq "$REPORT_JQ"'
    select(is_report)
    | {source:"pr_body", id:null, author:.author.login, authorAssociation:null,
       createdAt, updatedAt:null, url, body}
    | report("'"$HEAD_SHA"'") | tojson'); rc=$?
fi
if [ "$rc" -ne 0 ]; then echo '{"found":null}'
elif [ -z "$REPORT" ]; then echo '{"found":false}'
else echo "{\"found\":true,${REPORT#\{}"; fi

echo
echo "## unresolved_threads"
# shellcheck disable=SC2016
ghq api graphql -F owner="$OWNER" -F repo="$REPO" -F num="$NUM" -f query='
query($owner:String!,$repo:String!,$num:Int!){
  repository(owner:$owner,name:$repo){
    pullRequest(number:$num){
      reviewThreads(first:100){
        nodes{
          id isResolved isOutdated path line
          comments(first:50){ nodes{ id databaseId author{login} body createdAt url } }
        }
      }
    }
  }
}' --jq '.data.repository.pullRequest.reviewThreads.nodes
  | map(select(.isResolved | not))
  | map({threadId:.id, path, line, isOutdated,
         comments:[.comments.nodes[] | {id:.databaseId, nodeId:.id, author:.author.login, createdAt, url,
                    body, isDedaloReply:(.body | contains("<!-- dedalo:reply-to="))}]})'

echo
echo "## comments"
ghq api "repos/$OWNER/$REPO/issues/$NUM/comments" --paginate \
  --jq 'map({id, author:.user.login, createdAt:.created_at, url:.html_url, body,
             isDedalo:(.body | test("<!-- dedalo:|\\[dedalo:"))})'
