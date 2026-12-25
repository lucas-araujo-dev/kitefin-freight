---
source: {{de onde os comandos vieram; o CI é a fonte preferida}}
setup: '{{comando}}'
format: '{{comando}}'
lint: '{{comando}}'
typecheck: '{{comando}}'
test: '{{comando}}'
test_focused: '{{comando}} {path}'   # roda só um arquivo/diretório; {path} é substituído pelo agente
integration: '{{comando}}'
build: '{{comando}}'
security: '{{comando}}'               # SAST/SCA locais, se o projeto tiver
services: '{{comando}}'               # dependências locais para testes de integração
order: [format, lint, typecheck, test, integration, build]
baseline:                              # medido no setup, na branch padrão
  measured_at: {{YYYY-MM-DD}}
  status: {{green | red | partial}}   # 0 testes num repo novo = green; ver Observações
  durations_s: {{mapa etapa → segundos}}
---

# Validação

Os comandos são os do projeto, para qualquer linguagem ou stack. As skills não usam outros.
Comandos vazios (`''`) não existem neste repo e são pulados. Um comando que não pode rodar
localmente (precisa de segredo, VPN ou serviço pago) fica vazio, com a explicação abaixo.

## Observações

{{Ex.: "baseline verde e vazia: 0 testes em <data>; `<comando>` sai com código <n> sem testes",
"integration precisa de containers", "test é lento; durante a iteração use test_focused".}}

## Testes instáveis conhecidos

{{Lista com teste, sintoma e link do card [FIX], ou "Nenhum conhecido."}}
