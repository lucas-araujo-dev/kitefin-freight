---
name: attack-local
description: 'Ataca localmente a mudança atual (branch ou PR) para achar falhas antes do review. Mapeia a superfície de ataque do diff e roda testes adversariais (entradas malformadas e limites, authz/IDOR, injeção, lógica de negócio, concorrência e idempotência, falhas de dependência) apenas no ambiente local, em até 3 rodadas, classificando cada ataque em KILLED, SURVIVED ou INCONCLUSIVE. Gera testes de regressão, bloqueia o PR quando algo sobrevive e abre cards [FIX] para falhas pré-existentes. Use quando o run-card chamar (criticidade alta), ou quando pedirem para "tentar quebrar", testar adversarialmente, fazer fuzz, procurar race condition ou checar a segurança de uma mudança antes do merge.'
compatibility: 'Agnóstica a modelo, agente, stack e ferramentas. Requer um agente que leia/escreva arquivos e execute os testes do projeto localmente, e docs/agents/ criado pelo setup-project. Os ataques são escritos no framework de testes que o projeto já usa.'
metadata:
  framework: dedalo
  version: "0.4.1"
---

# attack-local

Quem escreveu o código testa o caminho que imaginou. Esta skill faz o contrário: assume que
a mudança está errada e tenta provar isso com testes executáveis. Um ataque que a defesa
neutraliza vira teste de regressão; um que sobrevive vira correção antes do merge.

## Limite inegociável: só local

Ataques rodam **apenas** contra o código na máquina local: testes, processo local,
containers efêmeros e o banco de teste do `validation.md`. Nunca contra staging, produção,
ambientes compartilhados ou APIs de terceiros, e nunca com credenciais reais. Tráfego
adversarial em sistema compartilhado causa dano real e não está autorizado. Dependências
externas são substituídas por fakes ou stubs. Se um ataque só pode ser decidido contra
infraestrutura externa, o veredicto é `INCONCLUSIVE`, com nota do que seria preciso.

Também nada de efeitos destrutivos na máquina fora de diretórios temporários e do banco de
teste.

## Ambiente isolado: worktree em `/tmp`

Rode o ataque num `git worktree` separado. O repositório principal fica limpo, o usuário pode
continuar trabalhando nele, e a base fica a um comando de distância para comparar.

```bash
QA=$(mktemp -d /tmp/dedalo-attack.XXXXXX)
git fetch <remote>
git worktree add --detach "$QA/head" HEAD      # ou o SHA do PR
git -C "$QA/head" rev-parse HEAD               # head_sha do relatório
```

- O worktree só enxerga o que está **commitado**. Com mudanças pendentes, faça antes o commit
  local na branch do card (sem push).
- Ele nasce sem dependências instaladas nem arquivos ignorados: rode o `setup` do
  `validation.md` lá dentro e confirme que a suíte passa antes de atacar.
- Banco, portas e logs do ataque também ficam em `$QA`, nunca nos do ambiente de
  desenvolvimento.
- Copie para a branch só os testes de regressão que vai manter (passo 5).

**Limpe ao final, inclusive se o ataque falhar no meio:** encerre os processos e containers que
você iniciou (pelo PID ou nome que você guardou, nunca com um `pkill` genérico), confira que as
portas foram liberadas e remova os worktrees:

```bash
git worktree remove --force "$QA/head"         # e "$QA/base", se criou
git worktree prune
rm -rf "$QA"
```

## Independência

Quem implementou tende a atacar onde sabe que está protegido. Se o agente oferece contexto
isolado (subagente, nova sessão), rode esta skill lá, só com o diff, o card e as regras. Se
não oferece, faça os passos 1 e 2 (superfície e hipóteses) olhando só o diff, o card e as
regras, e anote as hipóteses *antes* de reler a implementação ou o histórico da conversa.

## Entradas

- Diff: `git diff <remote>/<default_branch>...HEAD` (ou a branch do PR indicado).
- Card (critérios de aceite), PRD (RF/RNF), `instructions.md` aplicáveis e a criticidade.
- `docs/agents/validation.md` (comandos e serviços locais) e `repo.md`/`tracker.md`/`notify.md`
  (ligações das operações).
