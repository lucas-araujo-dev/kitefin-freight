---
framework: dedalo
contract: change
version: 1
used_by: [plan-cards, run-card]
---

# Mudança: até onde a correção vai

O card limita o escopo, mas um bug não respeita a lista de arquivos do card. Estas regras dizem quando
a correção passa dela e quando não passa.

## Antes de editar: quem mais usa

Ao mudar uma função, classe, constante ou schema que já existe, busque todos os usos no repositório
inteiro (`git grep -n '<nome>'`, incluindo testes, configuração e referência por texto) e abra cada um.
Siga a cadeia até a função em que o erro nasce: é dela que interessam os usos, não só da que o card cita.

## Bug: corrija a causa, uma vez

O card conta por onde o bug apareceu, não todos os lugares em que ele existe. Se a causa está em código
que outros caminhos também usam, decida por caminho:

| O outro caminho | Faça |
| :--- | :--- |
| Viola a mesma regra (critério do card, PRD, `instructions.md`, comentário ou teste do código) | Corrija no código compartilhado. **Faz parte deste card**, mesmo que a seção 2 não cite o arquivo. Um teste para cada caminho que mudou |
| Conta com o comportamento atual, e há evidência disso (comentário, teste, PRD, regra) | Não mude esse caminho. Corrija só onde a regra vale e cite a evidência no PR |
| Nenhuma fonte diz qual é o certo | Não mude esse caminho. Aponte a dúvida no PR e proponha um card `[FIX]` |
| A correção muda assinatura, formato de resposta ou dado já gravado | **B6** |

- Passar a recusar o que uma regra escrita já proíbe é cumprir a regra. Não é mudança de contrato, nem
  B1 ou B6.
- **Remendar só o caminho citado e avisar que o outro continua quebrado não é correção**: o mesmo relato
  volta por outra porta. Uma proteção no código compartilhado também é um diff menor do que uma em cada
  uso.
- Registre como decisão os caminhos que você conferiu e o que mudou em cada um.
- Isto vale para o **mesmo defeito**. Outro problema que você achar no caminho continua fora do escopo.
