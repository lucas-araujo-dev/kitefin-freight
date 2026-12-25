---
name: setup-project
description: 'Configura uma única vez um repositório para os agentes do Dédalo, em qualquer stack e com qualquer agente. Detecta tracker, host do repo, reviewers e bots, notificador, comandos de validação, labels, stack de observabilidade e idioma; liga cada operação (tracker.*, host.*, notify.send, health.*) ao meio disponível (CLI, MCP, API, arquivo ou manual); consolida o que faltar em UMA rodada de perguntas; grava docs/agents/*.md e vincula nos arquivos de instrução de agente (AGENTS.md, CLAUDE.md e afins). Use quando pedirem para configurar, inicializar ou preparar o repo para os agentes, quando outra skill do Dédalo não achar docs/agents/README.md, ou quando a configuração mudou (novo tracker, novo CI, outro comando de teste).'
compatibility: 'Agnóstica a modelo, agente, stack e ferramentas. Requer um agente que leia/escreva arquivos e execute comandos num repositório git. O script auxiliar usa bash; sem bash, siga o procedimento descrito.'
metadata:
  framework: dedalo
  version: "0.4.1"
---

# setup-project

Todas as outras skills dependem de fatos sobre o projeto: onde ficam os cards, como validar,
quem revisa, para onde avisar. Adivinhar isso a cada execução é lento e inconsistente. Esta
skill descobre esses fatos uma vez, confirma com o time e os grava em `docs/agents/`, que é
versionado, editável e lido da mesma forma por qualquer agente ou modelo.

## Princípios

- **Detectar antes de perguntar.** Cada pergunta ao humano custa mais que dez leituras.
  Pergunte só o que não dá para inferir com confiança ou o que é decisão do time.
- **Uma rodada só.** Junte todas as dúvidas numa mensagem.
- **Sem viés de stack ou de ferramenta.** Descubra o que o projeto *usa*. Não sugira trocar
  nada. Listas de ferramentas conhecidas servem de pista, não de limite.
- **Portável entre agentes.** Ao ligar uma operação, prefira meios que qualquer pessoa ou
  agente do time consegue usar (CLI, API) aos que existem só na sua sessão (um servidor MCP
  local). Registre os dois quando houver.
- **Nada de segredos no repo.** Credenciais entram só como *nome* de variável de ambiente.
- **Idempotente.** Rodar de novo atualiza sem destruir edições humanas.
- **Ação externa só com confirmação.** Criar labels ou itens no host/tracker entra na rodada
  de perguntas.

## Passo 1: coletar sinais

Se houver bash, rode o coletor (somente leitura) da raiz do repositório:

```bash
bash <dir-desta-skill>/scripts/detect.sh
```

Sem bash, colete o mesmo à mão com as ferramentas que tiver:
- remotes, branch padrão, últimos 30 commits e branches recentes do git;
- a lista de arquivos e pastas da raiz;
- todos os arquivos de CI, inteiros;
- manifestos e task runners;
- `CODEOWNERS` e configs de bots;
- templates de PR/issue;
- arquivos de instrução de agentes;
- IDs de ticket no histórico;
- CLIs e servidores MCP disponíveis.

Depois **leia os arquivos apontados**. O coletor só acha candidatos, e a interpretação é sua.
As fontes mais confiáveis, em ordem:

1. **CI:** os comandos que o CI roda são os que valem, em qualquer linguagem.
2. **Task runners e manifestos** (Makefile, justfile, Taskfile, scripts do gerenciador de
   pacotes, arquivos de build).
3. **Histórico do git:** padrão de commit, de branch e de IDs de ticket.
4. **Configs de review/bots** e `CODEOWNERS`.
5. **Arquivos de agentes já existentes**, que podem conter decisões do time.

Heurísticas por dimensão: `references/detection.md`. Ligações conhecidas por
tracker/host/notificador: `references/bindings.md`. Leia os dois antes do passo 2. Se houver provedor de observabilidade, leia
também `watch-health/references/providers.md`.

