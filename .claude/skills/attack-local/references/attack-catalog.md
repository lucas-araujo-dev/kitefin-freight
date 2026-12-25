# Catálogo de ataques locais

Escolha pelo tipo de ponto da superfície. Para cada técnica: o que tentar e o oráculo típico.
Tudo roda em testes locais, com dependências externas trocadas por fakes.

## Sumário
1. Entrada e limites
2. Injeção
3. Autenticação e autorização
4. Lógica de negócio
5. Concorrência e idempotência
6. Dependências e falhas parciais
7. Dados e privacidade
8. Recursos e negação de serviço local
9. Ferramentas por stack
10. Comportamentos HTTP aceitos por padrão
11. Validar o próprio harness

## 1. Entrada e limites

| Técnica | Tentar | Oráculo típico |
| :--- | :--- | :--- |
| Valores de fronteira | 0, -1, máximo, máximo+1, `MAX_INT`, float com muitas casas | Validação rejeita com erro de domínio, sem crash |
| Inteiros grandes | `2^53 - 1`, `2^53`, `2^53 + 1`, `2^63 - 1`, `2^63` (ver abaixo) | Devolvido exato, ou rejeitado; nunca arredondado |
| Ausência | campo faltando, `null`, string vazia, array vazio | Erro de validação claro, ou default documentado |
| Tipo errado | string em número, objeto em lista, booleano como string | Rejeição, sem coerção silenciosa |
| Tamanho | payload enorme, string de 1 MB, lista com 100 mil itens | Limite aplicado (413/422), memória estável |
| Unicode | emoji, RTL, combinantes, homóglifos | Armazenado e devolvido intacto, ou rejeitado; sem quebrar comparações |
| Invisíveis | texto só com caracteres invisíveis, ou com um no meio (ver abaixo) | Campo obrigatório não aceita texto que parece vazio; duas chaves visualmente iguais não viram registros distintos sem querer |
| Formatos | datas inválidas (`2026-02-30`), fusos, e-mail/CPF malformados | Rejeição com mensagem de domínio |
| Property-based | gerar entradas aleatórias válidas e inválidas | Invariantes valem para todas (ex.: total ≥ 0, ida e volta da serialização idêntica) |

### Inteiros além de `2^53`

Em JavaScript, e em todo consumidor que lê número JSON como double, inteiros acima de
`Number.MAX_SAFE_INTEGER` (`2^53 - 1` = `9007199254740991`) perdem precisão sem erro nenhum. O
banco costuma guardar 64 bits, então o valor está certo no disco e errado na resposta.

- Teste a entrada **e os acumulados**: duas parcelas válidas cuja soma passa de `2^53`.
- **Inspecione o corpo HTTP bruto.** `JSON.parse` arredonda também do lado do teste: com
  `9007199254740993` na resposta, ele entrega `9007199254740992`, e o ataque pode dar `KILLED`
  por engano. Leia a resposta como texto, extraia o número com regex e compare com `BigInt`.
- Envie o número como texto literal no corpo. `JSON.stringify` arredonda antes de enviar.
- Procure no diff: `Number(<bigint>)`, `parseInt`, `Number.isInteger` onde deveria ser
  `Number.isSafeInteger`, `SUM()` no banco lido como número.

**Arredondamento silencioso é `SURVIVED`**, não `INCONCLUSIVE`, quando não há limite documentado.
O oráculo é implícito: valor aceito com sucesso precisa voltar igual. Rejeitar com erro claro é
`KILLED`.

### Caracteres invisíveis

| Código | Nome | `trim()` do JavaScript remove? |
| :--- | :--- | :--- |
| `\u200b` `\u200c` `\u200d` | zero-width space / non-joiner / joiner | não |
| `\u2060` | word joiner | não |
| `\u00ad` | hífen opcional (soft hyphen) | não |
| `\u2800` | braille em branco | não |
| `\u0000` | nulo (trunca texto em algumas bibliotecas e bancos) | não |
| `\ufeff` | BOM | sim |
| `\u00a0` | espaço não separável | sim |
| `\u3000` | espaço ideográfico | sim |

