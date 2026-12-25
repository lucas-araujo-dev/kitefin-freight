---
name: run-card
description: 'Executa um card de ponta a ponta, em qualquer stack. Trava o card no tracker, cria a branch, escreve os testes primeiro (test-first), implementa, valida com os comandos do projeto, respeita o orçamento de diff, roda attack-local quando a criticidade pede, abre o PR e encadeia o watch-pr. Grava checkpoints para outra sessão continuar de onde parou e, num bloqueio (B1–B7), faz park: salva o estado, avisa e sai limpo. Use quando pedirem para implementar, executar, pegar ou resolver um card, issue ou ticket ("implementa o #123", "pega o próximo card", "faz os próximos 3 cards"), ou para retomar um card parado ou interrompido ("continua o #123").'
compatibility: 'Agnóstica a modelo, agente, stack e ferramentas. Requer um agente que leia/escreva arquivos e execute comandos num repositório git, e docs/agents/ criado pelo setup-project. O script auxiliar usa bash; sem bash, siga o algoritmo descrito.'
metadata:
  framework: dedalo
  version: "0.4.1"
---

# run-card

Leva um card de `ready` a um PR aberto, sem atalhos. Duas ideias guiam tudo:

- **Prova antes de código.** O teste que falha pelo motivo certo é a especificação
  executável do card. Sem ele primeiro, não há como saber se a implementação resolve o
  problema certo.
- **Parar limpo é sucesso.** Quando um bloqueio aparece, o melhor resultado é um park bem
  documentado. Uma mudança forçada que alguém vai ter de desfazer é pior.

## Pré-requisitos

Leia `docs/agents/README.md`, `workflow.md`, `tracker.md`, `repo.md`, `review.md`,
`validation.md` e `observability.md`. Sem `docs/agents/`, pare e ofereça o `setup-project`.

**Contratos** (`docs/agents/contracts/`): as regras abaixo valem como estão lá, e esta skill não as
repete.

| Contrato | Leia para |
| :--- | :--- |
| `autonomy.md` | Nível de autonomia, trava, checkpoint, retomada e fila. **Antes do passo 1** |
| `card.md` | Definition of Ready, estados e labels |
| `blocks.md` | B1–B7 e o protocolo de park |
| `change.md` | Quem mais usa o código e até onde vai a correção de um bug. Passos 4 e 6 |
| `diff-budget.md` | Passo 8 |
| `verdicts.md` | Marcadores e veredictos do ataque |
| `operations.md` | Como executar `tracker.*`, `host.*` e `notify.send`; o que fazer sem uma capacidade |

- **Sem a pasta de contratos** (configuração antiga, `contract_version: 1`): vale o que o `workflow.md`
  do projeto disser e, no que faltar, `<skills_dir>/setup-project/templates/contracts/`. **Falta só um
  contrato** (criado numa versão mais nova): leia-o nessa mesma pasta. Nos dois casos, sugira atualizar
  com o `setup-project`.
- **Operações:** só pelas ligações dos arquivos acima. Outra ferramenta, só com o "ok" do
  usuário (contrato `operations`).
- **Comandos de validação:** só os de `validation.md`. Exemplos nesta skill são ilustrativos.

Working tree com mudanças do usuário: **não** faça stash nem descarte por conta própria.
Pergunte. Em sessão não interativa, saia com B7 **antes** de travar o card.

## Checkpoints

Ao **entrar** em cada passo a partir do 2, depois de cada commit e depois de cada efeito externo,
grave o estado (contrato `autonomy`). Com bash:

```bash
ck() { bash <dir-desta-skill>/scripts/checkpoint.sh "$@"; }   # redefina a cada chamada, se o shell não persiste
ck start    --card <id> --branch <branch> --base <remote>/<default_branch>          # passo 2, antes de travar
ck save     --card <id> --skill run-card --step 6 --next "critério 2: fazer passar o teste do cupom vencido"   # --skill: o attack-local troca esse campo
ck decision --card <id> --text "<o quê, por quê, como desfazer>"
ck attempt  --card <id> --key <falha> --text "<hipótese>" --max <max_fix_attempts>   # sai com 2 no limite: B4
ck resume   --card <id> --stale-minutes <state_stale_minutes>
```

