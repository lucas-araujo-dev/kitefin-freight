#!/usr/bin/env bash
# dedalo / run-card — mede o diff da branch contra o orçamento.
# Uso: diff-budget.sh [--base origin/main] [--budget 300] [--overshoot 10] [--exclude 'glob' ...]
#                     [--exclude-tests] [--test-glob 'glob' ...] [--attack-glob 'glob' ...]
# Conta linhas adicionadas + removidas desde o merge-base com a base, incluindo mudanças
# não commitadas e arquivos novos não rastreados. Mostra subtotais de produção e de testes.
#   --exclude-tests  testes aparecem no subtotal, mas não contam para o orçamento
#   --test-glob      padrão extra de arquivo de teste, além dos comuns (*.test.*, tests/, spec/...)
#   --attack-glob    padrão extra de regressão adversarial. Sempre isentos do orçamento:
#                    *.attack.test.*  *.attack.spec.*  *_attack_test.*  *_attack_spec.*
#                    test_*_attack.*  *AttackTest.*
#   --exclude        fora de tudo (lockfiles, gerados); prevalece sobre as demais classes
# Globs usam o casamento do bash, em que '*' também cobre '/', e são testados contra o caminho
# e contra o nome do arquivo. Por exemplo, '*generated*' casa com 'src/generated/x.ts'.
# Saída: tabela por arquivo + resumo. Exit 0 = dentro (ou estouro tolerado), 2 = acima, 1 = erro.

set -u
BASE=""
BUDGET=300
OVERSHOOT=10
EXCLUDES=()
EXCLUDE_TESTS=0
TEST_GLOBS=('*.test.*' '*.spec.*' '*_test.*' '*_spec.*' 'test_*.*' '*Test.*' '*Tests.*'
  'test/*' '*/test/*' 'tests/*' '*/tests/*' 'spec/*' '*/spec/*' '__tests__/*' '*/__tests__/*')
ATTACK_GLOBS=('*.attack.test.*' '*.attack.spec.*' '*_attack_test.*' '*_attack_spec.*'
  'test_*_attack.*' '*AttackTest.*')

while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    --budget) BUDGET="$2"; shift 2 ;;
    --overshoot) OVERSHOOT="$2"; shift 2 ;;
    --exclude) EXCLUDES+=("$2"); shift 2 ;;
    --exclude-tests) EXCLUDE_TESTS=1; shift ;;
    --test-glob) TEST_GLOBS+=("$2"); shift 2 ;;
    --attack-glob) ATTACK_GLOBS+=("$2"); shift 2 ;;
    -h|--help) sed -n '2,/^$/p' "$0"; exit 0 ;;
    *) echo "argumento desconhecido: $1" >&2; exit 1 ;;
  esac
done

git rev-parse --git-dir >/dev/null 2>&1 || { echo "não é um repositório git" >&2; exit 1; }

if [ -z "$BASE" ]; then
  BASE=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || echo "origin/main")
fi
MB=$(git merge-base "$BASE" HEAD 2>/dev/null) || { echo "merge-base com '$BASE' não encontrado" >&2; exit 1; }

# matches <caminho> <glob>...
matches() {
  local p="$1" g
  shift
  for g in "$@"; do
    # Glob proposital no lado direito.
    # shellcheck disable=SC2053
    if [[ "$p" == $g ]] || [[ "${p##*/}" == $g ]]; then return 0; fi
  done
  return 1
}

prod=0; tests=0; attack=0; excluded=0; files=0; binaries=0
printf '%-8s %-8s %s\n' "+" "-" "arquivo (classe)"

# count <adicionadas> <removidas> <caminho> [nota]: classifica, soma e imprime a linha.
count() {
  local add="$1" del="$2" path="$3" note="${4:-}" n class
  n=$((add+del))
  if matches "$path" "${EXCLUDES[@]+"${EXCLUDES[@]}"}"; then
    class="excluído"; excluded=$((excluded+n))
  elif matches "$path" "${ATTACK_GLOBS[@]}"; then
    class="regressão"; attack=$((attack+n))
  elif matches "$path" "${TEST_GLOBS[@]}"; then
    class="teste"; tests=$((tests+n)); [ "$EXCLUDE_TESTS" -eq 1 ] || files=$((files+1))
  else
    class="produção"; prod=$((prod+n)); files=$((files+1))
  fi
  printf '%-8s %-8s %s (%s%s)\n' "$add" "$del" "$path" "$class" "$note"
}

# Rastreados: merge-base -> working tree (inclui staged e unstaged).
while IFS=$'\t' read -r add del path; do
  [ -z "${path:-}" ] && continue
  # Renomeações aparecem como "a => b" ou "dir/{a => b}"; usa o destino.
  case "$path" in *" => "*) path=$(printf '%s' "$path" | sed -E 's/\{[^}]* => ([^}]*)\}/\1/; s/.* => //');; esac
  if [ "$add" = "-" ]; then
    binaries=$((binaries+1)); printf '%-8s %-8s %s (binário)\n' "-" "-" "$path"; continue
  fi
  count "$add" "$del" "$path"
done < <(git -c core.quotePath=false diff --numstat -M "$MB" -- 2>/dev/null)

# Não rastreados (arquivos novos ainda não adicionados).
while IFS= read -r path; do
  [ -z "$path" ] && continue
  if grep -Iq . "$path" 2>/dev/null || [ ! -s "$path" ]; then
    n=$(wc -l < "$path" | tr -d ' ')
  else
    binaries=$((binaries+1)); printf '%-8s %-8s %s (binário, não rastreado)\n' "-" "-" "$path"; continue
  fi
  count "$n" 0 "$path" ", não rastreado"
done < <(git -c core.quotePath=false ls-files --others --exclude-standard 2>/dev/null)

total=$prod; tests_note=""
if [ "$EXCLUDE_TESTS" -eq 1 ]; then tests_note=" (fora do orçamento: --exclude-tests)"
else total=$((prod+tests)); fi

limit=$(( BUDGET + BUDGET * OVERSHOOT / 100 ))
if [ "$total" -le "$BUDGET" ]; then status="OK"; code=0
elif [ "$total" -le "$limit" ]; then status="TOLERADO (justifique no PR)"; code=0
else status="ACIMA (B5 se não der para enxugar)"; code=2
fi

echo
echo "base:       $BASE (merge-base ${MB:0:10})"
echo "contado:    $total linhas em $files arquivos"
echo "  produção: $prod linhas"
echo "  testes:   $tests linhas$tests_note"
echo "isento:     $attack linhas de regressão adversarial"
echo "excluído:   $excluded linhas"
[ "$binaries" -gt 0 ] && echo "binários:   $binaries arquivo(s) (não contados)"
echo "orçamento:  $BUDGET (+${OVERSHOOT}% = $limit)"
echo "status:     $status"
exit "$code"