O `trim()` de outras linguagens cobre outro conjunto; confira o da stack. `\u200d` e `\u200c`
são legítimos **dentro** de texto (emojis compostos, persa, línguas índicas), então o oráculo é
"não aceitar o que só tem invisíveis", não "proibir o caractere".

**Em headers**, clientes HTTP de alto nível barram o ataque antes de ele sair: o `fetch` do
Node.js lança `TypeError` para caractere acima de `U+00FF`. Isso testa o cliente, não o servidor.
Escreva os bytes num socket bruto (`node:net` ou equivalente):

```js
import net from 'node:net';
const c = net.connect(port, '127.0.0.1', () => {
  c.write(Buffer.from('GET /orders HTTP/1.1\r\nHost: x\r\nIdempotency-Key: a\u200b\r\nConnection: close\r\n\r\n', 'utf8'));
});
c.on('data', (d) => process.stdout.write(d));
```

## 2. Injeção

| Técnica | Tentar | Oráculo |
| :--- | :--- | :--- |
| SQL/NoSQL | `' OR 1=1 --`, `{"$gt": ""}` em filtros | Query parametrizada; resultado não muda |
| Comando | `; ls`, `$(id)` em argumento que vai para shell | Sem execução; argumento tratado como dado |
| Path traversal | `../../etc/passwd`, caminhos absolutos, `%2e%2e/` | Acesso restrito ao diretório permitido |
| Template/HTML | `{{7*7}}`, `<script>`, atributos `on*` | Escapado na saída |
| Header/log | `\r\n` em valores que vão para headers ou logs | Removido ou escapado; sem linha forjada |
| Desserialização | objetos com tipos inesperados, YAML/pickle não seguro | Só tipos permitidos |

## 3. Autenticação e autorização

| Técnica | Tentar | Oráculo |
| :--- | :--- | :--- |
| Sem credencial | chamar o endpoint sem token/sessão | 401 |
| IDOR | usuário A acessa/edita recurso de B trocando o ID | 403/404, sem vazar existência se a regra pedir |
| Isolamento de tenant | ler ou escrever dados de outro tenant | Bloqueado em toda query nova do diff |
| Escalada | papel comum chama ação de admin | 403 |
| Mass assignment | enviar `role`, `owner_id`, `price`, `status` no body | Campos ignorados ou rejeitados |
| Token | expirado, assinatura inválida, `alg: none`, escopo errado | Rejeitado |

## 4. Lógica de negócio

| Técnica | Tentar | Oráculo |
| :--- | :--- | :--- |
| Valores negativos | quantidade, preço ou desconto negativos | Rejeitados |
| Arredondamento | somas de muitos centavos, divisão em parcelas | Soma das partes = total; regra de arredondamento do domínio |
| Overflow | quantidades grandes × preço | Sem overflow; tipo decimal ou inteiro de centavos |
| Máquina de estados | pular estado (pago → enviado sem aprovado), voltar estado, repetir transição | Transição inválida rejeitada |
| Reuso | cupom/token de uso único usado 2 vezes | Segunda vez rejeitada |
| Expiração (TTL) | `expires_at - 1ms`, `expires_at == now`, `expires_at + 1ms` (ver abaixo) | Muda de estado exatamente no instante que a regra define |
| Ordem | eventos fora de ordem, chegada duplicada | Resultado final igual ao da ordem correta |

### Fronteiras de tempo sem `sleep`

Use o **relógio injetável do projeto** (parâmetro `now`, `clock`, fake timers do runner) e
posicione o instante exato. `sleep` deixa o teste lento e nunca acerta o milissegundo da
fronteira.

- `now = expires_at - 1ms`: ainda válido.
- `now = expires_at`: é aqui que `<` e `<=` divergem. O oráculo vem do PRD ou do card. Se eles
  não dizem, o ataque é `INCONCLUSIVE`, com a pergunta registrada. Mas se dois pontos do código
  discordam no mesmo instante (a listagem mostra ativo, a confirmação diz expirado), é
  `SURVIVED`.
