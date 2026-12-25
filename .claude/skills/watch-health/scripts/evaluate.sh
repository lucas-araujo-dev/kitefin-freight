#!/usr/bin/env bash
# dedalo / watch-health — transforma medições em OK, BREACH ou UNKNOWN (contrato verdicts).
# Uso: evaluate.sh [arquivo]        (sem arquivo, lê da entrada padrão)
# Não consulta provedor nenhum: recebe os números já lidos e aplica os limites de health.md.
#
# Uma linha por indicador: <nome> kind=<sinal> chave=valor ...   ('#' inicia comentário)
#   kind        errors | latency | traffic | saturation | slo
#   current     valor na janela atual       baseline     valor na janela de comparação
#   max, min    limites absolutos           max_ratio, min_ratio   limites de current/baseline
#   floor       abaixo deste valor, max_ratio não se aplica (evita alarme com número minúsculo)
#   samples     amostras na janela atual    min_samples  abaixo disso o veredicto é UNKNOWN
#   required    true (padrão) | false: UNKNOWN num indicador opcional não muda o agregado
# Só em kind=slo (taxas de erro em %, nas mesmas unidades do objetivo):
#   objective   ex.: 99.9    long, short   taxa de erro nas janelas longa e curta
#   max_burn    ex.: 14.4    Só há BREACH quando as DUAS janelas atingem max_burn
#
# Valor que não veio do provedor: escreva 'null' (ou omita). Nunca escreva 0 no lugar.
# Exemplo:
#   errors.5xx    kind=errors  current=0.42 baseline=0.30 max=1 max_ratio=2 floor=0.1 samples=18230 min_samples=500
#   slo.fast      kind=slo     objective=99.9 long=1.8 short=2.1 max_burn=14.4
# Saída: tabela + "overall:". Exit 0 = OK, 2 = BREACH, 3 = UNKNOWN, 1 = entrada inválida.

