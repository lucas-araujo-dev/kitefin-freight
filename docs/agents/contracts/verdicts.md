---
framework: dedalo
contract: verdicts
version: 1
used_by: [run-card, attack-local, watch-pr, watch-health]
---

# Veredictos e marcadores

## Veredictos de ataque (attack-local)

| Veredicto | Significado | Saída |
| :--- | :--- | :--- |
| `KILLED` | A defesa funcionou: o ataque foi rejeitado/tratado como o oráculo exige | Vira teste de regressão se cobre algo ainda não testado |
| `SURVIVED` | O ataque teve sucesso: comportamento errado, crash, vazamento, corrida | Na mudança → bloqueia o PR. Pré-existente (confirmado na base) → card `[FIX]`, um por causa raiz |
| `INCONCLUSIVE` | Não foi possível decidir localmente (sem oráculo claro, precisa de infra externa, não determinístico) | Registrado no PR com o que faltaria para decidir |

## Veredictos de saúde (watch-health)

| Veredicto | Significado | Saída |
| :--- | :--- | :--- |
| `OK` | Havia dado suficiente e nenhum limite foi violado | Registrado no relatório |
| `BREACH` | Um limite foi violado, com dado suficiente para afirmar isso | Aviso (`health_breach`) e card `[FIX]` proposto ou criado, conforme `health.md` |
| `UNKNOWN` | Não dá para afirmar nenhum dos dois: consulta falhou, sem dado, amostra pequena, sem baseline ou sem limite definido | O relatório diz o que falta para decidir |

- **Ausência de dado nunca é `OK`.** Serviço fora do ar e telemetria quebrada também aparecem como
  "nenhum erro".
- **Agregado:** qualquer `BREACH` → `BREACH`; senão, qualquer `UNKNOWN` em indicador obrigatório →
  `UNKNOWN`; senão, `OK`.

## Marcadores de máquina

As skills usam marcadores de texto para serem idempotentes (rodar de novo não duplica):
`[dedalo:card v1]`, `[dedalo:lock]`, `[dedalo:unlock]`, `[dedalo:checkpoint]`, `[dedalo:park]`,
`[dedalo:health service=<s> indicator=<i>]` (card aberto por um BREACH),
`<!-- dedalo:health-report -->` (relatório do `watch-health`),
`<!-- dedalo:reply-to=<comment-id> -->` (respostas em PR), `<!-- dedalo:attack-report -->`
(relatório de ataque; traz abaixo do título a linha `head_sha:` com o commit atacado),
`<!-- dedalo:evidence -->` (evidências do PR, quando o template do time não tem seção para elas).
