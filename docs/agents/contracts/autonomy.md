---
framework: dedalo
contract: autonomy
version: 1
used_by: [plan-cards, run-card, attack-local, watch-pr, watch-health]
---

# Autonomia: níveis, trava, checkpoints e retomada

Até onde o agente vai sozinho, o que ele registra no caminho e como outra sessão continua de onde
ele parou. Os valores (`autonomy`, `max_cards_per_run`…) ficam no frontmatter do `workflow.md`.

## Níveis

| `autonomy` | O agente para e espera uma pessoa | Depois de um card |
| :--- | :--- | :--- |
| `supervised` | Depois do plano de testes (antes de escrever código) e antes de abrir o PR | Encerra |
| `standard` (default) | Só num bloqueio B1–B7 | Encerra com o PR aberto e o `watch-pr` encadeado |
| `continuous` | Só num bloqueio, e ele encerra o card, não a execução | Pega o próximo da fila, dentro dos [limites](#fila-e-limites) |

- O pedido do usuário pode mudar o nível só para aquela execução ("me mostra antes de abrir o PR",
  "faz os próximos 3 cards"). O pedido prevalece sobre o arquivo: a quantidade que o usuário disser vale
  no lugar de `max_cards_per_run`. Os outros limites da fila continuam.
- Em sessão não interativa, `supervised` não tem quem responda: o ponto de parada vira park **B6**,
  com o plano no estado.

**Nenhum nível autoriza:** mergear fora do `merge_policy`; mexer em `protected_paths`; ação
destrutiva ou irreversível; usar credencial de produção; promover para `ready` um card que não
cumpre o Definition of Ready; afrouxar teste, lint ou orçamento.

## Decidir sozinho, registrar ou parar

| A dúvida | Faça |
| :--- | :--- |
| Card, PRD, ADR, `instructions.md` ou código vizinho respondem | Siga a fonte |
| Ninguém responde, mas é **reversível** e **local** (nome interno, ordem dos passos, helper de teste) | Decida pelo padrão mais próximo no código e **registre a decisão** |
| Muda o que o usuário vê, um contrato, dado gravado, custo ou segurança | Pare: **B1** se falta definição no card, **B6** se é decisão de alguém |

Decisão registrada tem o que foi decidido, por quê e como desfazer. Todas aparecem no PR. Decisão
que o revisor só descobre lendo o diff é decisão escondida.

## Trava (lock)

Objetivo: dois agentes (ou um agente e uma pessoa) nunca trabalham no mesmo card.

1. **Verificar.** Se o card tem `agent:wip` e um comentário `[dedalo:lock]` sem `[dedalo:unlock]`
   depois dele, está travado:
   - `run` igual ao do estado local: a trava é **sua**, de uma sessão interrompida. Vá para
     [Retomada](#retomada).
   - Mais velha que `lock_ttl_hours`: pode assumi-la, comentando
     `[dedalo:lock] assumida trava expirada de <agente> (<data>)`.
   - Senão, é de outro: bloqueio **B7**. **Não mexa no card**: sem mover, rotular, comentar nem
     destravar, porque tudo isso atrapalha quem está trabalhando nele. Só informe e saia.
2. **Travar.** Atribuir o card (`tracker.assign`, se o tracker permite), mover para `in_progress`
   (`tracker.move`), aplicar `agent:wip` (`tracker.label`) e comentar uma linha
   (`tracker.comment`):
   `[dedalo:lock] run=<run_id> branch=<branch> at=<ISO-8601>`
3. **Confirmar.** Reler o card. Se outra trava apareceu antes da sua, a mais antiga vence: desfaça
   só o que é seu e trate como B7.
4. **Liberar.** No park (remove `agent:wip`, comenta `[dedalo:unlock] motivo=<Bn>`) ou no
   fechamento após merge.

## Checkpoint

O estado fica em `<state_dir>/<card>.md`, fora do git. Ele responde a uma pergunta: **se esta sessão
morrer agora, o que a próxima precisa saber?**

```markdown
---
dedalo_state: 1
card: '412'
run_id: 20260310T141502Z-9f2c
skill: run-card
step: '6'
status: running
branch: feat/412-cupom
base_sha: a41d09c…
head_sha: 3f9c1e7…
pr: '-'
updated_at: 2026-03-10T14:52:11Z
next: critério 2 (cupom vencido): escrever o teste vermelho
---

## Decisões
- 2026-03-10T14:31:02Z · arredondar meio para cima, como em `src/cart/tax.ts:18`; desfazer: 1 linha

## Tentativas
- 2026-03-10T14:47:40Z · [test:cupom-vencido] comparar datas em UTC

## Log
- 2026-03-10T14:52:11Z · run-card 6 · running · critério 2 (cupom vencido): escrever o teste vermelho
```

| Campo | Regra |
| :--- | :--- |
| `step` | O passo **em andamento**: é por ele que a próxima sessão recomeça |
| `status` | `running` (alguém trabalhando), `waiting` (review, CI), `parked`, `done` |
| `next` | A próxima ação concreta, em uma frase. "Continuar" não serve |
| `updated_at` | Sinal de vida. Atualize também antes de um comando demorado |

**Quando gravar:** ao entrar em cada passo da skill; depois de cada commit; depois de **todo efeito
externo** (PR criado, card movido, comentário publicado); antes de um comando longo; ao decidir
algo sozinho; a cada tentativa de correção. O limite `max_fix_attempts` conta por
falha e soma todas as sessões do card.

Com bash, use `<skills_dir>/run-card/scripts/checkpoint.sh` (`--help` lista os comandos). Sem bash,
edite o arquivo mantendo o formato.

**Checkpoint remoto.** O arquivo local some com a máquina. Se `checkpoint_remote: true` (CI,
container efêmero, agente em nuvem), faça também push da branch e
`tracker.comment` com `[dedalo:checkpoint] run=<run_id> step=<n> head=<sha> · <next>` em três
marcos: testes vermelhos commitados, implementação verde e ataque concluído. Com `false`, só a
trava, o park e o PR vão para o tracker. O estado nunca leva segredo nem dado pessoal.

## Retomada

Vale para sessão interrompida, espera longa e park. **O git, o host e o tracker dizem a verdade; o
arquivo de estado só diz onde procurar.**

1. **Localize o estado.** Arquivo local; sem ele, o último `[dedalo:park]` ou
   `[dedalo:checkpoint]` do card.
2. **Tem alguém trabalhando?** `status: running` com `updated_at` mais novo que
   `state_stale_minutes`: pode haver uma sessão viva. Em sessão interativa, pergunte; senão, saia
   como **B7**, sem mexer em nada.
3. **Confira com a realidade** antes de fazer qualquer coisa:

   | Confira | Se diverge |
   | :--- | :--- |
   | A branch existe e contém o `head_sha` | Existe só no remoto: traga. Não contém o commit: histórico reescrito, **B7**. Não existe nem no remoto: linha abaixo |
   | A branch não existe nem no remoto, depois de `git fetch` | Com `step` 2 ou 3 do `run-card`, ela ainda não tinha sido criada: siga do passo 3 se a trava é sua; sem trava nenhuma, trave antes com o mesmo `run_id`. Trava de outro, ou passo posterior: **B7** |
   | Há commits depois do `head_sha` | Leia-os. São seus se a mensagem e o conteúdo batem com o card; de outra pessoa, preserve e avise |
   | Árvore de trabalho | Mudanças coerentes com o `next`: continue delas. Que você não reconhece: não descarte, pergunte (não interativa: **B7**) |
   | Já existe PR da branch (`host.pr.search`) | Atualize o existente e grave o número. Nunca abra um segundo |
   | Estado do card e da trava | Card `done` ou PR mergeado: só falta o fechamento, no `watch-pr` |
   | A base andou | Rebase e nova baseline |

4. **Park:** confirme que o "Para destravar" foi atendido. Se não foi, informe e saia sem mudar nada.
   Se foi, trave de novo com o mesmo `run_id` e remova `agent:parked` (`tracker.label`). O PR que o park
   pôs em draft sai do draft no `watch-pr`.
5. **Continue do `step`**, mantendo `run_id`, decisões e tentativas. Não refaça o que a conferência
   mostrou pronto, nem pule o que ela não confirmou.

**Efeito externo não se repete.** Antes de criar PR, card, comentário ou label, procure o que já
existe (marcador, branch, título). A sessão pode ter morrido entre fazer e registrar.

## Fila e limites

Em `continuous`, ou quando o usuário pede vários cards:

1. Liste com `tracker.list_ready`. Escolha por prioridade, só cards com dependências `done` e sem
   trava. Dependência com PR aberto **não** está `done`.
2. Execute um card por vez, até PR aberto ou park, cada um na própria branch a partir da base. O
   `watch-pr` da fila tira **um** snapshot por PR, trata o que houver e não fica esperando.
3. Entre um card e outro: árvore limpa, volta para `default_branch`, estado do anterior em
   `waiting` ou `parked`.

Pare a fila quando o primeiro destes acontecer:

| Limite | Por quê |
| :--- | :--- |
| `max_cards_per_run` cards executados, ou a quantidade que o usuário pediu | Teto de custo e de estrago |
| `max_open_prs` PRs de agente abertos (`host.pr.search`, label `agent:pr`) | Quem revisa é o gargalo; empilhar PR só gera conflito |
| **B3** ou **B7** que não seja só daquele card (base vermelha, tracker ou host sem acesso) | O próximo vai bater no mesmo problema |
| Dois parks seguidos | O defeito provavelmente está nos cards ou na configuração |
| Não há mais card elegível | Fim normal |

O resumo final lista card por card: resultado (PR ou `Bn`), decisões tomadas sozinho, por que a
fila parou e o que precisa de uma pessoa.
