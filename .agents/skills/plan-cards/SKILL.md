---
name: plan-cards
description: 'Quebra um escopo (PRD em docs/product, épico, RFC ou pedido descrito) em cards técnicos executáveis por agentes. Varre tracker, código e trabalho em andamento contra redundância, aplica heurísticas de fatiamento vertical e de tamanho de PR, mostra uma prévia obrigatória e só depois da aprovação cria os cards, cada um com 5 seções e âncoras file:line verificadas. Use quando pedirem para quebrar em tarefas, cards ou issues, montar o backlog técnico, fatiar um épico, planejar a implementação de um PRD, ou logo depois do shape-product.'
compatibility: 'Agnóstica a modelo, agente, stack e ferramentas. Requer um agente que leia arquivos e execute comandos num repositório git, e docs/agents/ criado pelo setup-project (ou tracker local).'
metadata:
  framework: dedalo
  version: "0.4.1"
---

# plan-cards

Um card bom é o que um agente consegue executar sem perguntar nada e que vira um PR pequeno
o bastante para ser revisado de verdade. Esta skill produz esses cards. A prévia é
obrigatória porque cards criados no tracker notificam pessoas, poluem o backlog e são
chatos de desfazer.

## Pré-requisitos

- `docs/agents/` configurado. Sem ele, ofereça rodar `setup-project`. Se o usuário quiser
  seguir assim mesmo, use `tracker: local` e o orçamento de 300 linhas.
- Leia `docs/agents/README.md` (idioma), o frontmatter de `workflow.md` (`adr_dir`, `state_dir`), `tracker.md`
  (`states`, `state_mechanism`) e `repo.md` (`diff_budget_lines`, `diff_budget_count_tests`).
- Contratos em `docs/agents/contracts/`: `card.md` (formato, Definition of Ready, labels),
  `diff-budget.md` (o que conta na estimativa), `change.md` (quem mais usa o código, em cards `[FIX]`),
  `operations.md` (como executar `tracker.*` e
  `host.*`) e `autonomy.md` (nenhum nível dispensa a prévia).
- **Sem a pasta de contratos** (configuração antiga, `contract_version: 1`): vale o que o `workflow.md`
  do projeto disser e, no que faltar, `<skills_dir>/setup-project/templates/contracts/`. **Falta só um
  contrato** (criado numa versão mais nova): leia-o nessa mesma pasta. Nos dois casos, sugira atualizar
  com o `setup-project`.
- Entrada: caminho de um PRD, ID de um item no tracker ou uma descrição. Se for um PRD com
  Open question **bloqueante**, pare e liste-as. Fatiar em cima de dúvida bloqueante gera
  cards errados com cara de certos.

## Passo 1: entender o escopo e o código

- Leia o PRD inteiro e os `instructions.md` dos módulos que ele toca.
- Localize no código cada ponto que a mudança vai tocar. É daí que saem as âncoras. Abra os
  arquivos; não ancore pelo nome.

## Passo 2: varrer redundância

Para cada RF, investigue três fontes:

1. **Tracker:** cards abertos e fechados nos últimos meses com termos do RF
   (`tracker.search`).
2. **Código:** o comportamento já existe? Procure pontos de entrada, serviços, feature flags e
   testes com nomes parecidos (`git grep` ou a busca do agente).
3. **Trabalho em andamento:** PRs abertos que tocam os mesmos arquivos (`host.pr.search`) e
   branches recentes (`git branch -r --sort=-committerdate`).

Classifique cada RF como **novo**, **já existe** (link, sem card), **parcial** (card só para
a lacuna) ou **em conflito** (vira dependência ou pergunta). Esse relatório entra na prévia.

## Passo 3: decisões técnicas

Se o escopo exige decisão estrutural (serviço novo, schema, contrato público, troca de
biblioteca), escreva uma nota curta: uma seção "Notas técnicas" no PRD ou um ADR em
`<adr_dir>/NNNN-<slug>.md` (contexto, decisão, alternativas, consequências).

- **`adr_dir` vem do frontmatter de `docs/agents/workflow.md`.** Só use `docs/adr` se a chave não
  existir. Se o repo já guarda ADRs em outra pasta, siga a pasta real e proponha corrigir a
  chave.
- **Numere pelo que existe:** liste o diretório e use o próximo número. Leia os ADRs em vigor
  antes de decidir de novo o que já foi decidido.
- **Em projeto novo, o ADR é obrigatório** (stack, persistência, contrato de erro, concorrência),
  porque o `write-rules` extrai as regras dele. Ele fica `proposto` até a aprovação da prévia
  (passo 6) e então passa a `aceito`.
- As restrições técnicas que o stakeholder deu no PRD (seção 9) entram no ADR como contexto, já
  decididas.

Decisões irreversíveis **não são tomadas aqui**. Elas aparecem na prévia como perguntas, e os cards
que dependem delas ficam em `backlog`.

## Passo 4: fatiar

Leia `references/slicing.md` antes de fatiar. Em resumo:

- **1 card = 1 PR = 1 intenção revisável**, com testes no mesmo card.
- **Fatias verticais** (um caminho funcionando de ponta a ponta) antes de fatias por camada.
- **Ordem do grafo:** schema/infra → domínio → interface/integração.
- **Tamanho:** estime linhas por arquivo, com **produção e testes em separado**. A estimativa
  precisa caber em **80%** de `diff_budget_lines` (a soma, ou só produção se
  `diff_budget_count_tests: false`), porque estimativas erram para baixo. Acima disso, divida.
  S ≤ 100, M ≤ 200, L acima de 200.
