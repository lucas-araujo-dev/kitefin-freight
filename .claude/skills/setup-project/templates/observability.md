---
logs: {{biblioteca/formato de logs, ou none}}
metrics: {{sistema de métricas, ou none}}
traces: {{sistema de tracing, ou none}}
errors: {{rastreador de erros, ou none}}
dashboards: {{onde ficam os painéis, ou none}}
---

# Observabilidade

Instrumentação faz parte da mudança, não é etapa posterior. Ao implementar um fluxo novo ou
alterar um existente, os agentes seguem as convenções abaixo. Como os sinais são lidos em produção
(consultas, limites, SLOs) está em `health.md`.

## Convenções

{{Detectadas no código, com âncoras file:line. Ex.:
- Logger do projeto: `<caminho>:<linha>`. Sempre o wrapper, nunca print/console direto.
- Campos obrigatórios nos logs: `trace_id`, `event`, …
- Métricas de negócio: `<caminho>:<linha>`, com padrão de nome `<dominio>_<evento>_total`.
- Spans em chamadas externas: `<caminho>:<linha>`.}}

## O que instrumentar numa mudança

- Novo ponto de entrada (endpoint, job, consumer, comando): log de entrada e saída com
  resultado, métrica de contagem e de erro, span se chama dependência externa.
- Novo caminho de erro: log em nível de erro com contexto suficiente para agir, sem dados
  pessoais ou segredos.
- Regra de negócio com impacto em KPI do PRD: métrica que permita medir o KPI.

## Proibido em logs

Senhas, tokens, documentos pessoais, dados de cartão, e-mails completos e qualquer dado
marcado como sensível nas regras do módulo.
