# Corpo do PR

## Sumário
1. Qual template usar
2. Modelo padrão
3. Como preencher
4. Onde ficam as evidências
5. Erros comuns

## 1. Qual template usar

Nesta ordem:
1. o de `pr_template` em `docs/agents/repo.md` (arquivo do repo ou padrão da organização);
2. sem ele (`none`), o modelo padrão da seção 2.

**O template do time é seguido como está:** mesmas seções, títulos, ordem e checkboxes. Não
acrescente, remova, renomeie nem reordene. Se ele só tem uma "Descrição" aberta, organize o texto
dentro dela com os quatro blocos da seção 3. Se `pr_template` aponta para um arquivo que não dá
para ler, não improvise outro: avise e peça para corrigir a configuração (em sessão não
interativa, **B7**).

Os títulos do modelo padrão seguem o idioma `docs`.

## 2. Modelo padrão

```markdown
## Descrição

### O que mudou
<!-- Mudanças observáveis (comportamento, tela, endpoint, comando, job, evento), com o caminho no repo -->

### Por que mudou
<!-- O problema ou a necessidade. Bug: sintoma + causa raiz. Feature: requisito do card/PRD -->

### Como testar
<!-- Uso real do produto, não a suíte: perfil, ponto de entrada, passos e dados de entrada -->

1.

**Esperado:**

### O que pode quebrar
<!-- Fluxos afetados, outros usos do código alterado, dados e jobs já existentes, configuração. O que acompanhar após o deploy e como reverter -->

## Card
<!-- Link real do card e do PRD -->

## Tipo de mudança
- [ ] Nova funcionalidade
- [ ] Correção de bug
- [ ] Refatoração
- [ ] Manutenção / dependências

## Evidências
- **Teste antes e depois:** <!-- comando + trecho da falha (passo 5) e do verde (passo 7) -->
- **Testes corrigidos no caminho:** <!-- qual, por quê e a fonte do valor certo; ou "nenhum" -->
- **Tamanho:** <!-- produção, testes e regressões isentas; justificativa se houve estouro -->
- **Decisões tomadas sozinho:** <!-- o quê, por quê e como desfazer; ou "nenhuma" -->
- **Atalhos:** <!-- cada `shortcut:` novo: arquivo, limite e quando rever; ou "nenhum" -->
- **Não verificado:** <!-- o que o card ou este PR dá como certo e você não conferiu; ou "nada" -->
- **Ataque local:** <!-- "não aplicável (criticidade baixa)"; ou "ver abaixo", com o relatório do attack-local (marcador e head_sha) logo após esta lista -->

## Fora de escopo
<!-- O que ficou de fora e cards sugeridos, ou "Nada" -->

## Checklist
- [ ] Testes escritos e passando
- [ ] Sem código de depuração
- [ ] Migrações reversíveis (se aplicável)
```

## 3. Como preencher

Escreva para quem revisa e para quem vai validar, a partir do diff e do código alterado, não só
das mensagens de commit. Troque todos os comentários `<!-- ... -->` por conteúdo, menos os
marcadores `<!-- dedalo:... -->`.

| Bloco | Como preencher |
| :--- | :--- |
| **O que mudou** | Itens com a mudança observável e o caminho no repo. "Refatorei X" sozinho não serve: diga o que muda para quem usa ou, se nada muda, diga isso. Depende de outro PR ou de uma versão ainda não publicada? Avise aqui |
| **Por que mudou** | 2–4 frases com a motivação, não a mudança repetida. Bug: o que se via e a causa raiz. Feature: a necessidade, citando o RF |
| **Como testar** | Passos numerados que outra pessoa consegue seguir **no produto rodando**, local ou em ambiente de teste: quem é o usuário, por onde entra (tela, rota, comando), o que informa. Depois, **Esperado:** com o resultado visível. Bug: reproduza o cenário original. Biblioteca ou serviço sem interface: teste por quem o consome. Inclua o caminho de erro quando importa. O comando da suíte vai em Evidências, não aqui |
| **O que pode quebrar** | Risco real, tirado do diff: **busque quem mais usa o código alterado** (`git grep`), dados gravados no formato antigo, jobs já enfileirados, configuração nova. Diga o que observar após o deploy e como reverter. Se o escopo é isolado, explique por quê em uma linha; nunca deixe vazio nem só "nada" |
| **Card** | O link que o tracker devolve (`tracker.read`). Não monte a URL a partir do ID: em alguns trackers ela é opaca |
| **Tipo de mudança** | Marque pelo tipo do card e pelos commits |
| **Checklist** | Deixe desmarcado: é a confirmação de quem assume o PR. O que você verificou está em Evidências |

**Separe o que você conferiu do que só leu no card.** Afirmação sobre outro repositório, serviço externo,
dado de produção ou ambiente que você não abriu vai em "Não verificado", mesmo que o card a dê como certa.
Diga o que confirmar e onde.

**Não invente.** Passo, conta de teste ou link que você não conhece vira
`<!-- TODO: confirmar <o quê> -->`, e a pendência aparece no seu resumo final.

Descrição preenchida (exemplo ilustrativo):

```markdown
### O que mudou
- `POST /orders` recusa cupom vencido com 422 `coupon_expired` (`src/orders/create.ts`)

### Por que mudou
Clientes fechavam pedidos com cupom vencido porque a validade só era conferida na tela do
carrinho (RF-3). A API aceitava qualquer cupom existente.

### Como testar
1. Entre como cliente comum e adicione um item ao carrinho.
2. Aplique o cupom `PROMO10`, com validade de ontem, e finalize.

**Esperado:** mensagem "Cupom vencido", e nenhum pedido novo em "Meus pedidos".

### O que pode quebrar
- O app antigo não conhece o código `coupon_expired` e mostra o erro genérico.
- `applyCoupon` também é usado na renovação de assinatura (`src/billing/renew.ts`): acompanhar
  erros 422 nesse fluxo após o deploy. Para reverter, basta desfazer o PR; não há migração.
```

## 4. Onde ficam as evidências

As outras skills e os revisores contam com elas, seja qual for o template: teste antes e depois,
testes corrigidos entre o vermelho e o verde (passo 5), tamanho, decisões tomadas sozinho, atalhos, o que
não foi verificado e ataque local.

- **O template tem uma seção que serve:** use-a.
- **Não tem:** não crie seção. Depois de abrir o PR, publique com `host.pr.comment` um comentário
  que começa com `<!-- dedalo:evidence -->`. Se já existir um, edite-o.
- O relatório de ataque, nesse caso, vai em **comentário próprio**, com o marcador dele, porque o
  `attack-local` o atualiza a cada revalidação.

## 5. Erros comuns

| Erro | Correção |
| :--- | :--- |
| "Como testar" com o comando da suíte | Passos no produto rodando + resultado esperado |
| "Por que mudou" repete "O que mudou" | Diga o problema ou a necessidade |
| "O que pode quebrar" vazio ou "nada" | Busque quem usa o código; aponte o risco ou justifique o isolamento |
| Link de card montado a partir do ID | Use o link do tracker, ou TODO |
| Título genérico ("Ajustes no serviço") | Diga o que mudou ("Recusa cupom vencido na criação do pedido") |
| Seção extra no template do time | Evidência sem lugar vai em comentário |
