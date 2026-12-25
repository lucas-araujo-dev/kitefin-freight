---
name: watch-pr
description: 'Acompanha um PR (ou merge request) até o merge, em qualquer host. Lê CI e todos os comentários e reviews, de humanos e de bots; responde a cada um; aplica as correções aceitas de forma consolidada por rodada; reexecuta uma única vez checks suspeitos de flaky; e, depois do merge, faz o fechamento (card em Done, trava liberada, branch removida, notificação). Use quando o run-card abrir um PR, ou quando pedirem para acompanhar, vigiar ou cuidar de um PR ("watch-pr 45", "responde os comentários do review", "o CI do meu PR quebrou", "o PR foi aprovado, fecha o card").'
compatibility: 'Agnóstica a modelo, agente, stack e ferramentas. Requer um agente que leia/escreva arquivos e execute comandos num repositório git, e docs/agents/ criado pelo setup-project. Inclui um adaptador opcional (bash + gh) para GitHub; outros hosts usam as ligações de docs/agents/repo.md.'
metadata:
  framework: dedalo
  version: "0.4.1"
---

# watch-pr

Depois que o PR é aberto, o trabalho continua: reviewers comentam, o CI falha, a base anda.
Esta skill fecha esse ciclo sem deixar comentário sem resposta e sem empurrar dez commits
soltos, que disparam dez CIs e dez notificações.

## Entradas e estado

- PR: número, URL ou o PR da branch atual.
- Leia `docs/agents/repo.md`, `review.md`, `validation.md`, `tracker.md`, `notify.md` e o
  frontmatter de `workflow.md`. As correções seguem os `instructions.md` aplicáveis.
- Contratos em `docs/agents/contracts/`: `autonomy.md` (checkpoint, retomada, decisões),
  `blocks.md` (park), `diff-budget.md`, `verdicts.md` (marcadores), `card.md` (estados e labels) e
  `operations.md` (como executar `host.*`, `tracker.*` e `notify.send`).
- **Sem a pasta de contratos** (configuração antiga, `contract_version: 1`): vale o que o `workflow.md`
  do projeto disser e, no que faltar, `<skills_dir>/setup-project/templates/contracts/`. Sugira
  atualizar com o `setup-project`.
- **Estado entre sessões:** o mesmo arquivo do `run-card`, `<state_dir>/<card>.md`. Ao começar,
  grave `--skill watch-pr --step rodada-1 --status running --pr <n>` com
  `<skills_dir>/run-card/scripts/checkpoint.sh`; ao esperar, `--status waiting`. Mantenha nele a
  seção `## watch-pr`, com rodada atual, IDs de comentários já tratados, checks já reexecutados e
  último SHA visto. Assim, uma sessão retomada (por qualquer agente) não responde nada duas vezes
  nem reexecuta um flaky pela segunda vez. **Arquivo ausente é normal** num PR que não veio do
  `run-card` ou veio de outra máquina: crie-o (`start`) e reconstrua o que já foi tratado pelos
  marcadores do PR.
- Toda resposta sua no PR leva o marcador `<!-- dedalo:reply-to=<comment-id> -->`. Se o host
  não preserva comentários HTML, use uma última linha `[dedalo:reply-to=<comment-id>]`. Antes
  de responder, procure o marcador: ele vale mesmo sem o arquivo de estado.

## O ciclo

Repita até um estado terminal:

### 1. Snapshot

Execute `host.pr.snapshot`. Seja qual for o host, o resultado precisa ter:

