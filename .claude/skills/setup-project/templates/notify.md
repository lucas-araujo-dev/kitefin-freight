---
channel: {{tracker-comment | pr-comment | chat | email | manual | none}}
target: {{canal, lista, pessoa ou papel que recebe (manual), ou —}}
secret_env: {{NOME_DA_VARIAVEL | —}}   # só o NOME da variável; o valor nunca vai para o repo
events: [parked, pr_opened, pr_merged, attack_survived, ci_broken_base, health_breach]
mention_on: [parked, attack_survived, health_breach]   # eventos que mencionam o responsável humano
---

# Notificações

## Operações

| Operação | Meio | Como |
| :--- | :--- | :--- |
| `notify.send` | {{cli/mcp/api/manual}} | {{...}} |
| `notify.send` (fallback) | cli/mcp/api | comentário no card (`tracker.comment`) ou no PR (`host.pr.comment`) |

## Canal `manual`

O agente entrega o aviso **na própria conversa**, ou no resultado que devolve ao orquestrador que
o chamou, sem webhook nem serviço externo. `target` diz quem lê (ex.: `Engenheiro`), e
`secret_env` fica `—`.

- Escreva a mensagem pronta, no formato abaixo, sem depender de alguém pedir.
- Os eventos de `mention_on` vão também para o fallback (comentário no card ou no PR): a conversa
  pode não ser lida a tempo, e o comentário fica registrado.
- Em sessão não interativa e sem orquestrador, use só o fallback. Aviso que não pôde ser entregue
  **não** é bloqueio B7: registre no resumo final e siga.

## Formato

Uma linha de título, até 3 linhas de contexto e um link (card, PR ou comentário de park), no
idioma `docs`. Exemplo: `⏸️ park B6 em #123: migração remove coluna usada pelo app mobile. Decisão: <link>`
