# Provedores de observabilidade

Pontos de partida para `health.query`, `health.deploys` e as consultas de `docs/agents/health.md`.
**Rode cada consulta uma vez antes de gravar** e confira o número com o painel que o time já usa: é
assim que se descobre unidade trocada, serviço com outro nome ou métrica que não existe. Provedor
que não está aqui também serve.

## Sumário
1. O que toda ligação precisa cumprir
2. Datadog
3. New Relic
4. CloudWatch
5. Prometheus e outros
6. Janelas de burn
7. Como escolher limites

## 1. O que toda ligação precisa cumprir

- **Credencial só de leitura**, por variável de ambiente. Registre o nome, nunca o valor. Se só
  existe uma chave de administração, peça outra.
- **Distinguir "zero" de "sem dado".** Descubra o que o provedor devolve em cada caso e anote em
  "Observações".
- **Janela explícita** (`from`/`to` em UTC), igual em todos os indicadores.
- **Unidade anotada.** Vários provedores devolvem latência em segundos; os limites podem estar em ms.
- **Custo.** Consulta por API pode ser cobrada ou ter limite de taxa. Prefira métricas agregadas a
  varrer logs, e agrupe consultas quando a API permite.

## 2. Datadog

Meio `api`. O host é `api.<site>` (`DD_SITE`: `datadoghq.com`, `us3.datadoghq.com`,
`datadoghq.eu`…).

```bash
curl -sS -G "https://api.${DD_SITE}/api/v1/query" \
  -H "Accept: application/json" -H "Authorization: Bearer ${DD_BEARER_TOKEN}" \
  --data-urlencode "from={from}" --data-urlencode "to={to}" --data-urlencode "query=<consulta>"
```

- `from` e `to` em **segundos**; os pontos da resposta vêm em **milissegundos**. Permissão
  `timeseries_query`. Organizações com o par API key + application key usam os cabeçalhos
  correspondentes: confira na documentação da sua conta.
- `POST /api/v2/query/scalar` devolve um número por consulta, com `from`/`to` em milissegundos.

| Sinal | Consulta (troque `<span>`, ex.: `http.request`) |
| :--- | :--- |
| errors (%) | `100 * sum:trace.<span>.errors{service:X,env:production}.as_count() / sum:trace.<span>.hits{service:X,env:production}.as_count()` |
| latency | `p95:trace.<span>{service:X,env:production}` (métrica de distribuição) |
| traffic | `sum:trace.<span>.hits{service:X,env:production}.as_count()` ÷ minutos da janela |
| saturation | métrica de infra ou de runtime do serviço (CPU, memória, conexões, fila) |

- `trace.<span>.duration` é legada e **não aceita percentil**. Use a distribuição `trace.<span>` e
  confira a unidade nos metadados da métrica.
- `series` vazio é "sem dado". `default_zero()` esconde isso: não o use em consulta de saúde.
- A consulta devolve uma série. Para a taxa da janela inteira, some erros e hits e divida; não tire
  média das taxas por ponto.
- **SLO:** `GET /api/v1/slo/{slo_id}/history?from_ts=…&to_ts=…` (segundos, permissão `slos_read`), uma
  chamada por janela. A taxa de erro é 100 − SLI.

## 3. New Relic

Meio `cli` (`newrelic`, com `NEW_RELIC_API_KEY`, `NEW_RELIC_ACCOUNT_ID` e `NEW_RELIC_REGION`) ou `api`
(NerdGraph):

```bash
curl -sS https://api.newrelic.com/graphql \
  -H 'Content-Type: application/json' -H "API-Key: ${NEW_RELIC_API_KEY}" \
  --data '{"query":"{ actor { account(id: <ID>) { nrql(query: \"<NRQL>\") { results } } } }"}'
```

Na UE o host é `api.eu.newrelic.com`. Pela CLI: `newrelic nrql query --accountId <ID> --query '<NRQL>'`.

| Sinal | NRQL |
| :--- | :--- |
| errors (%) | `SELECT percentage(count(*), WHERE error IS TRUE), count(*) FROM Transaction WHERE appName = 'X' SINCE {from} UNTIL {to}` |
| latency | `SELECT percentile(duration, 95) FROM Transaction WHERE appName = 'X' SINCE {from} UNTIL {to}` |
| traffic | `SELECT rate(count(*), 1 minute) FROM Transaction WHERE appName = 'X' SINCE {from} UNTIL {to}` |
| saturation | `SELECT average(cpuPercent) FROM SystemSample WHERE … SINCE {from} UNTIL {to}` (agente de infra) |
| slo | `SELECT count(newrelic.sli.bad) / count(newrelic.sli.valid) * 100 FROM Metric WHERE sli.id = '<ID>' SINCE {from} UNTIL {to}` |

- `duration` de `Transaction` costuma vir em **segundos**. Confirme com uma consulta conhecida antes
  de escrever limite em ms.
- `{from}` e `{to}`: epoch em milissegundos, ou `'AAAA-MM-DD HH:MM:SS'` (UTC, salvo `WITH TIMEZONE`).
- `percentage()` devolve 0–100. `COMPARE WITH 1 week ago` traz as duas janelas numa consulta só.
- Com zero transações, a porcentagem vem nula: é "sem dado". O `count(*)` na mesma consulta diz qual
  é o caso.