set -u
case "${1:-}" in -h|--help) sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; esac
[ $# -le 1 ] || { echo "evaluate: use um arquivo só (ou a entrada padrão)" >&2; exit 1; }
[ $# -eq 0 ] || [ -r "$1" ] || { echo "evaluate: não consigo ler $1" >&2; exit 1; }

LC_ALL=C awk '
function bad(msg) { print "evaluate: linha " NR ": " msg > "/dev/stderr"; failed=1; exit 1 }
function isnum(x) { return x ~ /^[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][-+]?[0-9]+)?$/ }
function has(k) { return (k in v) }
function fmt(x) { return isnum(x) ? sprintf("%.4g", x) : "—" }
# measured(k): número medido. O que o provedor não devolveu é "sem dado"; não vira zero.
function measured(k) { return has(k) && isnum(v[k]) }
function why(msg) { reason = reason (reason == "" ? "" : "; ") msg }
function rule_ratio(   r) {
  if (has("max_ratio") && has("floor") && v["current"]+0 < v["floor"]+0) {
    if (!has("min_ratio")) return
  }
  if (!measured("baseline")) { unknown=1; why("sem baseline para comparar"); return }
  if (v["baseline"]+0 == 0) {
    if (v["current"]+0 != 0) { unknown=1; why("baseline zero: razão indefinida") }
    return
  }
  r = v["current"] / v["baseline"]
  if (has("max_ratio") && !(has("floor") && v["current"]+0 < v["floor"]+0) && r > v["max_ratio"]+0) { breach=1; why(sprintf("%.3gx a baseline (máx. %sx)", r, v["max_ratio"])) }
  if (has("min_ratio") && r < v["min_ratio"]+0) { breach=1; why(sprintf("%.3gx a baseline (mín. %sx)", r, v["min_ratio"])) }
}
BEGIN {
  split("errors latency traffic saturation slo", a, " "); for (i in a) kinds[a[i]]=1
  split("kind current baseline max min max_ratio min_ratio floor samples min_samples required objective long short max_burn", a, " "); for (i in a) keys[a[i]]=1
  split("max min max_ratio min_ratio floor min_samples objective max_burn", a, " "); for (i in a) limits[a[i]]=1
  print "| Indicador | Sinal | Atual | Baseline | Veredicto | Motivo |"
  print "| :--- | :--- | :--- | :--- | :--- | :--- |"
}
{ sub(/\r$/, ""); sub(/(^|[ \t])#.*$/, "") }
NF == 0 { next }
{
  split("", v)
  for (i=2; i<=NF; i++) {
    p = index($i, "=")
    if (p < 2) bad("esperava chave=valor, veio \"" $i "\"")
    k = substr($i, 1, p-1)
    if (!(k in keys)) bad("chave desconhecida \"" k "\"")
    if (k in v) bad("chave repetida \"" k "\"")
    v[k] = substr($i, p+1)
    # Limite é configuração: se está errado, é erro. Medição ausente é UNKNOWN.
    if ((k in limits) && !isnum(v[k])) bad("limite " k " não é um número: \"" v[k] "\"")
  }
  if (!has("kind") || !(v["kind"] in kinds)) bad("kind ausente ou inválido em \"" $1 "\"")
  if (has("required") && v["required"] != "true" && v["required"] != "false") bad("required deve ser true ou false")
  if ($1 in seen) bad("indicador repetido \"" $1 "\"")
  seen[$1]=1; n++
  breach=0; unknown=0; reason=""; cur=fmt(v["current"]); base=fmt(v["baseline"])

  if (v["kind"] == "slo") {
    if (!has("objective") || !has("max_burn")) bad("slo precisa de objective e max_burn")
    if (v["objective"]+0 <= 0 || v["objective"]+0 >= 100) bad("objective deve ficar entre 0 e 100")
    if (!measured("long") || !measured("short")) {
      unknown=1; why("sem dado na janela " (!measured("long") ? (!measured("short") ? "longa nem na curta" : "longa") : "curta")); cur="—"
    } else {
      budget = 100 - v["objective"]; bl = v["long"]/budget; bs = v["short"]/budget
      cur = sprintf("burn %.3g / %.3g", bl, bs)
      # Folga de arredondamento: 1.44/(100-99.9) não pode virar 14.39999 e escapar do limite.
      hl = (bl >= v["max_burn"]-1e-6); hs = (bs >= v["max_burn"]-1e-6)
      if (hl && hs) { breach=1; why("as duas janelas ≥ " v["max_burn"]) }
      else if (hl) why("só a janela longa ≥ " v["max_burn"] "; a curta não")
      else if (hs) why("só a janela curta ≥ " v["max_burn"] "; a longa não")
    }
  } else if (!measured("current")) { unknown=1; why("sem dado na janela atual") }
  else if (!has("max") && !has("min") && !has("max_ratio") && !has("min_ratio")) { unknown=1; why("sem limite definido em health.md") }
  else {
    if (has("max") && v["current"]+0 > v["max"]+0) { breach=1; why("acima de " v["max"]) }
    if (has("min") && v["current"]+0 < v["min"]+0) { breach=1; why("abaixo de " v["min"]) }
    if (has("max_ratio") || has("min_ratio")) rule_ratio()
  }
  # Amostra pequena não sustenta nem BREACH nem OK.
  if (has("min_samples") && (!measured("samples") || v["samples"]+0 < v["min_samples"]+0)) {
    breach=0; unknown=1; reason=""
    why(measured("samples") ? "amostra pequena: " v["samples"] " de " v["min_samples"] : "quantidade de amostras desconhecida")
  }
  verdict = breach ? "BREACH" : unknown ? "UNKNOWN" : "OK"
  if (breach) breaches++
  else if (unknown && v["required"] != "false") unknowns++
  printf "| %s%s | %s | %s | %s | %s | %s |\n", $1, (v["required"]=="false" ? " (opcional)" : ""), v["kind"], cur, base, verdict, (reason == "" ? "dentro dos limites" : reason)
}
END {
  if (failed) exit 1
  overall = breaches ? "BREACH" : (unknowns || !n) ? "UNKNOWN" : "OK"
  print ""; print "overall: " overall
  if (!n) print "motivo: nenhum indicador recebido"
  exit breaches ? 2 : (unknowns || !n) ? 3 : 0
}' "$@"