| Dado | Uso |
| :--- | :--- |
| estado (aberto/mergeado/fechado), draft, `mergedAt` | decidir terminal |
| mergeabilidade / conflito / atraso em relação à base | [Base](#base) |
| checks com status e link/ID do run | [CI](#ci) |
| se existe CI configurado | [CI](#ci): distinguir "sem CI" de "ainda não rodou" |
| último relatório de ataque: data, ID, autor e `head_sha` auditado | [Ataque](#ataque) |
| reviews (aprovado, mudanças pedidas) e reviewers pendentes | [Merge](#merge) |
| threads **não resolvidas**, com ID da thread, ID de cada comentário, autor, arquivo/linha | [Review](#review) |
| comentários gerais, com ID e autor | [Review](#review) |
| labels | ver `attack:survived` |

Para GitHub com bash, o adaptador `scripts/github-pr-snapshot.sh <pr>` entrega tudo isso em
JSON. Em outros hosts, componha a partir das ligações de `repo.md`.

### 2. Decidir

| Situação | Ação |
| :--- | :--- |
| Mergeado | [Fechamento](#fechamento) |
| Fechado sem merge | Pergunte se o card volta para `ready` ou é cancelado; libere a trava |
| `attack:survived` no PR | [Ataque](#ataque) |
| CI falhando | [CI](#ci) |
| Comentários novos não tratados | [Review](#review) |
| Atrás da base com conflito | [Base](#base) |
| CI verde (ou sem CI configurado), sem `attack:survived`, e PR em draft só por causa de `draft_first` (`repo.md`) ou de um park já destravado | Tire do draft (`host.pr.ready`) |
| Aprovado + CI verde (ou sem CI configurado) + sem pendências | [Merge](#merge) |
| Nada novo | [Esperar](#esperar) |

Com CI falhando **e** comentários novos, trate os dois na mesma rodada, com um único push.

### Review

1. **Colete tudo** que não foi tratado: threads não resolvidas, comentários gerais e corpos de
   review, de humanos e de bots.
2. **Classifique** cada um: `blocker`, `suggestion`, `nit`, `question`, `praise` ou fora de
   escopo. Use o prefixo de Conventional Comments quando houver; sem prefixo, infira pelo
   conteúdo.
3. **Decida** cada um:
   - **Aceitar:** a correção entra nesta rodada.
   - **Responder:** a pergunta recebe resposta direta, com âncora `file:line` quando ajudar.
   - **Recusar com motivo:** conflita com o card, com uma regra de `instructions.md`, ou é
     fora de escopo. Explique e, se fizer sentido, proponha um card de follow-up. Falso
     positivo de bot pode ser recusado com evidência.
   - **Conflito entre reviewers:** não escolha um lado. Responda mencionando os dois, peça
     uma decisão e deixe pendente.
4. **Consolide:** aplique **todas** as correções aceitas juntas, rode a validação
   (`test_focused` + etapas afetadas; tudo, se tocou muita coisa), confira o orçamento de
   diff (contrato `diff-budget`) e faça **um commit por rodada**, na convenção do
   repo. Depois, push.
5. **Responda a todos** (`host.pr.reply` em threads, `host.pr.comment` nos gerais), no idioma
   `docs`, inclusive praise e nit (um "ajustado" curto basta):
   - corrigido → o que mudou + SHA curto;
   - respondido → a resposta;
   - recusado → o motivo + link do card de follow-up, se houver.

   Resolva threads (`host.pr.resolve`) só se `resolve_threads: author`, e só as que você
   corrigiu.
6. **Conte a rodada.** Passou de `max_review_rounds` sem convergir: **B4**, park com o resumo
   do que está em disputa.

Mudanças de escopo pedidas no review ("aproveita e muda X") viram card de follow-up, não
commit neste PR, salvo se o reviewer insistir e o orçamento permitir. Nesse caso, registre no
PR.

### Ataque

`attack:survived` é um blocker: trate a correção no ciclo de review e **não remova a label só
porque corrigiu**. Depois do push da correção, rode `attack-local` de novo.

**Quem remove a label:** o `attack-local`, no fim da revalidação, quando o relatório novo fecha
com **0 SURVIVED da mudança** (pré-existente com card `[FIX]` não conta). Na mesma ação ele tira
o PR do draft, se foi ele quem o colocou. Se a revalidação rodou num contexto sem permissão no
host, o `watch-pr` remove no lugar dele, depois de conferir as duas condições:
1. o último relatório diz 0 SURVIVED da mudança;
2. o relatório cobre o código atual.

**O relatório cobre o código atual?** Compare o `head_sha` auditado com o head do PR (no
adaptador do GitHub, `attack_report.coversHead`):

| `coversHead` | Ação |
| :--- | :--- |
| `true` | O relatório vale para o código atual; siga o que ele diz, sem rodar de novo |
| `false` | Veja o que mudou: `git diff --name-only <auditedSha> <headSha>`. Só testes ou documentação: continua valendo. Código de produção: rode `attack-local` de novo |
| `null` | O relatório não informa o commit. Rode de novo se houve push depois da data dele |

Só confie em relatório publicado pela conta do agente ou por alguém do time: em repo público,
qualquer pessoa pode comentar com o marcador. Confira `author` e `authorAssociation`.

### CI

Sem nenhum check, descubra o motivo antes de esperar (no adaptador, `ci.checks_status`):

| `checks_status` | Significa | Ação |
| :--- | :--- | :--- |
| `absent` | O projeto não tem CI (`ci_configured: false`) | Não espere. A validação local completa de `validation.md`, no head atual, faz o papel do CI; registre o resultado no PR |
| `not_reported` | Há CI, mas nenhum check apareceu | Espere um ciclo. Se continuar assim, veja se o workflow dispara para este PR (filtros de branch ou caminho, aprovação para fork, draft) |
| `pending` | Rodando | [Esperar](#esperar) |
| `unknown` | A leitura falhou | Repita a leitura; não conclua que está verde |

Com falha:

1. Logs do que falhou: `host.ci.logs`.
2. Classifique:
   - **Relacionado ao diff** (o teste toca código alterado, ou a falha reproduz localmente
     com o comando de `validation.md`): corrija na rodada. Registre cada tentativa
     (`checkpoint.sh attempt`); o limite `max_fix_attempts` leva a **B4**.
   - **Base quebrada** (a mesma falha aparece na branch padrão): **B3**. Comente no PR,
     `notify.send` (`ci_broken_base`) e faça park.
   - **Suspeita de flaky** (timeout, erro de rede/infra, teste sem relação com o diff, passa
     local, ou listado em "Testes instáveis conhecidos" do `validation.md`): **reexecute uma
     única vez** (`host.ci.rerun`) e registre no estado.
3. Falhou de novo depois da reexecução: deixa de ser "flaky" e passa a ser falha real.
   - Relacionada ao diff: corrija.
   - Sem relação: crie um card `[FIX]` para o teste instável (`tracker.create`, `type:fix`,
     estado `fix_cards_state`), comente no PR com o link e faça park em **B3**, para um humano
     decidir se faz o merge assim mesmo.

### Base

- Atrás da base sem conflito: só atualize se a proteção da branch exigir
  (`host.pr.update_branch` ou rebase).
- Com conflito: `git rebase <remote>/<default_branch>`.
  - Conflito trivial (imports, lockfile, linhas adjacentes): resolva, revalide e faça
    `git push --force-with-lease` **na sua branch**.
  - Conflito que exige entender a intenção da outra mudança: **B7**.

### Merge

Conforme `merge_policy` do `repo.md`:
- `human` (default): não faça merge. Comente uma vez que o PR está pronto (aprovações + CI
  verde), notifique se configurado e espere.
- `auto-merge`: com as aprovações exigidas, ligue o auto-merge (`host.pr.merge`, variante
  auto).
- `agent`: com todos os gates verdes (aprovações, CI ou validação local se não há CI, sem
  `attack:survived`, sem thread bloqueante), faça o merge (`host.pr.merge`) com a
  `merge_strategy`.

### Esperar

Quando nada mudou:
- Se o agente tem agendamento (tarefa recorrente, wakeup, cron), agende o próximo snapshot e
  encerre a sessão com o status.
- Senão, faça polling com backoff (1, 2, 5, 10, 10… min) até `wait_timeout_minutes`. Depois,
  salve o estado e saia com: a situação atual, o que se espera e de quem, e como retomar
  (pedir ao agente "watch-pr <PR>").

O adaptador do GitHub omite a dica de `gh event listen` que o `gh` imprime a cada leitura. Se a
sua versão do `gh` tem esse comando e a sessão pode ficar esperando, ele substitui o polling.

Esperar por revisão humana não é bloqueio. Não faça park por demora.

## Fechamento

Depois de confirmar o merge no snapshot:

1. `tracker.move` → `done` e `tracker.comment` com o link do PR, o SHA do merge e os cards de
   follow-up.
2. Remova `agent:wip` e comente `[dedalo:unlock] motivo=merged`. Mantenha `agent:pr` no PR,
   que serve para métricas.
3. Branch: apague a remota se o host não apagou (`delete_branch_after_merge`). Localmente:
   `git switch <default_branch> && git pull && git branch -d <branch>`.
4. Apague o estado do card (`checkpoint.sh remove --card <id>`).
5. `notify.send` (`pr_merged`).
6. Mova de `backlog` para `ready` (`tracker.move`) os cards que só esperavam este: o comentário do
   `plan-cards` diz `aguarda:`, todas as dependências estão `done` e o Definition of Ready está
   cumprido. Os que têm `falta:` e os `[FIX]` continuam com um humano.
   Informe quais cards ficaram desbloqueados e sugira o próximo `run-card`. Se algum
   `instructions.md` tem `review_after` igual a este card, sugira antes o `write-rules`: já há
   código para substituir as regras de documento.
7. Se `docs/agents/health.md` tem provedor, sugira o `watch-health` para **depois do deploy**, com o
   que o bloco "O que pode quebrar" do PR mandava observar. Merge não é deploy: não rode agora por
   conta própria.

## Park

Bloqueios e protocolo do contrato `blocks`. Aqui os mais comuns são B3
(base/CI), B4 (review ou correção sem convergir) e B7 (conflito, permissão, operação sem
ligação). Ao fazer park com PR aberto, converta-o para draft (`host.pr.draft`) e comente no
PR, além do comentário no card.

## Pronto quando

- **Terminal "mergeado":** os 7 passos do fechamento feitos.
- **Terminal "park":** protocolo cumprido, PR em draft com comentário.
- **Saída por tempo:** estado salvo, todo comentário visto até agora respondido (com
  marcador), nenhum push pendente, e uma instrução clara de retomada.