- Confira também quem lê o relógio do banco (`CURRENT_TIMESTAMP`, `now()`): ele ignora o
  relógio injetado.

Sem relógio injetável, mova os dados em vez do tempo (grave `expires_at` no passado, no banco de
teste) e sugira o relógio como melhoria.

## 5. Concorrência e idempotência

| Técnica | Tentar | Oráculo |
| :--- | :--- | :--- |
| Duplo envio | N requisições idênticas em paralelo (Promise.all, threads, goroutines) | Efeito aplicado uma vez |
| Check-then-act | dois fluxos verificam saldo/estoque e escrevem juntos | Invariante mantida (saldo ≥ 0, estoque ≥ 0) |
| Idempotency key | mesma chave com payloads diferentes; mesma chave em paralelo | Mesma resposta; sem efeito duplo; conflito detectado |
| Retry | repetir a operação após timeout simulado no meio | Sem duplicação |
| Deadlock | duas transações que travam recursos em ordem inversa | Termina, com retry ou erro claro |
| Multi-processo | 2 a 4 processos reais no mesmo banco (ver abaixo) | Sem erro de trava exposto ao cliente; invariante mantida |

Para reproduzir de forma determinística, use barreiras, hooks de teste ou fake clock. Rode
3 vezes.

### Multi-processo real

`Promise.all` num processo só não prova concorrência quando o acesso ao banco é síncrono ou passa
por uma única conexão: as operações entram em fila e a corrida nunca acontece. Suba **2 a 4
processos** do servidor (ou workers) sobre o **mesmo banco em arquivo** e dispare contra todos ao
mesmo tempo.

Com SQLite:
- Use arquivo em diretório temporário. `:memory:` é privado de cada conexão e esconde o problema.
- `database is locked` (`SQLITE_BUSY`) que chega ao cliente como 500 é `SURVIVED`. A causa
  costuma ser `busy_timeout` em 0 e é estrutural: rode na base antes de atribuir à mudança.
- Transação que lê e depois grava (`BEGIN` comum) pode falhar na hora ao subir para escrita,
  mesmo com `busy_timeout`. O ataque é ler nos dois processos antes de gravar em qualquer um. A
  defesa usual é `BEGIN IMMEDIATE`.
- Teste também o arranque: dois processos criando o schema ao mesmo tempo num arquivo novo.

No fim, confira a invariante lendo o banco, não só os status HTTP.

## 6. Dependências e falhas parciais

Com fakes ou stubs da dependência:

| Técnica | Tentar | Oráculo |
| :--- | :--- | :--- |
| Timeout | dependência não responde | Timeout configurado; erro tratado; sem thread presa |
| 5xx / erro | dependência falha | Retry com limite, ou erro propagado de forma clara |
| Resposta malformada | JSON inválido, campos faltando, tipos trocados | Tratada, sem crash nem dado corrompido |
| Falha no meio | dependência falha depois de uma escrita local | Compensação/rollback; estado consistente |
| Lentidão | resposta lenta sob carga local | Sem esgotar o pool; circuit breaker, se o projeto usa |

## 7. Dados e privacidade

| Técnica | Tentar | Oráculo |
| :--- | :--- | :--- |
| Dados em log | provocar erro com dados pessoais na entrada | Logs sem CPF, e-mail, token, cartão |
| Erro verboso | provocar exceção | Cliente não vê stack trace, SQL ou caminho interno |
| Exposição na resposta | serializar a entidade | Só os campos permitidos (sem hash de senha, campos internos) |
| Enumeração | mensagens diferentes para "usuário não existe" e "senha errada" | Mensagem uniforme, se a regra pedir |

## 8. Recursos e negação de serviço local

| Técnica | Tentar | Oráculo |
| :--- | :--- | :--- |
| ReDoS | entrada que explora backtracking em regex nova | Tempo limitado |
| Paginação | `limit=1000000`, `page=-1` | Limite máximo aplicado |
| Recursão / profundidade | JSON muito aninhado, árvore profunda | Limite aplicado |
| N+1 | listar com muitos itens | Número de queries constante (contar no teste) |

