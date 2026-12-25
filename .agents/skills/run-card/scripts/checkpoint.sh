#!/usr/bin/env bash
# dedalo / run-card — grava e confere o estado de execução de um card (contrato autonomy).
# Uso: checkpoint.sh <comando> --card <id> [opções]
#   start     cria o estado: --branch <b> [--base <ref>] [--skill run-card] [--step 1] [--next <texto>]
#   save      atualiza: [--step <n>] [--status running|waiting|parked|done] [--next <texto>]
#             [--pr <n>] [--branch <b>] [--skill <nome>]. Regrava head_sha e updated_at
#   decision  registra uma decisão tomada sozinho: --text <texto>
#   attempt   registra uma tentativa ANTES de fazê-la: --key <falha> --text <hipótese> [--max 3].
#             Já com <max> tentativas naquela falha, não grava e sai com 2 (bloqueio B4)
#   resume    confere o estado com o git (somente leitura): [--stale-minutes 60]
#   list      lista os estados existentes (dispensa --card)
#   remove    apaga o estado (fechamento)
# Comum: --state-dir <dir>. Padrão: state_dir de docs/agents/workflow.md, ou .agents/state.
#
# resume imprime "verdict:" e os fatos conferidos. Veredictos:
#   RESUME | WAITING | PARKED | DONE   pode continuar (exit 0)
#   ACTIVE     outra sessão pode estar viva (exit 2)
#   DIVERGED   a branch sumiu ou não contém o head_sha gravado (exit 2)
#   ABSENT     não há estado local; procure no card (exit 3)
# Exit 1 = erro de uso. O tracker e o host não são consultados: confira-os você.

set -u
die() { echo "checkpoint: $1" >&2; exit 1; }
usage() { sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
CARD=""; BRANCH=""; BASE=""; SKILL=""; STEP=""; STATUS=""; NEXT=""; PR=""; TEXT=""; KEY=""
MAX=3; STALE=60; DIR=""
while [ $# -gt 0 ]; do
  case "$1" in -h|--help) usage; exit 0 ;; esac
  [ $# -ge 2 ] || die "a opção $1 precisa de um valor"
  case "$1" in
    --card) CARD="$2" ;;           --branch) BRANCH="$2" ;;   --base) BASE="$2" ;;
    --skill) SKILL="$2" ;;         --step) STEP="$2" ;;       --status) STATUS="$2" ;;
    --next) NEXT="$2" ;;           --pr) PR="$2" ;;           --text) TEXT="$2" ;;
    --key) KEY="$2" ;;             --max) MAX="$2" ;;         --stale-minutes) STALE="$2" ;;
    --state-dir) DIR="$2" ;;
    *) die "opção desconhecida: $1" ;;
  esac
  shift 2
done
case "$CMD" in
  ''|-h|--help|help) usage; [ -n "$CMD" ]; exit ;;
  start|save|decision|attempt|resume|list|remove) ;;
  *) die "comando desconhecido: $CMD (use --help)" ;;
esac
for n in "$MAX" "$STALE"; do case "$n" in ''|*[!0-9]*) die "valor numérico inválido: $n" ;; esac; done
case "$STATUS" in ''|running|waiting|parked|done) ;; *) die "status inválido: $STATUS" ;; esac

ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die "não é um repositório git"
cd "$ROOT" || exit 1
if [ -z "$DIR" ] && [ -f docs/agents/workflow.md ]; then
  DIR=$(sed -n 's/^state_dir:[[:space:]]*\([^[:space:]#]*\).*/\1/p' docs/agents/workflow.md | head -n 1)