- O `error` do agente pode incluir ou não 4xx e erros esperados, conforme a configuração.

## 4. CloudWatch

Meio `cli` (`aws`), com perfil só de leitura. `get-metric-data` aceita várias métricas e expressões
numa chamada:

```bash
aws cloudwatch get-metric-data --start-time {from} --end-time {to} --metric-data-queries '[
  {"Id":"req","MetricStat":{"Metric":{"Namespace":"AWS/ApplicationELB","MetricName":"RequestCount",
    "Dimensions":[{"Name":"LoadBalancer","Value":"app/<nome>/<id>"}]},"Period":1800,"Stat":"Sum"}},
  {"Id":"err","MetricStat":{"Metric":{"Namespace":"AWS/ApplicationELB","MetricName":"HTTPCode_Target_5XX_Count",
    "Dimensions":[{"Name":"LoadBalancer","Value":"app/<nome>/<id>"}]},"Period":1800,"Stat":"Sum"}},
  {"Id":"p95","MetricStat":{"Metric":{"Namespace":"AWS/ApplicationELB","MetricName":"TargetResponseTime",
    "Dimensions":[{"Name":"LoadBalancer","Value":"app/<nome>/<id>"}]},"Period":1800,"Stat":"p95"}}]'
```

`Period` igual à janela (múltiplo de 60) devolve um ponto só e evita tirar média de percentis. Alinhe
`{from}` a um múltiplo do período.

| Sinal | Métricas comuns |
| :--- | :--- |
| errors | ALB: `HTTPCode_Target_5XX_Count` + `HTTPCode_ELB_5XX_Count` sobre `RequestCount`. Lambda: `Errors` sobre `Invocations` |
| latency | ALB: `TargetResponseTime` (**segundos**), `Stat: p95`. Lambda: `Duration` (ms) |
| traffic | `RequestCount`, `Invocations` (`Sum` ÷ minutos) |
| saturation | ECS e RDS: `CPUUtilization`. SQS: `ApproximateAgeOfOldestMessage`. Lambda: `Throttles` |

- **Métrica esparsa.** `HTTPCode_ELB_5XX_Count` só é publicada quando há valor diferente de zero, e as
  do ALB só enquanto passa requisição. `Values` vazio em erros **com** `RequestCount` preenchido = 0.
  Com `RequestCount` também vazio = sem dado. `FILL(m, 0)` apaga essa diferença: não use.
- `StatusCode` na resposta: `Complete` serve; `PartialData` pede a próxima página (`NextToken`);
  `InternalError` pede nova tentativa; `Forbidden` é `null`, com o motivo no relatório.
- **SLO** (Application Signals): `aws application-signals batch-get-service-level-objective-budget-report`
  diz quanto resta do orçamento (`OK`, `WARNING`, `BREACHED`, `INSUFFICIENT_DATA`), mas **não** o burn
  por janela. Para o burn, consulte a taxa de erro do SLI em cada janela com `get-metric-data`.

## 5. Prometheus e outros

API HTTP `/api/v1/query` com PromQL. Erros: `100 * sum(rate(http_requests_total{job="X",code=~"5.."}[30m])) /
sum(rate(http_requests_total{job="X"}[30m]))`. Latência:
`histogram_quantile(0.95, sum by (le) (rate(<metrica>_bucket{job="X"}[30m])))`. Resultado vazio pode ser
série que nunca existiu (nenhum 5xx até hoje) ou alvo fora do ar: confira o tráfego e `up{job="X"}`.

Sem API utilizável: `manual`. O agente lista as consultas e as janelas, uma pessoa cola os números, e a
decisão segue igual pelo `evaluate.sh`.

## 6. Janelas de burn

`burn = taxa de erro ÷ (100 − objetivo)`. Burn 1 gasta o orçamento exatamente no fim do período. Os
valores do template são os do SRE Workbook do Google para um período de 30 dias. A janela curta é 1/12
da longa.

Para outro período: `max_burn = fração do orçamento × período em horas ÷ janela longa em horas`. Ex.:
2% em 1 h, com período de 28 dias, dá 0,02 × 672 ÷ 1 = 13,44.

Objetivo baixo limita o burn possível: o máximo é 100 ÷ (100 − objetivo). Com 95%, é 20; com 90%, é 10,
e um `max_burn` de 14.4 nunca dispararia. Serviço de pouco tráfego: use `min_samples`, porque um erro só
já estoura a janela curta.

## 7. Como escolher limites

O limite é decisão do time. Ofereça um ponto de partida com evidência e peça o "ok":
- meça o indicador nos últimos 14 dias e proponha algo acima do pior dia **normal**;
- use alertas, SLOs e RNFs que já existem antes de inventar outro número;
- combine absoluto e relativo: o absoluto pega o inaceitável; o relativo pega a regressão que ainda
  cabe no limite;
- `min_samples` evita julgar madrugada e serviço de baixo volume;
- comece com poucos indicadores. Os quatro sinais de um serviço crítico valem mais que quarenta
  indicadores que ninguém lê.