## 9. Ferramentas por stack

As técnicas acima valem para qualquer linguagem. A tabela é só uma referência rápida de
exemplos. Para uma stack que não está aqui, procure o equivalente no ecossistema dela
(gerador de entradas, primitiva de concorrência, cliente HTTP de teste) e prefira o que o
projeto já tem.

| Stack (exemplos) | Property-based | Concorrência | HTTP local |
| :--- | :--- | :--- | :--- |
| JS/TS | fast-check | `Promise.all` | supertest |
| Python | hypothesis | `asyncio.gather`, `ThreadPoolExecutor` | httpx/TestClient |
| Ruby | rantly, prop_check | threads + `Concurrent::CountDownLatch` | rack-test, request specs |
| Go | `testing/quick`, rapid, fuzzing nativo (`go test -fuzz`) | goroutines + `sync.WaitGroup`, `-race` | `httptest` |
| Java/Kotlin | jqwik | `ExecutorService`, `CountDownLatch` | MockMvc, WebTestClient |
| Rust | proptest, cargo-fuzz | threads, loom | axum/actix test utils |

Só use bibliotecas que o projeto já tem. Dependência nova, mesmo dev-only, é decisão humana (**B6**,
contrato `operations`): sem ela, escreva o ataque com o que o runner oferece.

## 10. Comportamentos HTTP aceitos por padrão

Estes comportamentos vêm da especificação ou do parser HTTP da plataforma. São o oráculo padrão
quando o projeto não diz nada: classifique como `KILLED`, com a evidência "aceito por padrão
(catálogo § 10)", em vez de abrir um `INCONCLUSIVE` por PR. **Uma regra do PRD, do card, do
`instructions.md` ou do contrato da API sempre prevalece.**

| Comportamento | Por que é aceito | Vira `SURVIVED` se |
| :--- | :--- | :--- |
| `/orders/%31` equivale a `/orders/1` | Percent-encoding de caractere não reservado é a mesma URI (RFC 3986 § 6.2.2.2) | A autorização, o cache ou o rate limit olha a forma codificada e a rota olha a decodificada |
| `%2F` num segmento é tratado como dado ou recusado com 400/404 | `/` codificada não é separador de caminho | Dá acesso a outra rota, recurso ou diretório |
| `HEAD` responde como o `GET`, sem corpo | Exigido pela RFC 9110 § 9.3.2 | Executa efeito colateral, ou responde sem a autorização que o `GET` exige |
| 400 nativo para requisição malformada, sem o formato de erro da API | O parser recusa antes de a aplicação rodar | O processo cai, ou a conexão fica presa |
| 431 nativo para headers grandes demais | Limite do parser | Idem |
| 404 ou 405 para método não suportado numa rota existente | As duas respostas são comuns | A operação é executada |
| Barra final (`/orders/`) igual a `/orders` ou 404 | Convenção de cada framework | A autorização muda entre as duas formas |

A tabela não cobre 500, crash, vazamento de dado nem efeito duplicado: esses são sempre avaliados
pelo oráculo normal.

## 11. Validar o próprio harness

Um harness quebrado produz `KILLED` falso (a requisição nem chegou à rota) e `SURVIVED` falso (o
teste leu errado). Antes de classificar qualquer ataque:

1. **Caso sabidamente válido:** a mesma função de envio, com entrada correta, precisa dar o
   sucesso esperado (ex.: 201 com o corpo certo). Se der 404 ou 400, o problema é o harness.
2. **Caso sabidamente inválido** que a suíte já cobre: precisa ser rejeitado.
3. **Troque uma coisa por vez** entre o caso válido e o ataque. A rejeição tem que vir do campo
   atacado, não de outro que ficou faltando: confira a mensagem de erro, não só o status.
4. Em concorrência, prove que houve sobreposição (barreira ou timestamps), senão o resultado é o
   de um teste sequencial.

Registre no relatório o caso válido usado.