- Contratos em `docs/agents/contracts/`: `verdicts.md` (veredictos e marcadores), `card.md` (formato
  do `[FIX]`), `diff-budget.md` (isenção das regressões), `blocks.md`, `autonomy.md` e
  `operations.md`.
- **Sem a pasta de contratos** (configuração antiga, `contract_version: 1`): vale o que o `workflow.md`
  do projeto disser e, no que faltar, `<skills_dir>/setup-project/templates/contracts/`. Sugira
  atualizar com o `setup-project`.

Os exemplos de caminhos e código desta skill são ilustrativos. Os ataques usam a linguagem,
o framework de testes e as bibliotecas que o projeto já tem.

## Passo 1: mapear a superfície

Do diff, liste os pontos onde algo não confiável entra ou algo importante acontece:

| Ponto (`file:line`) | Entrada / gatilho | Fronteira de confiança | O que pode dar errado |
| :--- | :--- | :--- | :--- |
| `src/api/orders.ts:31` | body JSON do cliente | externa → domínio | quantidade negativa, item de outro tenant |

Procure por: rotas/handlers, jobs e consumers, comandos de CLI, funções públicas novas,
parsing/serialização, checagens de autorização, escritas de estado, cálculos com dinheiro
ou quantidade, chamadas externas, pontos de concorrência (check-then-act, contadores,
locks). Priorize por **criticidade × exposição**. Mudança sem superfície relevante (doc,
rename interno) encerra aqui com "sem superfície de ataque".

## Passo 2: hipóteses com oráculo

Para cada ponto priorizado, escolha técnicas do catálogo em `references/attack-catalog.md`
(leia antes da primeira rodada). Cada ataque precisa de:

- **ID e hipótese:** `A-3: se dois pedidos com a mesma idempotency key chegam juntos, os
  dois são cobrados`.
- **Oráculo:** o comportamento correto e de onde ele vem (critério de aceite, RF, regra
  MUST, contrato da API). **Sem oráculo claro, o resultado é INCONCLUSIVE, não SURVIVED.**
  Isso evita falso positivo. Comportamento estranho sem regra que o proíba é pergunta, não
  falha. Dois oráculos valem mesmo sem documento:
  - **valor aceito volta igual.** Arredondamento ou truncamento silencioso, sem limite
    documentado, é `SURVIVED`;
  - **HTTP padrão.** Normalização de URL, `HEAD` sem corpo e 400/431 nativos do parser são
    aceitos por padrão, salvo regra contrária no PRD (tabela no catálogo § 10).
- **Execução:** um teste real no framework do projeto.

## Passo 3: rodadas (máximo 3)

| Rodada | Foco |
| :--- | :--- |
| R1 (amplitude) | Um ataque barato por ponto priorizado: limites, malformados, authz ausente, replay |
| R2 (profundidade) | Em volta do que sobreviveu ou ficou inconclusivo: variações, property-based, concorrência com N paralelos, sequências de estados |
| R3 (confirmação) | Reproduzir cada SURVIVED de forma mínima e determinística; repetir os INCONCLUSIVE com outras seeds; verificar correções feitas entre rodadas |

Pare antes se uma rodada não trouxe nada novo. Três rodadas é o teto porque depois disso o
retorno cai e o custo de CI e de review sobe.

Se há um card, grave um checkpoint por rodada (`checkpoint.sh save --skill attack-local --step R1`),
com os IDs já decididos no `--next`: uma sessão retomada não repete a rodada inteira. Os worktrees
em `/tmp` podem ter sumido; recrie-os. Correção de `SURVIVED` que não converge é **B4**.

Antes da R1, **valide o harness** contra um caso sabidamente válido (catálogo § 11). Sem isso, um
404 por URL errada parece uma defesa que funcionou.

Execução prática:
- Escreva os ataques como testes no diretório de testes do projeto, com nome identificável
  (um grupo "adversarial" ou um arquivo com `attack` no nome, conforme a convenção da
  stack), e rode com `test_focused`.
- Ataques de concorrência e os não determinísticos rodam **3 vezes**. Resultado diferente
  entre execuções é INCONCLUSIVE, a menos que a falha seja reproduzível com controle
  explícito (barreira, sleep injetado, fake clock).
