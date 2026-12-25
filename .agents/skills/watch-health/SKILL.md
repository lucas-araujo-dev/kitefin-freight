---
name: watch-health
description: 'Verifica a saúde de um serviço em produção pelos quatro sinais de ouro (errors, latency, traffic, saturation) e pelas janelas de burn de SLO, compara com a baseline ou com o período anterior a um deploy e dá um veredicto por indicador: OK, BREACH ou UNKNOWN. Só leitura: consulta Datadog, New Relic, CloudWatch ou outro provedor configurado em docs/agents/health.md, relata com evidência, avisa e propõe card [FIX]; nunca faz rollback nem mexe em infraestrutura. Use quando pedirem para ver se um serviço está saudável, acompanhar um deploy ou release, comparar antes e depois, checar SLO ou error budget ("/watch-health api", "o deploy quebrou algo?", "como está a produção?", "estamos queimando o SLO?").'
compatibility: 'Agnóstica a modelo, agente, stack e provedor de observabilidade. Requer um agente que leia arquivos e execute comandos, docs/agents/ criado pelo setup-project e uma credencial de leitura do provedor. O script auxiliar usa bash e awk; sem eles, siga as regras descritas.'
metadata:
  framework: dedalo
  version: "0.4.1"
---

# watch-health

Responde a uma pergunta: **o serviço está saudável, e como sabemos?** O erro mais caro aqui não é o
alarme falso, é o "está tudo bem" dito sem dado. Por isso existem três veredictos, e não dois:
`UNKNOWN` é uma resposta legítima e útil.

## Limite inegociável: só leitura

Consulte métricas, SLOs e deploys. Nunca faça rollback, restart, scale, mudança de flag, nem crie,
edite ou silencie alerta e SLO, mesmo que a credencial permita e o `BREACH` seja óbvio. Recomende a
ação e diga quem decide.

## Pré-requisitos

- `docs/agents/health.md`: provedor, consultas, limites, SLOs, janelas. Leia também `notify.md`,
  `repo.md` (operações `host.*`), `tracker.md` e o frontmatter de `workflow.md`.
- Contratos em `docs/agents/contracts/`: `verdicts.md` (o que é `OK`, `BREACH` e `UNKNOWN`),
  `operations.md` (como executar `health.*`, `tracker.*` e `notify.send`), `autonomy.md`
  (decisões, efeito externo não se repete) e `card.md` (só se for abrir card). Sem a pasta, use os
  de `<skills_dir>/setup-project/templates/contracts/` e sugira atualizar com o `setup-project`.
- **Sem `health.md`, ou com `provider: none`:** ofereça configurar com
  `references/providers.md` (serviço, consultas e limites são confirmados pelo time) ou rodar o
  `setup-project`. Em sessão não interativa, responda `UNKNOWN` com o que falta. Não saia
  consultando um provedor que o time não configurou.
- Credencial: só as variáveis de `secret_env`. Nunca imprima o valor, nem o coloque em arquivo,
  card ou relatório.

## Passo 1: definir a comparação

| Pedido | Janela atual | Baseline |
| :--- | :--- | :--- |
| "como está a api?" | últimos `window_minutes` | a mesma janela, `baseline_offset` atrás |
| "o deploy quebrou algo?", "acompanha o release" | do deploy + `settle_minutes` até agora | mesma duração, terminando no deploy |
| Período dado pelo usuário | o período | o equivalente anterior |

- Toda janela termina em agora − `ingest_delay_minutes`. Sem isso, o último minuto incompleto parece
  queda de tráfego.
- O momento do deploy vem de `health.deploys` ou do usuário. **Merge não é deploy.** Sem saber
  quando foi, pergunte; não interativo, use a comparação padrão e diga isso no relatório.
- Logo depois de um deploy ainda não há o que julgar: espere `settle_minutes` ou responda `UNKNOWN`.
- Em comparação de deploy, tráfego e latência mudam com a hora do dia. Se um `BREACH` só aparece
  contra o período anterior, confira também contra `baseline_offset`.