fi
DIR="${DIR:-.agents/state}"

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
one_line() { printf '%s' "$1" | tr '\n\r\t' '   '; }
quote() { printf "'%s'" "$(one_line "$1" | sed "s/'/''/g")"; }
epoch() { date -u -d "$1" +%s 2>/dev/null || date -u -j -f %Y-%m-%dT%H:%M:%SZ "$1" +%s 2>/dev/null; }

# get <arquivo> <campo>: valor do frontmatter, sem as aspas.
get() {
  awk -v k="$2" 'NR==1 && $0=="---"{f=1; next} f && $0=="---"{exit}
    f && index($0, k": ")==1 {v=substr($0, length(k)+3)
      if (v ~ /^\047.*\047$/) {v=substr(v, 2, length(v)-2); gsub(/\047\047/, "\047", v)}
      print v; exit}' "$1"
}
# put <campo> <valor já pronto>: troca o campo no frontmatter de $FILE.
put() {
  K="$1" V="$2" awk 'NR==1{f=1} NR>1 && f && $0=="---"{f=0}
    f && index($0, ENVIRON["K"]": ")==1 {print ENVIRON["K"]": "ENVIRON["V"]; next} {print}' "$FILE" > "$FILE.tmp" &&
    mv "$FILE.tmp" "$FILE"
}
# append <seção> <linha>: acrescenta ao fim da seção; cria a seção se ela não existir.
append() {
  S="## $1" L="- $(now) · $(one_line "$2")" awk '
    function flush(  i) { while (n>0 && buf[n]=="") n--; for (i=1;i<=n;i++) print buf[i]; print ENVIRON["L"]; print ""; n=0 }
    $0==ENVIRON["S"] {print; inside=1; seen=1; next}
    inside && /^## /  {flush(); inside=0}
    inside {buf[++n]=$0; next}
    {print}
    END {if (inside) flush(); else if (!seen) {print ""; print ENVIRON["S"]; print ENVIRON["L"]}}' "$FILE" > "$FILE.tmp" &&
    mv "$FILE.tmp" "$FILE"
}

if [ "$CMD" = list ]; then
  for f in "$DIR"/*.md; do
    [ -f "$f" ] && [ -n "$(get "$f" dedalo_state)" ] || continue
    printf '%s\t%s\t%s %s\t%s\t%s\n' "$(get "$f" card)" "$(get "$f" status)" "$(get "$f" skill)" \
      "$(get "$f" step)" "$(get "$f" updated_at)" "$(get "$f" next)"
  done
  exit 0
fi

[ -n "$CARD" ] || die "falta --card"
# '#412' → 412; qualquer outro caractere vira '-', para o ID nunca sair do diretório de estado.
SLUG=$(printf '%s' "$CARD" | sed 's/^#//; s/[^A-Za-z0-9._-]/-/g; s/^\.*//')
[ -n "$SLUG" ] || die "card inválido: $CARD"
FILE="$DIR/$SLUG.md"
need_file() { [ -f "$FILE" ] || die "não há estado para $CARD em $FILE (use start)"; }

case "$CMD" in
  start)
    [ -n "$BRANCH" ] || die "falta --branch"
    if [ -f "$FILE" ] && [ -n "$(get "$FILE" dedalo_state)" ] && [ "$(get "$FILE" status)" != "done" ]; then
      die "já existe estado para $CARD ($(get "$FILE" status)); use resume"
    fi
    mkdir -p "$DIR" || exit 1
    git check-ignore -q "$FILE" 2>/dev/null || echo "aviso: $DIR não está no .gitignore" >&2
    base=$(git rev-parse --verify --quiet "${BASE:-HEAD}^{commit}") || die "base não encontrada: ${BASE:-HEAD}"
    run="$(date -u +%Y%m%dT%H%M%SZ)-$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')"
    {
      echo "---"
      echo "dedalo_state: 1"
      echo "card: $(quote "$CARD")"
      echo "run_id: $run"
      echo "skill: ${SKILL:-run-card}"
      echo "step: $(quote "${STEP:-1}")"
      echo "status: running"
      echo "branch: $(quote "$BRANCH")"
      echo "base_sha: $base"
      echo "head_sha: $(git rev-parse HEAD)"
      echo "pr: $(quote "${PR:--}")"
      echo "updated_at: $(now)"
      echo "next: $(quote "${NEXT:--}")"
      echo "---"
      printf '\n## Decisões\n\n## Tentativas\n\n## Log\n'
    } > "$FILE" || exit 1
    append Log "${SKILL:-run-card} ${STEP:-1} · início${NEXT:+ · $NEXT}"
    echo "run_id: $run"
    echo "arquivo: $FILE"
    ;;
  save)
    need_file
    [ -z "$SKILL" ] || put skill "$SKILL"
    [ -z "$STEP" ] || put step "$(quote "$STEP")"
    [ -z "$STATUS" ] || put status "$STATUS"
    [ -z "$BRANCH" ] || put branch "$(quote "$BRANCH")"
    [ -z "$PR" ] || put pr "$(quote "$PR")"
    [ -z "$NEXT" ] || put next "$(quote "$NEXT")"
    # O head gravado é o da branch do card, mesmo que a sessão esteja em outra.
    head=$(git rev-parse --verify --quiet "refs/heads/$(get "$FILE" branch)^{commit}") && put head_sha "$head"
    put updated_at "$(now)"
    append Log "$(get "$FILE" skill) $(get "$FILE" step) · $(get "$FILE" status) · $(get "$FILE" next)"
    echo "salvo: $(get "$FILE" skill) $(get "$FILE" step) ($(get "$FILE" status))"
    ;;
  decision)
    need_file; [ -n "$TEXT" ] || die "falta --text"
    append Decisões "$TEXT"; put updated_at "$(now)"
    echo "decisão registrada"
    ;;
  attempt)
    need_file; [ -n "$KEY" ] || die "falta --key"; [ -n "$TEXT" ] || die "falta --text"
    KEY=$(one_line "$KEY")
    done_n=$(grep -cF "Z · [$KEY] " "$FILE")
    if [ "$done_n" -ge "$MAX" ]; then
      echo "limite: $done_n/$MAX tentativas em [$KEY]. Pare e faça park em B4"; exit 2
    fi
    append Tentativas "[$KEY] $TEXT"; put updated_at "$(now)"
    echo "tentativa $((done_n+1))/$MAX em [$KEY]"
    ;;
  resume)
    [ -f "$FILE" ] || { echo "verdict: ABSENT"; echo "arquivo: $FILE"; exit 3; }
    [ -n "$(get "$FILE" dedalo_state)" ] || die "$FILE não tem o formato esperado; leia-o à mão"
    status=$(get "$FILE" status); branch=$(get "$FILE" branch); saved=$(get "$FILE" head_sha)
    updated=$(get "$FILE" updated_at); reason=""
    case "$status" in waiting) verdict=WAITING ;; parked) verdict=PARKED ;; done) verdict=DONE ;; *) verdict=RESUME ;; esac

    ref=""; where=missing
    if git show-ref --verify --quiet "refs/heads/$branch"; then ref="refs/heads/$branch"; where=local
    else
      for r in $(git for-each-ref --format='%(refname)' "refs/remotes/*/$branch" "refs/remotes/*/$branch/**"); do
        case "$r" in */"$branch") ref="$r"; where="remote (${r#refs/remotes/})"; break ;; esac
      done
    fi
    ahead="-"
    if [ -z "$ref" ]; then
      [ "$status" = "done" ] || { verdict=DIVERGED; reason="a branch $branch não existe aqui nem nos remotos já buscados (rode git fetch)"; }
    elif ! git merge-base --is-ancestor "$saved" "$ref" 2>/dev/null; then
      verdict=DIVERGED; reason="$branch não contém o commit gravado ($saved)"
    else ahead=$(git rev-list --count "$saved..$ref"); fi

    if [ "$status" = running ]; then
      then_s=$(epoch "$updated"); age="?"
      [ -n "$then_s" ] && age=$(( ($(date -u +%s) - then_s) / 60 ))
      if [ "$age" = "?" ]; then verdict=ACTIVE; reason="updated_at ilegível: $updated"
      elif [ "$age" -lt "$STALE" ]; then verdict=ACTIVE; reason="último sinal há $age min (limite: $STALE)"; fi
    fi

    dirty=$(git status --porcelain | wc -l | tr -d ' ')
    echo "verdict: $verdict"
    [ -z "$reason" ] || echo "motivo: $reason"
    echo "run_id: $(get "$FILE" run_id)"
    echo "retomar em: $(get "$FILE" skill), passo $(get "$FILE" step)"
    echo "next: $(get "$FILE" next)"
    echo "branch: $branch [$where]; atual: $(git branch --show-current)"
    echo "commits depois do checkpoint: $ahead"
    echo "árvore de trabalho: $dirty arquivo(s) alterado(s)"
    echo "pr: $(get "$FILE" pr) (confira no host)"
    echo "atualizado em: $updated"
    echo "arquivo: $FILE"
    case "$verdict" in ACTIVE|DIVERGED) exit 2 ;; esac
    ;;
  remove)
    rm -f "$FILE"; echo "removido: $FILE"
    ;;
esac
