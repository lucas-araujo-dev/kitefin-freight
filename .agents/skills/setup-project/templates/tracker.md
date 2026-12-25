---
tracker: {{nome do tracker, ex.: github-issues | gitlab | linear | jira | trello | azure-boards | local}}
project: {{identificador do projeto/time/board, ou docs/cards quando local}}
card_id_pattern: '{{regex do ID, ex.: #\d+ ou ABC-\d+}}'
states:                     # estado do contrato → nome real no tracker
  backlog: {{...}}
  ready: {{...}}
  in_progress: {{...}}
  in_review: {{...}}
  parked: {{...}}
  done: {{...}}
state_mechanism: {{coluna | status | label | campo}}
epic_mechanism: {{epic | parent | milestone | label | none}}
---

# Tracker

{{Uma frase: onde ficam os cards.}}

## Operações

Ligações testadas no setup. Mais de uma linha para a mesma operação = alternativas em ordem
de preferência (ver `contracts/operations.md`). Prefira meios que qualquer pessoa do time
consegue usar (CLI, API) aos que existem só num agente. `{id}`, `{title}`, `{body_file}`,
`{text}`, `{state}` e `{label}` são substituídos pelo agente.

| Operação | Meio | Como |
| :--- | :--- | :--- |
| `tracker.read` (corpo + comentários) | {{cli/mcp/api/file/manual}} | {{...}} |
| `tracker.search` (texto, abertos e fechados) | | {{...}} |
| `tracker.list_ready` | | {{...}} |
| `tracker.create` | | {{...}} |
| `tracker.move` (para `{state}`) | | {{...}} |
| `tracker.comment` | | {{...}} |
| `tracker.label` (adicionar/remover) | | {{...}} |
| `tracker.assign` (a quem executa) | | {{...}} |
| `tracker.create_epic` | | {{...}} |

## Observações

{{Limitações conhecidas. Ex.: "estado é label porque o repo não usa quadro", "o board não
tem labels livres: usar as cores X/Y", "sem tracker: cards são arquivos em docs/cards/".}}