- Se o projeto persiste em banco compartilhado, ao menos um ataque de concorrência usa
  **processos reais** (2 a 4), não só tarefas paralelas no mesmo processo (catálogo § 5).
- Guarde o comando e um trecho curto da saída de cada ataque como evidência.

## Passo 4: classificar

- **KILLED:** a defesa respondeu como o oráculo exige (rejeitou, tratou, manteve a
  invariante).
- **SURVIVED:** o oráculo foi violado: resultado errado, crash não tratado, vazamento de
  dado, invariante quebrada, efeito duplicado. Diga se a falha é **da mudança** (introduzida
  ou tocada pelo diff) ou **pré-existente** (ver abaixo).
- **INCONCLUSIVE:** sem oráculo (nem documentado, nem os padrões do passo 2), precisa de infraestrutura externa, ou não determinístico
  após 3 repetições.

### Da mudança ou pré-existente: rode na base

Quando a falha parece **estrutural ou de infraestrutura** (configuração de banco, conexão,
timeout, pool, parser HTTP, middleware global, bootstrap) ou está em código que o diff não tocou,
a verificação na base é **obrigatória** antes de classificar. Nos demais casos, faça se for
barato.

```bash
git worktree add --detach "$QA/base" <remote>/<default_branch>
```

Rode lá **o mesmo ataque**, com o mesmo harness:

| Na base | Conclusão | Saída |
| :--- | :--- | :--- |
| Falha igual | Pré-existente | Card `[FIX]`; não bloqueia o PR |
| Falha igual, mas o PR a agrava ou expõe num caminho novo | Da mudança | Bloqueia (`attack:survived`) |
| Não falha | Da mudança | Bloqueia (`attack:survived`) |
| Não dá para rodar (a rota ou função não existe na base) | Ainda sem resposta | Ataque o mesmo mecanismo por um caminho que exista na base; se não houver, trate como da mudança |

Registre no relatório o SHA da base e o resultado. "Parece antigo" não é evidência.

### Agrupar por causa raiz

Vários ataques podem esbarrar no mesmo defeito. Depois de classificar, agrupe os `SURVIVED` pela
causa: **a mesma correção, no mesmo ponto, resolveria todos?** Então é uma causa raiz só. Dê um
ID a cada uma (`CR-1`), com o ponto (`file:line`) e os ataques que a demonstram. Cada causa vira
uma correção ou **um** card `[FIX]`, não um por ataque. Na dúvida, mantenha separadas: juntar
defeitos distintos esconde trabalho.

## Passo 5: saídas

1. **Testes de regressão:** mantenha os dos SURVIVED corrigidos e, dos KILLED, os que cobrem
   algo que a suíte ainda não cobria. Descarte os redundantes. Os mantidos ficam no diretório
   normal da suíte, num arquivo próprio com `attack` no nome (`<alvo>.attack.test.<ext>`,
   `<alvo>_attack_test.<ext>` ou o equivalente que o runner do projeto descobre), com o ID do
   ataque no nome do teste. É por esse nome que o orçamento de diff os isenta (contrato
   `diff-budget`). A isenção não é licença para volume: todo teste mantido vai ser revisado.
2. **SURVIVED da mudança: bloqueia o PR.**
   - No fluxo do `run-card` (antes do PR): devolva os achados. O teste que falha é o teste
     vermelho da correção.
   - Com PR aberto: `host.pr.label` (`attack:survived`), `host.pr.draft` e
     `host.pr.comment` com o relatório.
   - **Desbloquear é parte desta skill.** Na revalidação, com 0 SURVIVED da mudança, publique o
     relatório com o novo `head_sha` e só então remova `attack:survived` (`host.pr.label`) e tire
     o PR do draft (`host.pr.ready`), se foi você quem o colocou. Correção sem revalidação não
     desbloqueia. Sem permissão no host, diga isso no resultado: o `watch-pr` remove.
3. **SURVIVED pré-existente:** `tracker.create` de um card `[FIX]` por causa raiz, no formato do
   contrato `card`, com a reprodução como seção 4, label `type:fix`, no estado
   `fix_cards_state` (default `backlog`, nunca `ready`), para um humano triar.