Se `docs/agents/` já existe, você está em **modo atualização**: compare com o que está
gravado e trate só as diferenças. Contrato que existe em `templates/contracts/` e falta no projeto é
novo: copie-o e acrescente a linha dele no índice do `workflow.md`. Se o `workflow.md` traz `contract_version: 1`, faça também a
[migração](#migrar-do-contrato-1-para-o-2).

## Passo 2: montar a matriz

Para cada dimensão registre **valor, evidência e confiança** (alta / média / baixa):

| Dimensão | O que fixar |
| :--- | :--- |
| Tracker | tipo, projeto, mapeamento dos 6 estados, ligação de cada `tracker.*` |
| Repo | host, branch padrão, padrões de branch/commit, template de PR, merge, ligação de cada `host.*` |
| Review | CODEOWNERS, reviewers, bots, aprovações exigidas |
| Notificador | canal e ligação de `notify.send` (comentário no card/PR é o fallback seguro) |
| Validação | comando de cada etapa, ordem, serviços locais |
| Saúde | provedor (Datadog, New Relic, CloudWatch…), serviços, consultas, limites, SLOs, ligação de cada `health.*` |
| Labels | quais do contrato `card` já existem e quais faltam, incluindo as de estado |
| Observabilidade | logs, métricas, traces, erros e as convenções no código |
| Idioma | conversa, docs, código, commits |
| Agentes | arquivos de instrução existentes; onde as skills ficam (`skills_dir`) |

Confiança alta = evidência direta (o CI roda o comando). Média = indício (o script existe, mas
o CI não usa). Baixa = palpite. Não grave palpite como fato.

Para cada operação sem ligação automática possível, registre `manual`, com o que o humano
precisa fazer. Um tracker sem CLI nem API ainda funciona dessa forma.

## Passo 3: uma rodada de perguntas

Mostre a matriz em forma compacta (detectado + evidência) e, na mesma mensagem, as perguntas
numeradas:

- dimensões com confiança média ou baixa;
- decisões que são do time: `merge_policy`, nível de `autonomy` (proponha `standard`),
  `checkpoint_remote` (proponha `true` se os agentes rodam em CI ou nuvem), canal de notificação, `diff_budget_lines`
  (proponha 300), `protected_paths`, `reviewers`, `skills_dir` (proponha `.agents/skills`
  versionado no repo, para que qualquer agente encontre as skills);
- limites e objetivos de saúde: proponha com base em alertas, SLOs e medições que já existem; não
  invente número. Sem resposta, o indicador fica sem limite e o `watch-health` responde `UNKNOWN`;
- se pode criar as labels que faltam e testar cada ligação com uma leitura;
- se pode rodar a validação completa agora para medir a baseline (informe o tempo estimado).

Cada pergunta traz uma **resposta recomendada**, para que "ok" aceite todos os defaults. Se o
agente não tem ferramenta de perguntas, termine a resposta com a lista numerada e retome
quando o usuário responder. O que ficar sem resposta recebe o default, com `# TODO confirmar`
no arquivo e uma linha em "Pendências" no README.

## Passo 4: verificar

Antes de gravar, prove o que dá para provar barato:

- uma leitura por ligação (`tracker.read` de um card, `host.pr.search`, `health.query` de um
  indicador, só com credencial de leitura);
- execução real dos comandos de validação rápidos;
- a suíte de testes, se autorizado, para registrar `baseline.status` e as durações.

**Repo novo, com 0 testes, tem baseline verde.** Nada está quebrado, só ainda não há o que medir.
Grave `status: green` e anote em "Observações" do `validation.md` que ela está vazia. Alguns
runners saem com erro quando não acham testes (pytest sai com 5; Jest e Vitest, com 1): anote o
código, para o `run-card` não confundir isso com base vermelha (B3) no primeiro card. O comando em
si não existir é outra coisa: deixe a etapa vazia (`''`) e pergunte.

Baseline vermelha não impede o setup. Registre-a: o `run-card` vai tratá-la como B3, em vez
de "consertar" o que não é dele.

## Passo 5: gravar `docs/agents/`

Copie os templates de `templates/` e substitua cada `{{...}}` pelo valor confirmado. Remova
opções que não se aplicam e não deixe `{{` sobrando. Arquivos: `README.md`, `workflow.md`,
`tracker.md`, `repo.md`, `review.md`, `notify.md`, `validation.md`, `observability.md`, `health.md` e
a pasta `contracts/` (`operations.md`, `card.md`, `autonomy.md`, `blocks.md`, `diff-budget.md`,
`verdicts.md`, `change.md`).

- `workflow.md` e `contracts/` são o contrato entre as skills: copie-os inteiros. Valores que o time
  pediu mudam no frontmatter do `workflow.md`; regra que o time quer diferente muda no arquivo dela
  em `contracts/`, nunca no `SKILL.md`.
- Sem provedor de observabilidade, `health.md` fica com `provider: none` e as tabelas vazias.
- As tabelas "Operações" de `tracker.md`, `repo.md`, `notify.md` e `health.md` precisam ter **ligações
  reais e testadas**. As outras skills executam exatamente o que estiver lá.
- Textos para humanos vão no idioma `docs`. Chaves, IDs e marcadores ficam como estão.
- Em modo atualização, preserve o corpo editado pelo time, atualize só valores e tabelas e
  mostre o diff.

### Migrar do contrato 1 para o 2

No contrato 1, o `workflow.md` trazia todas as regras. No 2, ele tem os valores e o índice, e as
regras ficam em `contracts/`.

1. Compare o `workflow.md` do projeto, seção por seção, com os templates de `contracts/`. O que o
   time **mudou** (estado renomeado, label nova, TTL, bloqueio extra) é customização. O que só está
   diferente porque a versão evoluiu, não.
2. Copie os templates de `contracts/` e aplique cada customização no arquivo da regra
   correspondente. Na dúvida se algo é customização, preserve e pergunte.
3. Reescreva o `workflow.md` com o template novo, mantendo os valores do frontmatter antigo e
   acrescentando as chaves novas com o default. `cards_dir` e `product_dir` deixaram de existir (as
   pastas são `docs/cards` e `docs/product`): não as leve e, se o valor era outro, avise no item 4.
4. Mostre a lista "customização → onde foi parar" junto com o diff. Nada do time some em silêncio.

Estados em `.agents/state/` no formato antigo (sem `dedalo_state`) continuam legíveis: o `run-card`
os lê à mão.

## Passo 6: vincular aos agentes

1. **AGENTS.md é o canônico** (padrão aberto lido pela maioria dos agentes). Crie-o se não
   existir e grave o bloco gerenciado (substitua se já existir):

   ```markdown
   <!-- dedalo:start -->
   ## Agentes (Dédalo)
   - Configuração dos agentes: `docs/agents/README.md`. Leia antes de qualquer tarefa do ciclo
     (produto, cards, execução, review).
   - Regras de código: `instructions.md` da raiz e de cada módulo no caminho do arquivo
     alterado. A mais próxima prevalece quando declara que sobrescreve.
   - Skills do ciclo em `<skills_dir>`: setup-project, write-rules, shape-product, plan-cards,
     run-card, attack-local, watch-pr, watch-health. Se o seu agente não carrega skills sozinho, leia
     `<skills_dir>/<nome>/SKILL.md` antes de executar a tarefa correspondente.
   - Idioma: conversa <x>, docs <y>, código <z>, commits <w>.
   <!-- dedalo:end -->
   ```
   O bloco é escrito no idioma `docs`.
2. **Outros arquivos de instrução que já existem** (`CLAUDE.md`, `GEMINI.md`,
   `.github/copilot-instructions.md`, regras do Cursor/Windsurf...) recebem um bloco curto que
   aponta para o `AGENTS.md`, sem duplicar conteúdo (cópias divergem). Use o mecanismo de
   inclusão do agente quando houver (ver `references/detection.md` § Agentes). Não crie
   arquivos de agentes que o time não usa.
3. Adicione o `state_dir` do `workflow.md` (padrão `.agents/state/`) ao `.gitignore`.
4. Crie as labels faltantes, se autorizado (`host.label.create`; cores em
   `references/detection.md` § 6). Com `state_mechanism: label`, isso inclui as de estado:
   `status:backlog`, `status:ready`, `status:in-progress`, `status:in-review` e `status:parked`.
   **`done` não precisa de label:** é a issue fechada. Se o time quiser, `status:done` é opcional
   e tem cor padrão na mesma seção. Os nomes em `states` do `tracker.md` precisam bater com as
   labels criadas. Se o estado é coluna ou status nativo, não crie nenhuma `status:*`.
5. Crie `docs/product/` e, se `tracker: local`, `docs/cards/`.

Não faça commit por conta própria. Mostre os arquivos criados/alterados e sugira o commit, a
menos que o usuário peça para commitar.

## Pronto quando

- [ ] Os 9 arquivos de `docs/agents/` e os 7 de `docs/agents/contracts/` existem, sem `{{` sobrando, e o frontmatter de cada um
      é YAML válido (valores com `: `, `#`, `{` ou `[` entre aspas), para que qualquer
      parser, de qualquer agente, leia igual.
- [ ] Toda operação `tracker.*`, `host.*`, `notify.send` e, com provedor, `health.*` tem ao menos uma ligação (mesmo que
      `manual`), e as automáticas foram testadas.
- [ ] Cada etapa de `validation.md` tem comando ou `''` justificado, e a baseline foi
      registrada (ou marcada como não medida).
- [ ] O bloco `dedalo` está no `AGENTS.md`, e os demais arquivos de agente existentes
      apontam para ele.
- [ ] O relatório final lista: arquivos gravados, `TODO confirmar`, baseline e o próximo passo
      (com código existente, `write-rules` e depois `shape-product`; em projeto novo,
      `shape-product` → `plan-cards` → `write-rules`).
- [ ] Em migração do contrato 1, toda customização do time está em `contracts/` ou no frontmatter, e
      a lista foi mostrada.
