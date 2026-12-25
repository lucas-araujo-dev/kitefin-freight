---
framework: dedalo
contract: card
version: 1
used_by: [setup-project, plan-cards, run-card, attack-local, watch-pr, watch-health]
---

# Card: estados, labels, formato e Definition of Ready

## Estados do card

| Estado (contrato) | Significado | Quem move |
| :--- | :--- | :--- |
| `backlog` | Existe, mas não cumpre o Definition of Ready ou espera outro card | humano / plan-cards / attack-local |
| `ready` | Cumpre o DoR e não tem dependência aberta; pode ser pego por um agente | humano / plan-cards / watch-pr (ao fechar a última dependência) |
| `in_progress` | Travado por um agente ou pessoa | run-card |
| `in_review` | PR aberto | run-card |
| `parked` | Execução parada por um bloqueio B1–B7 | run-card / watch-pr |
| `done` | PR mergeado e fechamento feito | watch-pr |

O nome real de cada estado no tracker está em `tracker.md` (`states:`).

## Labels

| Label | Significado | Aplicada por |
| :--- | :--- | :--- |
| `agent:wip` | Card travado por um agente | run-card |
| `agent:parked` | Execução parada; ver comentário de park. Sai na retomada | run-card / watch-pr (aplicam e removem) |
| `agent:pr` | PR aberto por agente | run-card |
| `attack:survived` | Ataque local encontrou falha na mudança. Sai só após revalidação com 0 SURVIVED da mudança | attack-local (aplica e remove; o watch-pr remove se ele não tiver permissão) |
| `type:fix` | Card de correção gerado por agente | attack-local / watch-pr / watch-health |
| `size:S` `size:M` `size:L` | Tamanho estimado (S ≤ 100, M ≤ 200, L ≤ orçamento) | plan-cards |
| `risk:high` | Toca domínio de criticidade alta | plan-cards / run-card |
| `status:backlog` `status:ready` `status:in-progress` `status:in-review` `status:parked` | Estado do card, uma por vez. Só quando `state_mechanism: label` | quem move o card (`tracker.move`) |

`done` não precisa de label: card fechado já é `done`. Se o time quiser vê-lo, `status:done` é
opcional.

## Formato do card

Todo card técnico tem cabeçalho de metadados e **cinco seções**. Âncoras `path:linha` ou
`path:início-fim` precisam existir no momento em que o card é escrito; arquivos novos usam
`novo:` e apontam para um arquivo-modelo existente. Os títulos das seções seguem o idioma
`docs`; a numeração 1–5 e o marcador `[dedalo:card v1]` não mudam. (Caminhos do exemplo
são ilustrativos.)

```markdown
# [<TIPO>] <título no imperativo, curto>

[dedalo:card v1] prd: docs/product/<slug>.md#rf-2 · depende de: <ids ou —> · tamanho: S (~35 produção + ~45 teste) · criticidade: alta|média|baixa · flag: <nome ou —>

## 1. Contexto
Por que este card existe e que requisito atende (RF/RNF do PRD). Comportamento atual com
âncora: `src/cart/total.ts:42` soma itens sem aplicar desconto.

## 2. Mudança
O que muda, por arquivo, com âncoras:
- `src/cart/total.ts:40-58` — aplicar desconto antes do imposto
- novo: `src/cart/discount.ts` — seguir o padrão de `src/cart/tax.ts:1-30`

### Contratos compartilhados entre cards
(só se outro card consome ou produz algo daqui) `applyDiscount(total, coupon) → number` em
centavos; produz: este; consome: <id>

## 3. Critérios de aceite
- [ ] Dado <contexto>, quando <ação>, então <resultado observável>
- [ ] …

## 4. Testes (escritos primeiro)
- `test/cart/total.test.ts` — casos: desconto zero, desconto > subtotal, arredondamento
  (seguir `test/cart/tax.test.ts:10-40`)
- Comando focado: `<test_focused de validation.md com o caminho>`
  (exemplo de stack: o comando real vem sempre de `validation.md`)

## 5. Limites
- Fora de escopo: …
- Riscos e rollback: …
- Orçamento de diff: ≤ <diff_budget_lines> linhas (exclusões em repo.md; regressões do
  attack-local isentas). Teto maior que o do repo só com autorização: <quem, quando>
```

Tipos: `FEAT`, `FIX`, `REFACTOR`, `CHORE`, `MIGRATION`, `TEST`, `SPIKE`.

### Definition of Ready

Um card só vai para `ready` quando:
- os critérios de aceite são verificáveis por teste ou comando;
- todas as âncoras existem (ou são `novo:` com modelo);
- as dependências estão listadas, nenhuma forma ciclo e todas estão `done`;
- o tamanho estimado (produção e testes em separado) cabe no orçamento de diff;
- não há pergunta de produto em aberto marcada como bloqueante no PRD.
