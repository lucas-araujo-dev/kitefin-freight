# Formato de instructions.md

O formato é o mesmo para qualquer linguagem. Os caminhos e trechos de código dos exemplos
(Ruby, JS) são só ilustrações. Escreva as regras com os nomes e as ferramentas da stack real
do módulo, no idioma `docs`. IDs e chaves do frontmatter não se traduzem.

## Template

```markdown
---
scope: repo                 # ou o caminho do módulo, ex.: engines/payments
origin: code                # code: extraídas do código | greenfield: extraídas do PRD e do ADR
criticality: alta           # alta | média | baixa
criticality_reason: 'Calcula e liquida pagamentos (gateway em lib/gateway/client.rb:12)'
updated: 2026-12-21
overrides: []               # IDs da raiz que este arquivo sobrescreve
---

# Regras — <escopo>

<Uma ou duas frases: o que é este código e o que mais importa ao mexer nele.>

## Arquitetura

### R-ARQ-001 — Controllers só orquestram; regra de negócio fica em `app/services/`
- **Nível:** MUST
- **Por quê:** services são testados isoladamente; regra em controller fica sem teste unitário.
- **Verificação:** revisão — o diff de `app/controllers/**` não contém cálculo, query encadeada ou condicional de domínio.
- **Evidência:** `app/controllers/orders_controller.rb:14`, `app/services/orders/create.rb:1-40`
- **Exceções:** endpoints de health check.

## Erros

### R-ERR-001 — …

## Violações conhecidas

| Regra | Onde | Observação |
| :--- | :--- | :--- |
| R-ARQ-001 | `app/controllers/legacy/report_controller.rb:30-90` | Não corrigir fora de card próprio |
```

Arquivo sem `origin` equivale a `origin: code`.

## Variante greenfield

Para repo ou módulo ainda sem código. O corpo segue o mesmo template, com três diferenças: a
evidência aponta para seções de documentos, não existe "Violações conhecidas" e um aviso no topo
diz que a revisão está pendente.

```markdown
---
scope: repo
origin: greenfield          # sem código para medir; regras vêm do PRD e do ADR
review_after: '#2'          # card de fundação (C1); depois do merge, rode write-rules de novo
criticality: alta
criticality_reason: 'Controla vagas limitadas sob concorrência (docs/product/reservas.md#rf-2)'
updated: 2026-12-21
overrides: []
---

# Regras — repo

> **Greenfield.** Regras derivadas do PRD e do ADR 0001; ainda não há código que as comprove.
> Revisar depois do merge de #2.

## Dados

### R-DAD-001 — Escritas que dependem de leitura prévia usam `BEGIN IMMEDIATE`
- **Nível:** MUST
- **Por quê:** a última vaga nunca pode ser concedida duas vezes.
- **Verificação:** revisão — toda função que lê e depois grava abre a transação com `BEGIN IMMEDIATE`.
- **Evidência:** `docs/product/reservas.md#rf-2`, `docs/adr/0001-reservas.md § Decisão`
```

Cite a seção (`#rf-2`, `§ Decisão`), não a linha: PRD e ADR mudam de linha a cada revisão, e a
seção continua válida.

## Como escrever uma boa regra

Uma regra boa é **imperativa, única e checável**: um agente sabe se cumpriu sem precisar
interpretar intenção.

| Ruim | Por quê | Bom |
| :--- | :--- | :--- |
| "Escreva código limpo" | Não verificável | "Funções públicas de `domain/` não recebem nem retornam objetos do ORM" |
| "Tenha cuidado com erros" | Vago | "Chamadas ao gateway usam `Gateway::Client` com `timeout: 5`; nunca `Net::HTTP` direto" |
| "Use boas práticas de log" | Genérico | "Logs usam o logger do projeto; print/console direto é proibido em `src/` (verificação: `git grep -n 'console\.log' -- src/` vazio)" |
| "Valide e trate entradas e saídas" | Duas ideias, nenhuma checável | Separar em duas regras, cada uma com seu ponto de validação |

## Tipos de verificação, do mais forte ao mais fraco

1. **Comando** que falha quando a regra é violada: `git grep -n 'Net::HTTP' -- app/ lib/ ':!lib/gateway/'` → vazio.
   Prefira `git grep` ou os comandos do projeto: eles existem em qualquer máquina do time.
   "Vazio" no `git grep` vem com exit code 1. Isso é regra cumprida, não erro do comando.
2. **Teste** existente que a cobre: `spec/architecture/layers_spec.rb`.
3. **Linter/config**: `ver .rubocop.yml: Rails/SkipsModelValidations`.
4. **Revisão**: o que olhar no diff, em uma frase concreta.

Prefira 1–3 sempre que possível. São o que o `run-card` executa no auto-review.

## Prefixos de área sugeridos

`ARQ` arquitetura · `NOM` nomes/estrutura · `ERR` erros · `VAL` validação · `DAD` dados ·
`INT` integrações · `OBS` observabilidade · `SEG` segurança · `TST` testes · `PRO` proibições.
