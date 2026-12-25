---
framework: dedalo
contract: blocks
version: 1
used_by: [run-card, attack-local, watch-pr]
---

# Bloqueios e park

Park é um modo de **sucesso**: parar limpo, com estado salvo, é melhor do que forçar uma
mudança duvidosa. Os sete bloqueios:

| Código | Bloqueio | Gatilho típico |
| :--- | :--- | :--- |
| **B1** | Card não pronto | Critério ausente/contraditório, âncora que não dá para relocalizar, decisão de produto pendente |
| **B2** | Dependência aberta | Card de `depende de` não está `done`; contrato/serviço necessário não existe |
| **B3** | Base vermelha | Validação falha na branch base antes de qualquer mudança, ou CI da base quebrado |
| **B4** | Não converge | Mesma falha após `max_fix_attempts` correções distintas; review sem convergir após `max_review_rounds` |
| **B5** | Orçamento estourado | Diff acima do orçamento + `diff_overshoot_pct` e a divisão exige replanejar cards |
| **B6** | Decisão humana exigida | Área em `protected_paths`, migração destrutiva/irreversível, segredo ou credencial necessária, contrato público alterado, conflito com regra MUST |
| **B7** | Acesso ou concorrência | Card travado por outro, permissão negada (push, tracker, CI), conflito de merge não trivial |

## Protocolo de park

**Exceção:** card travado por outro (B7 na trava). Não há o que salvar nem direito de mexer no card:
só informe e saia (`contracts/autonomy.md`, "Trava").

1. **Parar de editar.** Não tentar contornar o bloqueio.
2. **Deixar a árvore limpa.** Se há trabalho útil: commit `wip(<card>): park <Bn> — <resumo>`
   e push da branch (PR existente vira draft). Se não há, descartar só o que o agente criou.
3. **Salvar estado.** Acrescente o bloco abaixo ao arquivo `<state_dir>/<card>.md`, com
   `status: parked`, e publique o **mesmo bloco** como comentário no card (`tracker.comment`), com
   os rótulos no idioma `docs`:

   ```markdown
   [dedalo:park] <Bn> — <título do bloqueio>
   **Evidência:** <comando + trecho curto da saída, ou âncora file:line>
   **Feito até aqui:** <passos concluídos, commits, branch, PR>
   **Decisões tomadas sozinho:** <lista, ou "nenhuma">
   **Para destravar:** <a decisão ou ação humana exata que falta>
   **Como retomar:** pedir ao agente "run-card <card>" (continua do passo <n>)
   ```
4. **Mover** o card para `parked`, aplicar `agent:parked`, liberar a trava.
5. **Notificar** com `notify.send` (evento `parked`).
6. **Sair** com um resumo curto. Nada rodando em segundo plano, nada sujo no working tree.