- **Helpers de teste cedo:** se vários cards vão precisar do mesmo preparo (subir o app, criar
  registros, relógio controlável), planeje `test/helpers/` (ou o equivalente da stack) num dos
  primeiros cards.
- **Migração em expand/contract:** cards separados para expandir, migrar uso e contrair.
- **Refactor separado de mudança de comportamento.**
- **Feature flag** quando o comportamento visível fica incompleto entre cards.
- Cada card, sozinho, deixa a `main` verde e implantável.

## Passo 5: escrever os cards

Use exatamente o formato do contrato `card` (cabeçalho `[dedalo:card v1]` e as
cinco seções numeradas: **1 Contexto, 2 Mudança, 3 Critérios de aceite, 4 Testes,
5 Limites**), com o texto e os títulos no idioma `docs`.

- **Verifique cada âncora**: o arquivo existe e a linha contém o que você diz. Âncora errada
  faz o `run-card` parar em B1.
- Arquivos novos: `novo:` mais um arquivo-modelo existente a seguir.
- Critérios de aceite derivados dos CA/RF do PRD, citando o ID.
- Seção 4 diz **quais testes** escrever, onde, seguindo qual teste existente, e o comando
  focado.
- Criticidade = a maior entre os módulos tocados (do `instructions.md`). Em projeto novo, que
  ainda não tem `instructions.md`, avalie pelo PRD com a tabela do `write-rules`, passo 3.
  Alta → `risk:high`.
- **Contratos compartilhados entre cards.** Se um card cria ou antecipa algo que outro card vai
  consumir (função, schema, formato de objeto, evento, código de erro), a seção 2 dos **dois**
  leva a subseção `### Contratos compartilhados entre cards`, com o mesmo texto: nome e caminho,
  assinatura ou shape com tipos, erros, invariantes, quem produz e quem consome. Sem isso, cada
  card inventa o seu formato e o segundo descobre a diferença no meio da execução. Modelo em
  `references/slicing.md` § 5.
- **Card `[FIX]`:** busque os outros usos do código com defeito (contrato `change`). A seção 2 aponta para a
  causa, e não só para o caminho relatado, e lista cada uso com o que se espera dele: mesmo defeito ou
  comportamento a preservar. A seção 4 tem um teste para cada caminho que muda.
- Dependências por referência temporária (`C1`, `C2`...) até existirem IDs reais. Garanta
  que não há ciclo.

## Passo 6: prévia obrigatória

Mostre numa mensagem, antes de criar qualquer coisa:

1. **Tabela:** ordem, ref, título, tipo, linhas estimadas (produção + testes), depende de, estado
   inicial, criticidade, RFs.
2. **Cobertura:** cada RF → cards, ou "já existe" / "fora de escopo" com motivo. Nenhum RF
   pode sumir sem explicação.
3. **Relatório de redundância** do passo 2.
4. **Contratos compartilhados:** cada um, com o card que produz e os que consomem.
5. **Perguntas** (decisões técnicas, conflitos).
6. **Corpo completo de cada card.** Se forem mais de ~6, mostre a tabela e os 2 primeiros
   inteiros e ofereça os demais.

Peça aprovação explícita. Aceite edições ("junta C3 e C4", "tira o C6") e mostre a prévia
de novo se a mudança for estrutural.

Sem sessão interativa (sem como receber o "sim"): grave a prévia em
`<state_dir>/plan-<slug>.md`, informe o caminho e encerre **sem criar nada**.

## Passo 7: criar

Depois do "sim":

1. Crie na ordem topológica, para que `depende de` use IDs reais (`tracker.create`).
2. Estado inicial, já na criação:

   | Card | Estado | Label, se `state_mechanism: label` |
   | :--- | :--- | :--- |
   | Sem dependência aberta e cumpre o Definition of Ready (o primeiro do grafo, e qualquer outro que possa andar em paralelo) | `ready` | `status:ready` |
   | Depende de card que ainda não está `done` | `backlog` | `status:backlog` |
   | Não cumpre o Definition of Ready | `backlog` | `status:backlog` |

   Use o nome real mapeado em `states` do `tracker.md`. Se o estado é coluna ou status nativo, faça
   com `tracker.move` e não crie a label: duas fontes para o mesmo estado divergem. Em `backlog`,
   comente o motivo (`tracker.comment`), porque é ele que diz quem promove depois:
   `aguarda: #12` (o `watch-pr` move para `ready` no fechamento da dependência) ou
   `falta: <o quê>` (um humano resolve).
3. Demais labels (`tracker.label`): `size:*`, `risk:high` quando aplicável, mais as do time.
4. Vincule ao épico/item de produto, se houver.
5. Atualize `cards:` no frontmatter do PRD e a seção de cobertura.
6. Relate os IDs criados e qual card está pronto para o `run-card` primeiro. Em projeto novo,
   com o ADR aprovado, o próximo passo é o `write-rules`, antes do primeiro `run-card`.

## Pronto quando

- [ ] Todo RF do escopo está coberto por card(s) ou marcado "já existe" / "fora de escopo",
      com motivo.
- [ ] Todo card tem as 5 seções, âncoras verificadas, estimativa (produção e testes) ≤ 80% do
      orçamento e dependências sem ciclo.
- [ ] Todo contrato entre cards está escrito, igual, em quem produz e em quem consome.
- [ ] Cada card nasceu com o estado certo: `ready` sem dependência aberta, `backlog` com o motivo
      comentado.
- [ ] A prévia foi aprovada antes de qualquer `tracker.create` (ou foi gravada em arquivo,
      sem criar nada, em sessão não interativa).
- [ ] O PRD aponta para os cards criados, e o relatório diz qual card executar primeiro.