4. **Vulnerabilidade de segurança:** se o repo ou o tracker é público, **não** publique os
   detalhes de exploração. Crie o card com descrição mínima ("falha de autorização no
   módulo X, detalhes com o time de segurança") e envie os detalhes por
   `host.security.private_report`. Se essa operação não tiver ligação, use `notify.send`
   para o responsável em `mention_on` e diga que há detalhes sensíveis a entregar em
   privado.
5. **INCONCLUSIVE:** liste no relatório com o motivo e o que seria preciso para decidir.
   Com criticidade alta, peça no PR um "ok" explícito de um humano para cada um.
6. `notify.send` (`attack_survived`) se houve SURVIVED.

## Relatório

Antes de o PR existir, vai na seção de ataque do corpo do PR; se o template do time não tem essa
seção, o `run-card` o publica como comentário logo depois de abrir o PR. Com o PR aberto, vai como
comentário (`host.pr.comment`), que prevalece sobre o corpo. O marcador é
`<!-- dedalo:attack-report -->` nos dois casos, sozinho numa linha logo antes do título e sem
alteração. Atualize esse comentário em vez de criar outro. O texto vai no idioma `docs`; IDs,
veredictos e a chave `head_sha` não se traduzem.

- **`head_sha`** vem logo abaixo do título: o SHA **completo** (40 caracteres) do commit atacado
  na última rodada. O `watch-pr` o compara com o head do PR para saber se o relatório ainda vale.
- **SURVIVED no cabeçalho** conta causas primeiro: `X causas raiz (Y ataques SURVIVED)`. Sem
  nenhum, escreva `0 SURVIVED`.

Exemplo ilustrativo:

```markdown
<!-- dedalo:attack-report -->
### Ataque local — 2 rodadas · 12 ataques · 6 KILLED · 2 causas raiz (4 ataques SURVIVED) · 2 INCONCLUSIVE
head_sha: `3f9c1e7ab04d5528c6e1f0977d2b4a8810ce53f6` · base: `a41d09c`

| Causa raiz | Ponto | Origem | Ataques | Saída |
| :--- | :--- | :--- | :--- | :--- |
| CR-1: a cobrança não é idempotente sob concorrência | `src/orders/create.ts:58` | mudança (não falha na base) | A-3, A-4, A-9 | **PR bloqueado** |
| CR-2: conexão aberta sem `busy_timeout` | `src/db.ts:12` | pré-existente (falha igual em `a41d09c`) | A-11 | card #231 |

| ID | Ponto | Técnica | Veredicto | Evidência / saída |
| :--- | :--- | :--- | :--- | :--- |
| A-1 | `src/api/orders.ts:31` | quantidade negativa | KILLED | 422 `quantity_must_be_positive`; teste mantido |
| A-3 | `src/orders/create.ts:58` | concorrência, mesma idempotency key | SURVIVED (CR-1) | 2 cobranças em 3/3 execuções |
| A-7 | `src/payments/client.ts:20` | timeout do gateway | INCONCLUSIVE | fake não modela retry do gateway; precisa de contrato |
| … | | | | |

**Superfície:** 5 pontos (2 de criticidade alta). **Cards [FIX]:** #231 (pré-existente).
```

## Pronto quando

- [ ] Existe um mapa de superfície (ou o registro "sem superfície de ataque").
- [ ] O harness foi validado contra um caso válido, e cada ataque tem hipótese, oráculo com
      fonte, evidência e veredicto.
- [ ] Nenhum ataque tocou nada além do ambiente local, e os worktrees, processos e containers
      criados foram removidos.
- [ ] Toda falha de aparência estrutural foi verificada na base, e os SURVIVED estão agrupados
      por causa raiz.
- [ ] Os SURVIVED corrigidos e os KILLED de valor viraram testes de regressão, em arquivos com
      `attack` no nome que a suíte normal executa; os redundantes foram removidos.
- [ ] Todo SURVIVED da mudança bloqueou o PR (ou voltou ao `run-card`); todo SURVIVED
      pré-existente virou card `[FIX]` em `backlog`, sem expor detalhes sensíveis.
- [ ] O relatório foi publicado ou atualizado com o marcador e o `head_sha` completo.
