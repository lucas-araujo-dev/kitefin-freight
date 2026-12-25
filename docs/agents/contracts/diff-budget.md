---
framework: dedalo
contract: diff-budget
version: 1
used_by: [plan-cards, run-card, attack-local, watch-pr]
---

# Orçamento de diff

Limita o tamanho do PR para que a revisão humana seja de verdade. Os valores
(`diff_budget_lines`, `diff_budget_count_tests`, `diff_budget_exclude`) ficam no `repo.md`, e
`diff_overshoot_pct` no `workflow.md`.

## Qual teto vale

`diff_budget_lines` é o teto do repositório, e o card pode trazer o seu na seção 5:

| Situação | Teto efetivo |
| :--- | :--- |
| Card sem teto, ou igual ao do repo | o do repo |
| Card com teto **menor** | o do card |
| Card com teto **maior** | o do repo, salvo autorização humana registrada no card (quem e quando) |

`diff_overshoot_pct` se aplica sobre o teto efetivo. Diga no PR qual teto usou quando os dois
divergem.

## O que conta

Linhas adicionadas + removidas, com produção e testes medidos em separado. Os testes contam para o
orçamento, a menos que `diff_budget_count_tests: false`. Sem a chave, contam.

1. `git merge-base <remote>/<default_branch> HEAD`.
2. `git diff --numstat <merge-base>`: some as linhas adicionadas e removidas. Isso já inclui
   mudanças não commitadas.
3. Some as linhas dos arquivos novos não rastreados (`git ls-files --others
   --exclude-standard`).
4. Descarte arquivos que casam com `diff_budget_exclude`, e também os binários.
5. Separe as regressões adversariais (abaixo), que são isentas, e some o resto em dois
   subtotais: produção e testes.
6. Compare com o teto efetivo: produção + testes, ou só produção se
   `diff_budget_count_tests: false`.

Com bash, `<skills_dir>/run-card/scripts/diff-budget.sh` faz essa conta.

## Regressões do attack-local são isentas

Um teste que nasceu de um ataque, sobretudo depois de `attack:survived`, é obrigatório, e o autor
não escolhe o tamanho dele. Ele fica num arquivo próprio com `attack` no nome (`*.attack.test.*`,
`*_attack_test.*` ou equivalente da stack; para outro padrão, `--attack-glob`) e não entra na
conta. Limites da isenção:
- a correção em código de produção conta normalmente;
- só entra ali teste com ID de ataque (`A-3`) no nome ou em comentário. Os testes da seção 4 do
  card nunca vão para esses arquivos;
- o PR informa o total isento.

## Não compacte para caber

É proibido apagar linhas em branco, juntar instruções numa linha, encurtar nomes, remover
comentários úteis ou contornar o formatter para reduzir a contagem. Isso piora a leitura, que é
justamente o que o orçamento protege. Só reduz de verdade tirar escopo, duplicação ou código
desnecessário.

## Decisão

- Dentro do teto: siga.
- Acima, até `diff_overshoot_pct`: siga, com justificativa no PR.
- Acima disso: primeiro enxugue (mudança fora do escopo, refactor que pode virar card próprio).
  Continuou acima, é **B5**. No park, proponha a divisão em cards.
