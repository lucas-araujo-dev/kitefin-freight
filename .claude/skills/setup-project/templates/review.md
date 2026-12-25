---
reviewers: [{{@org/time, @pessoa}}]   # pedidos ao abrir o PR, além do CODEOWNERS
codeowners: {{.github/CODEOWNERS | none}}
bots: [{{coderabbit, copilot, sonar, ...}}]
required_approvals: {{1}}
comment_convention: {{conventional-comments}}   # blocker: suggestion: nit: question:
resolve_threads: {{reviewer}}   # reviewer: só quem comentou resolve | author: o agente resolve threads que corrigiu
max_review_rounds: {{5}}        # rodadas de correção sem convergir → B4
wait_timeout_minutes: {{60}}    # quanto o watch-pr espera numa sessão antes de sair com status
---

# Review

{{Quem revisa o quê. Ex.: "pagamentos/ exige @time-pagamentos (CODEOWNERS)".}}

## Como tratar bots

{{Ex.: "CodeRabbit: responder a todos; pode recusar falso positivo com evidência".}}
