---
framework: dedalo
contract_version: 2
autonomy: continuous          # supervised | standard | continuous (contracts/autonomy.md)
max_cards_per_run: 3        # teto de cards por execução em continuous
max_open_prs: 3             # PRs de agente abertos ao mesmo tempo antes de a fila parar
state_stale_minutes: 60     # estado running mais novo que isso pode ter uma sessão viva
checkpoint_remote: false    # true em CI, container efêmero ou nuvem: checkpoint também no card
lock_ttl_hours: 24          # trava mais velha que isso pode ser assumida
max_fix_attempts: 3         # tentativas distintas antes de B4 (por falha, somando as sessões do card)
diff_overshoot_pct: 10      # estouro tolerado (com justificativa no PR) antes de B5
fix_cards_state: backlog    # cards [FIX] gerados por agentes nascem aqui (nunca em Ready)
state_dir: .agents/state    # estado local de execução (gitignored)
adr_dir: docs/adr
---

# Contrato de workflow dos agentes

Este arquivo e a pasta `contracts/` são o contrato entre as skills do Dédalo e o time. Os dois
podem ser editados: as skills leem daqui, não de uma cópia interna. Mudou algo aqui → mudou o
comportamento de todos os agentes no próximo uso.

- **Este arquivo:** os valores que o time ajusta (frontmatter) e o índice.
- **`contracts/`:** as regras que mais de uma skill usa, cada uma escrita num lugar só.
- **`SKILL.md` de cada skill:** só o procedimento dela. Se uma skill e um contrato divergirem, vale
  o contrato.

## Pipeline

```
shape-product ──► plan-cards ──► run-card ──► (attack-local) ──► watch-pr ──► fechamento ─ ─► watch-health
 docs/product/     cards no        branch +       testes adversariais   review + CI    card Done      após o deploy:
                   tracker         PR             locais                 até o merge                  OK/BREACH/UNKNOWN
```

`setup-project` roda uma vez (e quando a configuração muda). `write-rules` roda por repo/módulo
e alimenta todas as outras com `instructions.md`.

## Contratos

| Contrato | Define | Usado por |
| :--- | :--- | :--- |
| [operations](contracts/operations.md) | Operações abstratas, capacidades do agente, idioma, stack | todas |
| [card](contracts/card.md) | Estados, labels, formato do card, Definition of Ready | setup-project, plan-cards, run-card, attack-local, watch-pr, watch-health |
| [autonomy](contracts/autonomy.md) | Níveis de autonomia, trava, checkpoint, retomada, fila | plan-cards, run-card, attack-local, watch-pr, watch-health |
| [blocks](contracts/blocks.md) | Bloqueios B1–B7 e protocolo de park | run-card, attack-local, watch-pr |
| [change](contracts/change.md) | Quem mais usa o código e até onde vai a correção de um bug | plan-cards, run-card |
| [diff-budget](contracts/diff-budget.md) | Teto, contagem, isenções e decisão | plan-cards, run-card, attack-local, watch-pr |
| [verdicts](contracts/verdicts.md) | Veredictos de ataque e de saúde, marcadores de máquina | run-card, attack-local, watch-pr, watch-health |

Leia só os contratos que a skill em execução pede.
