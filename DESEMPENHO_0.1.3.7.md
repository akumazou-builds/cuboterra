# Cuboterra 0.1.3.7 · estabilidade e Godot 4.8

Rodadas controladas no Linux, em Godot Standard 4.7.2 e 4.8 headless, com
mundos descartáveis. A leitura de tempo abaixo é de partes do trabalho da
CPU. Não é uma medida de FPS no Windows nem um diagnóstico definitivo dos
congelamentos do notebook.

| Cenário reproduzido | Antes → Depois |
| --- | --- |
| Autosave: regravar 128 chunks sujos | Máximo por chamada 27,77 → 0,50 ms; cada quadro grava no máximo um chunk. O tempo total de I/O não desaparece. |
| Edições de terreno, lote de 120 | Maior lote da auditoria de altura 1,36 → 0,18 ms. Os três índices e o teto do chunk coincidiram em 12.000/12.000 edições. |
| Treze animais solicitam rota de passeio simultaneamente | No cenário de estresse, p95 de ~58 ms para ~2,6 ms da rotina por passo. Os pedidos restantes avançam nos passos seguintes; fuga não espera nessa fila. |
| Câmera oscila ±3,5 cm no limiar do horizonte | 40 recálculos em 40 quadros → 0. Subir e descer de fato preservou os mapas e níveis de detalhe esperados. |

A sonda parada da seed 1557406479, distância 8, não reproduziu o congelamento
sustentado do Windows. O zoom/distância de visão, a resolução e o renderer
Compatibility foram preservados. Não se adicionou varredura de terreno ou
fauna ociosa. O autosave só manipula chaves já marcadas; caso uma gravação
falhe, preserva o arquivo e mantém a alteração em memória para retry, sem
anunciar sucesso incompleto.

## Barco

No Criativo e na Sobrevivência, A ou D aciona um remo e faz a curva; A+D
avança reto. W e S não acionam os remos. A colocação usa o topo da coluna
de água e o barco busca a linha d'água cheio ou vazio. A suíte de cena
reproduziu as falhas anteriores e verificou 13 comportamentos no candidato.
O teste separado em 4.8 recuperou um barco quase oito blocos submerso.

## Migração

Use **Godot Standard 4.8 stable** e os templates da mesma versão para
exportar. Extraia os fontes em outra pasta, sem copiar .godot do projeto
anterior. Faça uma cópia de segurança dos seus mundos antes do primeiro
teste real. A migração não muda o formato de save: o ensaio isolado
4.7.2 → 4.8 → 4.7.2 reabriu inventário, terreno e perfil alterados.

As validações de maior valor na máquina de referência continuam sendo
abrir o EXE em janela, criar um mundo de teste, ficar parado, remar e
salvar/reabrir. Para a demonstração, use uma cena curta que funcione
integralmente antes de incluir sistemas ainda em validação.

## Fase 9 · rechecagem de chunks já desenhados

Ao sair de um chunk, malhas que já estão prontas, não foram editadas e
mantêm o nível de detalhe não precisam revalidar os quatro vizinhos.
A condição de vizinhança continua valendo para novas malhas, edições e
trocas de nível de detalhe. O alcance, a fila e a simulação são os mesmos.

Godot 4.8 headless no Linux: dois pares com 441 chunks preparados e 340
lotes medidos por rodada deram medianas de 417 → 232 µs e 447 → 244 µs
na rotina isolada. Validação: `tools/check_mesh_frontier.gd`. Esta diferença
não mede FPS, tempo de quadro completo ou desempenho no hardware Windows.