Sem bash, edite `<state_dir>/<card>.md` no formato do contrato. Um checkpoint custa um segundo; uma
sessão perdida custa o card inteiro.

## Passo 1: selecionar e ler o card

- Com ID: `tracker.read`.
- Sem ID ("pega o próximo"): `tracker.list_ready` e escolha o de maior prioridade, com
  dependências `done` e sem trava.
- **Vários cards**, ou `autonomy: continuous`: siga "Fila e limites" do contrato `autonomy`. Os
  passos 1 a 12 valem para cada card.
- **Retomada:** se há estado local do card, se ele está `parked`, ou se está travado com o seu
  `run_id`, vá para [Retomar](#retomar) antes de qualquer outra coisa.

**Definition of Ready:**
- as cinco seções existem;
- os critérios são testáveis e não se contradizem;
- as dependências estão `done` (senão **B2**);
- as âncoras existem.

Âncora que mudou de linha mas cujo conteúdo você localiza: atualize e siga. Âncora que você
não acha, ou critério ambíguo/contraditório, é **B1**.

## Passo 2: travar

Verifique a trava (contrato `autonomy`). Se é de outro, **B7**: informe e saia sem tocar no card.
Senão, crie o checkpoint (`start`), trave com o `run_id` que ele devolveu, releia e confirme.

## Passo 3: branch e baseline

```bash
git fetch <remote>
git switch -c <branch_pattern preenchido> <remote>/<default_branch>
```

Rode a validação relevante **antes de mudar qualquer coisa**: `test_focused` nos testes da
área, mais as etapas rápidas (format, lint, typecheck) que existirem. Se a base já está
vermelha, é **B3**. Exceção: num repo ainda sem testes, o runner que sai com erro só por não achar
nenhum (ver "Observações" do `validation.md`) não é base vermelha. Sem a baseline você acaba culpando a sua mudança, ou "consertando" o que
não é seu.

## Passo 4: regras aplicáveis

Para cada diretório que o card vai tocar, junte o `instructions.md` da raiz e o de cada nível
até o arquivo. Anote:
- regras **MUST** e seus comandos de verificação;
- a **criticidade** (a maior entre os módulos tocados);
- **violações conhecidas**: não as corrija fora do escopo;
- **quem mais usa** o código que você vai mudar (contrato `change`). Num bug, é o que diz se a correção
  fica no caminho do card ou no código compartilhado.

Se o card exige violar uma MUST, tocar `protected_paths` do `repo.md`, ou adicionar
linguagem, ferramenta ou dependência que o projeto não usa, é **B6**.

## Passo 5: testes primeiro

Com `autonomy: supervised`, mostre antes o plano (testes por critério, arquivos que vão mudar,
decisões em aberto) e espere o "ok".

1. Escreva os testes da seção 4 do card, um ou mais por critério de aceite, no framework de
   testes que o projeto já usa, seguindo o arquivo-modelo indicado.
2. Rode-os com `test_focused`. Eles **precisam falhar pelo motivo certo**: asserção sobre o
   comportamento ausente. Erro de compilação, import ou fixture não conta. Se um teste passa
   antes da implementação, ele não prova nada: reescreva-o, ou descubra se o comportamento
   já existe (nesse caso é B1, card redundante).
3. Guarde a evidência (comando + trecho da falha) para o PR.
4. Com `merge_strategy: squash`, faça um commit só dos testes, que documenta o test-first
   no histórico do PR. Com merge/rebase, mantenha testes e código no mesmo commit, para não
   deixar commit vermelho na branch padrão.

**Avance por fatias.** Comece pelo caminho feliz do primeiro critério, porque é ele que prova que
o ponto de entrada existe. Depois faça um critério por vez: teste vermelho, menor código que o
deixa verde, próximo. Escrever todos de uma vez também vale, desde que cada um falhe pelo próprio
motivo.

**Cuidado com o 404 que passa sozinho.** Antes de a rota existir, o servidor responde 404 a tudo.
Um teste como "pedido inexistente devolve 404" fica verde sem nenhuma implementação, e um
"não pode acessar" que aceita 404 também. O mesmo vale para qualquer teste de ausência ("não
grava", "não envia", "lista vazia"). Para ele provar algo:
- combine com uma asserção positiva **no mesmo teste**: crie o recurso, confirme o 200 na mesma
  rota e só então peça o ID inexistente; ou
- verifique o que só a rota real devolve, como o código de erro de domínio
  (`order_not_found`), não apenas o status.

A falha que conta como vermelho é um **erro de asserção num cenário positivo** (ex.:
`AssertionError: 404 !== 201`). `TypeError`, erro de import e conexão recusada não contam. Se um
teste negativo só pode ficar vermelho depois que a rota existir, diga isso na evidência e confirme
que ele falha com a validação desligada.

### Quando o teste vermelho é que está errado

Durante a implementação você pode descobrir que o próprio teste novo tem defeito: valor esperado
calculado errado, fixture inválida, ou caso que não existe no transporte (o cliente HTTP recusa o
header antes de enviar; um corpo em `GET` que nunca chega). Corrigi-lo no commit verde, ou remover
o caso impossível, é permitido com estas condições:

- **A fonte do valor certo é o card, o PRD ou a especificação**, nunca a saída do código que você
  acabou de escrever.
- **Não afrouxa a asserção.** Trocar igualdade por "contém", exato por aproximado, um status por
  uma lista de status ou apagar o caso difícil é afrouxar.
- O teste corrigido ainda **falha sem a implementação**. Confirme desfazendo por um instante a
  linha que o deixa verde, ou rodando-o num worktree do commit vermelho.
- Caso removido por ser impossível no cliente: antes, veja se é possível por socket bruto. Se for,
  é um ataque para o `attack-local`, não um caso impossível.
- **Fica registrado nas evidências do PR** (passo 11): qual teste, o que estava errado, de onde
  vem o valor certo.

Se o erro está no critério do card, e não no teste, é **B1**.

## Passo 6: implementar

- A menor mudança que deixa os testes verdes e cumpre o card. Siga as regras e os
  arquivos-modelo das âncoras.
- **Atalho** é a solução que serve agora e tem um limite conhecido, mesmo que o card a autorize. Deixe junto
  dele um comentário `shortcut: <limite>, <quando rever>`, com um gatilho que dê para notar:
  `// shortcut: busca linear, rever quando a lista passar de mil itens`. Se nenhum dos dois é claro, não é
  atalho: resolva direito ou trate como **B6**. Escolha simples e sem limite à vista não leva o comentário.
- **Instrumente** conforme o `observability.md`.
- Feature flag se o card pede, com o mecanismo de flags que o projeto já usa.
- Cumpra à risca os "Contratos compartilhados entre cards" da seção 2, se houver: outro card
  conta com eles. Se precisar mudar um, atualize os cards consumidores (`tracker.comment`) e
  registre no PR.
- Num bug, corrija a causa (contrato `change`): o **mesmo defeito** em outro caminho faz parte do card,
  mesmo fora da seção 2.
- Nada mais fora da seção 2 do card. Achou outro problema? Anote para o PR e para um card
  sugerido, mas não corrija agora.

## Passo 7: validar

Rode as etapas de `validation.md` na ordem de `order`. Para cada falha, diagnostique e
corrija. Registre cada **tentativa por falha distinta** antes de fazê-la (`checkpoint.sh attempt`):
depois de `max_fix_attempts` tentativas *diferentes* sem progresso na mesma falha, é **B4**.
Tentativas de sessões anteriores contam. Repetir a mesma correção não é tentativa nova: leia as
que já foram registradas antes de escolher a próxima.

Nunca, para ficar verde: pular ou desabilitar teste, afrouxar lint, adicionar supressões, ou
alterar teste existente para casar com comportamento errado. Se um teste existente está de
fato errado diante do card, corrija-o e explique no PR. Para os testes novos deste card, vale
"Quando o teste vermelho é que está errado" (passo 5).

## Passo 8: orçamento de diff

Aplique o contrato `diff-budget`: teto efetivo, o que conta, isenções e decisão. Com bash:

```bash
bash <dir-desta-skill>/scripts/diff-budget.sh --base <remote>/<default_branch> \
  --budget <teto efetivo> --exclude '<glob>' ...   # um --exclude por item de diff_budget_exclude
```

Acrescente `--exclude-tests` se `diff_budget_count_tests: false`, `--overshoot` se
`diff_overshoot_pct` não é 10 e `--test-glob '<glob>'` se os testes do projeto não seguem os nomes
comuns (`--help` lista os padrões). O script sai com 2 acima do limite: enxugue ou é **B5**.

## Passo 9: auto-review

Releia o diff inteiro (`git diff <merge-base>`) como revisor:
- cada critério de aceite tem teste correspondente?
- comandos de verificação das MUST rodam limpos?
- toda decisão tomada sozinho está registrada no estado?
- num bug, algum outro uso do código corrigido continua com o mesmo defeito?
- todo atalho do diff tem o comentário `shortcut:`, com o limite **e** quando rever?
- o que o card afirma e você não conferiu (outro repositório, serviço externo, ambiente real) está anotado
  para o PR?
- algo fora do escopo, código de debug, TODO sem card, segredo, dado pessoal em log?
- mensagens, logs e nomes seguem o idioma e o estilo do projeto?

## Passo 10: ataque local

| Criticidade | Ação |
| :--- | :--- |
| alta | Rode `attack-local` (obrigatório) |
| média | Rode se o diff toca entrada externa, authz, dinheiro/quantidades, concorrência ou parsing |
| baixa | Pule |

O ataque roda num worktree separado, que só vê o que está commitado: faça antes o commit local da
implementação (sem push).

Para rodar `attack-local`: invoque a skill pelo nome, se o agente suporta. Senão, leia
`<skills_dir>/attack-local/SKILL.md` e siga-o. Se houver contexto isolado (subagente),
prefira-o. `SURVIVED` dentro da mudança volta para o passo 6, e a correção conta para o B4.
Os testes de regressão que o ataque mantiver entram no diff, mas são isentos do orçamento
(passo 8). Depois de uma correção, meça de novo: a parte de produção conta.

## Passo 11: commit, push e PR

Com `autonomy: supervised`, mostre o diff resumido e o corpo do PR e espere o "ok" antes do item 2.

1. Commits na convenção de `repo.md` (`commit_convention`, `commit_example`), no idioma
   `commits`.
2. `git push -u <remote> <branch>`.
3. Corpo do PR no idioma `docs`. Leia `references/pr-template.md` antes de escrever: ele traz o
   modelo padrão e como preencher cada bloco. Em resumo:
   - o template de `pr_template` é seguido como está, sem criar nem tirar seções; com `none`, use o
     modelo padrão;
   - a descrição tem quatro blocos: **o que mudou**, **por que mudou**, **como testar** (no produto
     rodando, não a suíte) e **o que pode quebrar** (inclui o que observar após o deploy e como
     reverter);
   - as evidências são obrigatórias: falha antes e verde depois, testes corrigidos no caminho,
     tamanho do passo 8 (com justificativa se houve estouro), decisões tomadas sozinho, atalhos novos, o
     que não foi verificado e relatório do `attack-local`. Se o template do time não tem lugar para elas,
     vão em comentário;
   - cada atalho novo aparece no PR com o limite **e** quando rever. Só apontar para o comentário no código
     não basta: é no PR que alguém decide se aceita o atalho;
   - nada inventado: link, passo ou conta que você não conhece vira TODO e aparece no resumo final.
4. Se a branch já tem PR aberto (`host.pr.search`), atualize-o em vez de criar outro. Grave o
   número no checkpoint (`--pr`) assim que o tiver. Senão,
   `host.pr.create`: base = `default_branch`, título = `pr_title_pattern` com `{title}` curto, no
   imperativo e específico (diz o que mudou, não "ajustes" ou "correções"), labels =
   `pr_labels` (+ `risk:high` se a criticidade é alta), reviewers de `review.md`, draft se
   `draft_first`.
5. `tracker.move` → `in_review` e `tracker.comment` com o link do PR. `notify.send`
   (`pr_opened`) se configurado.

## Passo 12: encadear o watch-pr

Invoque a skill `watch-pr` com o PR (pelo nome, se o agente suporta; senão leia
`<skills_dir>/watch-pr/SKILL.md` e siga-o). Se a sessão não puder ficar esperando, grave
`--status waiting`, termine com o PR aberto e diga como retomar: pedir ao agente "watch-pr <PR>".

## Bloqueios e park

Definições e protocolo de park: contrato `blocks`, à risca. Onde cada um costuma aparecer aqui:

| Bloqueio | Onde |
| :--- | :--- |
| B1 | Passo 1; passo 5 (o teste já passa, ou o critério está errado) |
| B2 | Passo 1 |
| B3 | Passo 3 |
| B4 | Passos 7 e 10 |
| B5 | Passo 8 |
| B6 | Passos 4 e 6; qualquer pergunta em sessão não interativa |
| B7 | Passo 2, push, conflito de rebase, operação sem ligação utilizável |

O campo "Para destravar" precisa dizer a decisão ou ação exata que falta. "Precisa de ajuda"
não serve.

## Retomar

Siga "Retomada" do contrato `autonomy`, começando por `checkpoint.sh resume`. Só continue com
`RESUME`, `WAITING` ou `PARKED`, e depois de conferir no host e no tracker o que o script não vê. Se
a trava foi liberada no park, trave de novo com o mesmo `run_id`.

Única exceção: `DIVERGED` porque a branch não existe, com o estado no passo 2 ou 3. A sessão caiu antes
de criá-la; siga o que o contrato diz para esse caso.

Antes de refazer um passo, veja se ele já aconteceu:

| Passo no estado | Já aconteceu se | Então |
| :--- | :--- | :--- |
| 2 | O card tem `[dedalo:lock]` com o seu `run_id` | Não trave de novo. Vá para o 3 |
| 5 | A branch tem commit de testes e eles falham pelo motivo certo | Vá para o 6. Não reescreva os testes |
| 6 | Os testes da seção 4 passam | Vá para o 7 |
| 10 | Há relatório com `head_sha` igual ao HEAD | Vá para o 11 |
| 11 | `host.pr.search` acha PR da branch | Atualize-o; confira label, card e comentário um a um |
| 12 | O PR está aberto | `watch-pr` |

Rode sempre o passo 7 inteiro antes de abrir o PR, mesmo que o estado diga que já passou: a
validação que vale é a do HEAD atual.

## Nunca

- Force-push na branch padrão ou em branch que não foi criada por você.
- Mergear o próprio PR, salvo `merge_policy: agent` (e mesmo assim via `watch-pr`).
- Usar credenciais ou serviços de produção/staging para validar.

## Pronto quando

Uma das duas saídas, nunca um meio-termo:

- **PR aberto:** testes escritos antes e com falha registrada; validação completa verde;
  diff dentro do orçamento (ou estouro justificado); ataque feito quando exigido; PR com
  os quatro blocos da descrição, evidências e labels; card em `in_review` com o link;
  `watch-pr` encadeado ou instrução de retomada dada.
- **Park:** os 6 passos do protocolo cumpridos, working tree limpo, trava liberada e "Para
  destravar" específico.

Nos dois casos, o checkpoint reflete a saída (`waiting` ou `parked`) e o resumo lista as decisões
tomadas sozinho. Numa fila, vale card por card, e o resumo diz por que ela parou.