- Anote as janelas em UTC. Elas vão no relatório.

Serviço não dito: se há um só em `health.md`, é ele. Se há vários, verifique todos.

## Passo 2: coletar

Para cada indicador do serviço, execute `health.query` nas duas janelas. Leia
`references/providers.md` na primeira vez com cada provedor: unidades e dado ausente variam.

| Sinal | O que medir | Cuidado |
| :--- | :--- | :--- |
| `errors` | Taxa (%) de falhas do servidor, com o total de requisições como `samples` | Contagem absoluta sobe com o tráfego; use taxa |
| `latency` | p95 ou p99 | Média esconde a cauda. Não tire média de percentis |
| `traffic` | Requisições por minuto, mensagens por minuto | Queda é tão grave quanto pico |
| `saturation` | O recurso que acaba primeiro: CPU, memória, conexões, fila, disco | Um recurso cheio derruba o serviço com os outros folgados |
| `slo` | Taxa de erro (%) do SLI nas janelas longa e curta | As duas terminam no mesmo instante (agora − `ingest_delay_minutes`); não são períodos separados |

**Dado ausente:** registre `null`, nunca `0`. Só vale `0` quando `health.md` diz que a métrica é
esparsa (só existe quando há erro) **e** o tráfego da mesma janela veio preenchido.

Consulta que falhou (401, 403, 429, timeout, resposta parcial): tente mais uma vez se for
transitório. Continuou, é `null`, e o erro vai para o relatório. Não troque a consulta configurada por
outra "parecida" para conseguir um número. Se ela está errada, diga e proponha a correção.

## Passo 3: decidir

Escreva um indicador por linha, com os limites **copiados de `health.md`**, e rode:

```bash
bash <dir-desta-skill>/scripts/evaluate.sh <<'FIM'
errors.5xx   kind=errors   current=0.42 baseline=0.30 max=1 max_ratio=2 floor=0.1 samples=18230 min_samples=500
latency.p95  kind=latency  current=910  baseline=310  max=800 max_ratio=1.5 samples=18230 min_samples=500
traffic.rpm  kind=traffic  current=607  baseline=640  min_ratio=0.5 max_ratio=3
sat.cpu      kind=saturation current=null max=85
slo.fast     kind=slo      objective=99.9 long=1.8 short=2.1 max_burn=14.4
FIM
```

(números ilustrativos; `--help` explica as chaves). Uma linha `slo` por janela de burn.

Sem bash, aplique as mesmas regras, nesta ordem:
1. Sem valor atual, ou nenhum limite definido → `UNKNOWN`.
2. `samples` menor que `min_samples`, ou desconhecido → `UNKNOWN`, mesmo que o número assuste.
3. Limite absoluto violado → `BREACH`.
4. Limite relativo violado (atual ÷ baseline) → `BREACH`. Sem baseline → `UNKNOWN`. Abaixo de
   `floor`, o `max_ratio` não se aplica.
5. SLO: burn = taxa de erro ÷ (100 − objetivo). `BREACH` só se as **duas** janelas chegam a
   `max_burn`. A longa mostra que é relevante; a curta, que ainda está acontecendo. Uma só acima é
   `OK`, mas conte no relatório (passo 4).
6. O resto → `OK`. O agregado segue o contrato `verdicts`.

**O veredicto é o da regra.** Não rebaixe um `BREACH` porque "parece pico", nem ajuste limite na
hora. Se o limite está ruim, é uma recomendação do relatório.

## Passo 4: investigar o BREACH

**Só uma janela de burn acima do limite:** não conclua que "já passou" nem que "está começando". Divida a
janela longa em fatias: elas mostram se houve um pico e quando terminou. Se as fatias não explicam a
janela inteira, diga que a consulta precisa ser conferida.

Com `BREACH`, faça uma rodada curta de contexto, ainda só leitura:
- **Quando começou?** Refaça a consulta em fatias menores.
- **O que mudou?** `health.deploys` e os PRs mergeados perto do início (`host.pr.search`, `git log`).
- **Onde está concentrado?** Rota, versão, região ou dependência, se o provedor permite agrupar.

