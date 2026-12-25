---
provider: {{datadog | newrelic | cloudwatch | prometheus | outro | none}}
secret_env: [{{NOMES das variáveis de credencial de leitura, ex.: DD_SITE, DD_BEARER_TOKEN}}]   # só os nomes
window_minutes: {{30}}           # janela atual
baseline_offset: {{7d}}          # compara com a mesma janela, este tempo atrás
ingest_delay_minutes: {{3}}      # a janela termina este tempo antes de agora: dado recente chega atrasado
settle_minutes: {{10}}           # espera depois de um deploy antes de julgar
watch_minutes: {{30}}            # por quanto tempo acompanhar quando pedirem
interval_minutes: {{5}}
breach_cards: {{propose}}        # propose: mostra o card [FIX] e espera o ok | create: cria em fix_cards_state
---

# Saúde em produção

Lido pelo `watch-health`. Com `provider: none`, a skill responde `UNKNOWN` e diz o que configurar.

## Operações

Só leitura. A credencial precisa ser de leitura e vem de variável de ambiente.

| Operação | Meio | Como |
| :--- | :--- | :--- |
| `health.query` (uma consulta, uma janela → número, ou vazio) | {{cli/mcp/api/manual}} | {{...}} |
| `health.deploys` (deploys recentes: quando e qual versão) | {{cli/mcp/api/manual}} | {{...}} |

## Serviços

| Serviço | Nome no provedor | Ambiente | Responsável |
| :--- | :--- | :--- | :--- |
| {{api}} | {{...}} | {{production}} | {{@time}} |

## Indicadores

Um serviço por bloco. **Limites são decisão do time**: sem limite, o indicador dá `UNKNOWN`. As
chaves são as de `watch-health/scripts/evaluate.sh`.

### {{api}}

| Indicador | Sinal | Consulta (`{from}`, `{to}` são substituídos) | Unidade | Limites |
| :--- | :--- | :--- | :--- | :--- |
| {{errors.5xx}} | errors | {{...}} | % | {{max=1 max_ratio=2 floor=0.1 min_samples=500}} |
| {{latency.p95}} | latency | {{...}} | ms | {{max=800 max_ratio=1.5 min_samples=500}} |
| {{traffic.rpm}} | traffic | {{...}} | req/min | {{min_ratio=0.5 max_ratio=3}} |
| {{saturation.cpu}} | saturation | {{...}} | % | {{max=85}} |

## SLOs

| SLO | Objetivo | Período | Consulta da taxa de erro (%) por janela |
| :--- | :--- | :--- | :--- |
| {{checkout}} | {{99.9}} | {{30d}} | {{...}} |

Janelas de burn (para um período de 30 dias; {{confirmadas pelo time | TODO confirmar}}):

| Nome | Longa | Curta | `max_burn` | Orçamento gasto | Urgência |
| :--- | :--- | :--- | :--- | :--- | :--- |
| fast | 1h | 5min | 14.4 | 2% | agir já |
| medium | 6h | 30min | 6 | 5% | agir já |
| slow | 3d | 6h | 1 | 10% | abrir card |

## Observações

{{Ex.: "a métrica de 5xx só é emitida quando há erro: vazio com tráfego normal = 0",
"tráfego cai 90% de madrugada", "sem métrica de fila".}}
