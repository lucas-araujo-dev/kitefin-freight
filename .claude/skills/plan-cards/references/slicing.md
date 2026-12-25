# Heurísticas de fatiamento

## Sumário
1. Por que PRs pequenos
2. Estimando tamanho
3. Padrões de divisão
4. Ordem e dependências
5. Contratos compartilhados entre cards
6. Antipadrões
7. Checklist final

## 1. Por que PRs pequenos

Revisão humana perde qualidade rápido acima de ~300 linhas: o revisor passa a aprovar sem
ler. PR pequeno também significa rollback barato, conflito raro e CI rápido. O orçamento de
diff (`diff_budget_lines` em `repo.md`) é o limite duro. O alvo é bem abaixo dele.

## 2. Estimando tamanho

Some, por arquivo tocado: linhas a adicionar + linhas a remover. Testes contam (salvo
`diff_budget_count_tests: false` em `repo.md`); lockfiles e gerados não (ver
`diff_budget_exclude`).

**Estime produção e testes em separado** e escreva os dois no card (`~90 produção + ~140 teste`).
Os testes costumam ser a maior parte, e uma estimativa única os esconde. Com tudo contando para o
orçamento, um card de 150 linhas de produção pode não caber.

| Tipo de card | Testes para cada linha de produção |
| :--- | :--- |
| Ajuste em código já coberto | 0,5–1 |
| Regra de negócio, endpoint | 1–1,5 |
| Criticidade alta, concorrência, idempotência | 1,5–2,5 |

São pontos de partida: meça a proporção nos PRs recentes do repo e use a dela. Regressões do
`attack-local` ficam fora da estimativa, porque são isentas do orçamento.

**Planeje os helpers de teste.** O preparo repetido (subir o servidor, criar registros,
autenticar, controlar o relógio) cresce a cada card e estoura justamente os últimos. Coloque
`test/helpers/` (ou o equivalente da stack) no primeiro card que precisa dele, com as linhas na
estimativa, e cite o arquivo como âncora nos seguintes.

Referências grosseiras do total, produção + testes (ajuste pelo código real ao redor):

| Mudança | Linhas típicas |
| :--- | :--- |
| Campo novo ponta a ponta (migração + model + API + teste) | 60–150 |
| Endpoint CRUD simples com testes | 120–250 |
| Regra de negócio nova num service existente + testes | 40–120 |
| Tela nova com estado e chamada de API | 150–300 |
| Integração com serviço externo (cliente + retries + testes com fake) | 150–300 |

Multiplique por 1,3 se o módulo é desconhecido ou o código é denso. Se a estimativa passa de
80% do orçamento, divida já: estimativas erram para baixo.

## 3. Padrões de divisão

Em ordem de preferência:

1. **Por caminho de usuário (vertical):** "criar pedido com 1 item" antes de "com N itens",
   "com cupom", "com frete".
2. **Por regra de negócio:** o caminho feliz primeiro; cada regra ou caso de borda relevante
   depois.
3. **Expand / migrate / contract** para dados:
   - C1 adiciona coluna/tabela nova, compatível com a versão anterior;
   - C2 escreve nas duas e lê da nova (atrás de flag, se preciso);
   - C3 backfill;
   - C4 remove o uso antigo;
   - C5 remove a coluna antiga (frequentemente B6: destrutiva, decisão humana).
4. **Preparatório + comportamento:** um refactor sem mudar comportamento (testes existentes
   continuam verdes) e depois a mudança. Nunca os dois no mesmo PR.
5. **Por camada**, só quando a vertical não cabe: contrato/schema → implementação →
   consumidor. Cada passo precisa ser mergeável sozinho (código novo não usado é aceitável;
   quebrado não é).
6. **Atrás de feature flag:** quando várias fatias formam um comportamento visível só no fim.
   O primeiro card cria a flag (desligada); o último a liga ou registra o rollout.

## 4. Ordem e dependências

- Infra e schema → domínio → interface e integração → limpeza.
- Dependência real é "B não compila ou não funciona sem A mergeado". Preferência de ordem
  não é dependência. Menos arestas = mais paralelismo entre agentes.
- Dois cards que editam as mesmas linhas devem ser sequenciais (dependência) ou fundidos.
- `SPIKE` (investigação com prazo) quando a incerteza técnica impede estimar. A saída dele
  é uma nota/ADR, não código de produção.

## 5. Contratos compartilhados entre cards

Quando C3 cria uma função que só C4 vai usar, C3 passa nos próprios testes com qualquer formato, e
C4 descobre tarde que faltava um campo. Escreva o contrato antes, igual nos dois cards, dentro da
seção 2:

```markdown
### Contratos compartilhados entre cards
- **`promoverProximo(db, eventoId, agora)`** em `src/dominio/reservas.js`
  - Produz: C3 · Consome: C4, C5
  - Retorna: `{ id: number, status: 'HOLD', expiresAt: string (ISO-8601 UTC) } | null`
  - Erros: não lança; `null` quando a fila está vazia
  - Invariante: roda dentro da transação de quem chama; não abre outra
```

- Liste só o que cruza a fronteira de um card. Detalhe interno fica fora.
- Consumidor que ainda não existe também conta: "C5 vai precisar de X" é o caso típico.
- Se o contrato mudar durante a execução, o `run-card` atualiza os cards consumidores e avisa no
  PR.
- Contrato muito grande é sinal de corte no lugar errado: talvez os dois cards sejam um só.

## 6. Antipadrões

| Antipadrão | Problema | Faça |
| :--- | :--- | :--- |
| "Card de testes" separado do código | Código entra sem prova; testes atrasam | Testes no mesmo card |
| "Backend" e "frontend" como os dois únicos cards | Fatia horizontal grande e não testável ponta a ponta | Fatias verticais menores |
| Card "ajustes gerais" | Escopo aberto; agente não sabe quando parar | Um card por ajuste concreto |
| Critério "funcionar corretamente" | Não verificável | Dado/Quando/Então com resultado observável |
| Âncora só com nome de arquivo grande | Agente gasta tempo procurando | `path:linha` ou intervalo |
| Card que depende de decisão em aberto, em `ready` | Vira B1 na execução | `backlog` + pergunta registrada |

## 7. Checklist final (por card)

- [ ] Título no imperativo, com tipo (`[FEAT]`, `[FIX]`...).
- [ ] Cinco seções presentes e preenchidas.
- [ ] Todas as âncoras verificadas abrindo o arquivo.
- [ ] Critérios de aceite testáveis e ligados a RF/CA.
- [ ] Testes nomeados, com arquivo-modelo e comando focado.
- [ ] Estimativa com produção e testes em separado, ≤ 80% do orçamento.
- [ ] Contratos com outros cards escritos nos dois lados.
- [ ] Dependências reais, sem ciclo.
- [ ] Fora de escopo explícito.
- [ ] Criticidade e labels corretas.