Isso gera **hipótese**, não causa. "Começou 4 min depois do deploy da v1.8.2" é fato; "a v1.8.2
causou" precisa de evidência própria. Vários indicadores ruins ao mesmo tempo costumam ter uma
origem só: relate como um problema.

Todos os indicadores sem dado ao mesmo tempo: `UNKNOWN` **com urgência**. Pode ser a telemetria ou
pode ser o serviço fora do ar. Diga as duas possibilidades e como tirar a dúvida (health check,
status do provedor).

## Passo 5: relatar e agir

Relatório na conversa, no idioma `docs`. Se há PR ou card relacionado, publique lá também, atualizando
o comentário que já tiver o marcador:

```markdown
<!-- dedalo:health-report -->
### Saúde — api (production): BREACH
Janela: 2026-03-10 14:00–14:30 UTC · baseline: 2026-03-03 14:00–14:30 UTC · provedor: <nome>

| Indicador | Sinal | Atual | Baseline | Veredicto | Motivo |
| :--- | :--- | :--- | :--- | :--- | :--- |
| latency.p95 (ms) | latency | 910 | 310 | BREACH | acima de 800; 2.94x a baseline (máx. 1.5x) |
| sat.cpu (%) | saturation | — | — | UNKNOWN | 403 na consulta: a chave não lê métricas de infra |

**O que se sabe:** começou às 14:08 UTC; v1.8.2 entrou às 14:04.
**Hipótese:** … (o que confirmaria: …)
**Recomendação:** … · **Quem decide:** @time
**Para resolver os UNKNOWN:** …
```

Nada de dado pessoal nem segredo: agregue, não cole linhas de log ou payload.

| Agregado | Faça |
| :--- | :--- |
| `OK` | Só o relatório. Diga a janela: "OK de 14:00 a 14:30", não "está tudo bem" |
| `BREACH` | `notify.send` (`health_breach`) e card `[FIX]` conforme `breach_cards` |
| `UNKNOWN` | Diga o que falta e como obter. `notify.send` só se **todos** os indicadores ficaram sem dado |

**Card de BREACH:** um por problema, não por indicador. Antes, procure com `tracker.search` por
`[dedalo:health service=<s>`: se há um aberto, comente nele. Com `breach_cards: propose`, mostre o
card pronto e espere o "ok" (não interativo: deixe-o no relatório, sem criar). Com `create`,
`tracker.create` com `type:fix`, em `fix_cards_state`, com o marcador
`[dedalo:health service=<s> indicator=<i>]`. Ele quase nunca cumpre o Definition of Ready ainda:
diga o que falta.

## Acompanhar por um tempo

Quando pedirem para acompanhar ("fica de olho no deploy"), repita os passos 2 e 3 a cada
`interval_minutes`, até `watch_minutes`:
- avise só quando o agregado **mudar**, não a cada leitura;
- `BREACH` de sinal instantâneo em uma leitura só: relate como "1 leitura" e confirme na seguinte
  antes de avisar. SLO já traz a confirmação na janela curta: avise na hora;
- não encerre no primeiro `OK` depois de um deploy: vá até o fim da janela;
- sem agendamento nem espera longa, faça uma leitura, diga até quando valia acompanhar e como
  retomar (pedir ao agente "watch-health <serviço> desde <horário do deploy>").

## Pronto quando

- [ ] Cada indicador configurado tem veredicto, valor, janela e motivo; nenhum foi omitido por ter
      falhado.
- [ ] Nenhum dado ausente virou `0` nem `OK`.
- [ ] Os limites usados são os de `health.md`, e o agregado é o do contrato.
- [ ] Fato, hipótese e recomendação estão separados no relatório.
- [ ] `BREACH` gerou aviso e card (criado, atualizado ou proposto), sem duplicar.
- [ ] Nada foi alterado em produção, no provedor nem nos alertas.
