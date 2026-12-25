# Template de PRD

```markdown
---
title: <Nome curto da iniciativa>
slug: <slug>
status: draft            # draft | ready | in_progress | done
owner: <quem decide produto, se informado>
created: <YYYY-MM-DD>
updated: <YYYY-MM-DD>
tracker_item: —          # opcional: ID do épico, preenchido quando ele for criado (antes do commit)
cards: []                # preenchido pelo plan-cards
---

# <Título>

## 1. Problema
<Dor, de quem, com que evidência. Marque cada afirmação como fato (com fonte) ou hipótese.>

## 2. Público
- **Usuários:** …
- **Afetados:** …
- **Decisor:** …

## 3. Escopo
### Entra (primeira entrega)
- …
### Non-goals
- … <o que fica explicitamente de fora, e por quê>

## 4. Requisitos funcionais
<a id="rf-1"></a>
### RF-1 — <nome>
<Descrição testável. Regras e casos de borda.>

<a id="rf-2"></a>
### RF-2 — …

## 5. Requisitos não funcionais
| ID | Tipo | Requisito | Origem |
| :--- | :--- | :--- | :--- |
| RNF-1 | Latência | p99 < 300 ms em `POST /checkout` | decidido por <quem> em <data> |
| RNF-2 | Privacidade | CPF não aparece em logs | regra R-SEG-002 |

## 6. Métricas de sucesso
| KPI | Baseline | Meta | Como medir |
| :--- | :--- | :--- | :--- |
| Conversão do checkout | desconhecida (ver OQ-2) | +5 p.p. | métrica `checkout_completed_total` |

## 7. Critérios de aceite
- **CA-1 (RF-1):** Dado …, quando …, então …
- **CA-2 (RF-1):** …

## 8. Comportamento atual
<Fatos do código hoje, com âncoras `file:line`. Omitir se a ideia é totalmente nova.>

## 9. Riscos e restrições
### Riscos
- …
### Restrições técnicas dadas
<Só o que o stakeholder, um contrato, a lei ou o ambiente existente já fixou, como foi dito. O que
ainda é escolha (camadas, schema, bibliotecas, estratégia de concorrência) fica para o ADR, no
plan-cards. Sem restrições, escreva "Nenhuma informada".>

| ID | Restrição | Origem |
| :--- | :--- | :--- |
| RT-1 | Node.js 24, sem dependências externas | <quem> em <data> |

## 10. Open questions
| ID | Pergunta | Bloqueante? | Quem responde | Status |
| :--- | :--- | :--- | :--- | :--- |
| OQ-1 | Desconto acumula com cupom? | sim | Produto | aberta |

## 11. Decisões
| Data | Decisão | Quem | Contexto |
| :--- | :--- | :--- | :--- |
```

## Exemplo de restrição e de decisão

Usuário: "tem que ser SQLite, porque o servidor do cliente não tem outro banco".

- ✅ PRD: `RT-1: persistência em SQLite. Origem: <quem> em <data> (o servidor do cliente não tem outro banco)`.
- ❌ PRD: "Usar SQLite em modo WAL, com `busy_timeout` de 5 s" (o modo e o timeout são decisão de
  arquitetura: vão para o ADR).

## Exemplo de "não inventar"

Usuário: "quero que o checkout seja rápido".

- ❌ `RNF-1: p99 < 200 ms` (número inventado).
- ✅ `OQ-3: Qual a meta de latência do checkout? Referência comum: p99 < 300 ms. Bloqueante: não (não muda o escopo). Quem responde: Tech Lead.`
