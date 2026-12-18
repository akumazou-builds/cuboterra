# Fase 7 · energia e alquimia (0.1.3.7)

## Primeiro recorte

Circuito em mundo solo. Fabrique um **Módulo elétrico** na bancada;
uma coluna com lingote de cobre, vidro e lingote de ferro rende
dois módulos, que também aparecem no Criativo. Conecte módulos por uma
face, não apenas pela quina. Mire e use o botão direito com a mão
ativa vazia para alternar **fio → gerador de teste → bateria →
lâmpada → fio**. Agachar e clicar com o botão direito também
configura o módulo.

O gerador de teste fornece 3 unidades por segundo. Uma lâmpada
gasta 1 unidade por segundo. A bateria guarda até 12 unidades:
a rede dá prioridade ao consumo e armazena o excedente. Sem
geração disponível, a bateria alimenta a lâmpada até acabar.
O módulo ligado usa a emissão de luz dos voxels. Remover um fio
separa a rede; mudar o tipo de uma bateria ou quebrá-la descarta
sua carga. Reabrir o mundo não dá carga grátis.

**Pedra Filosofal:** é um catalisador reutilizável. Na bancada,
use um lingote de deborita no centro, vidro à esquerda e à direita
e ouro em cima e embaixo. Para carregar,
segure a pedra e clique com o botão direito numa bateria ativa
tendo carvão no inventário. No modo Sobrevivência, usa uma unidade
de carvão para acrescentar até 6 de carga, sem passar de 12.
Nenhum carvão é gasto em uma bateria cheia ou num alvo inválido.

Os IDs dos dois estados do módulo ocupam os últimos dois bytes
livres da grade CBT1. O módulo 254 é o item; 255 é só o estado
aceso. A Pedra Filosofal é um item com ID separado. Tipo dos
módulos e carga ficam no registro de entidades da rede, sem
converter chunks ou trocar o esquema dos mundos antigos.
A simulação trabalha com chunks ativos. A rede é remontada por
eventos de bloco e de chunk; não se procura módulo em todos os
voxels a cada quadro. Um circuito sem atividade não fica rodando.

## Escopo seguinte

- Geradores eólico e hidrelétrico reais, separados do gerador de
  teste. A produção deve reagir ao vento regional e ao fluxo de
  água relevante, sem varrer todos os chunks.
- Modelos e sinalização próprios para cada função. A Pedra
  Filosofal é o primeiro experimento com alquimia, não um sistema
  completo de experimentação ou transmutações.
- Sincronizar rede, itens e carga no multiplayer quando a LAN
  suportar esses tipos de estado. O protótipo atual é apenas solo.
- Revisar a luz, os controles e o desempenho em janela no Windows.

## Evidências em Godot 4.7.2

- `tools/check_energy_grid.gd`: 17/17 de regras locais.
- `tools/check_energy_world.gd`: 28/28, mundo descartável em
  Sobrevivência/Pacífico. Com mira e cliques, montou o circuito
  atravessando a borda de dois chunks, salvou e reabriu, quebrou
  um fio e descarregou a bateria. A Pedra forneceu 6 + 6 unidades
  por dois carvões; a terceira tentativa não consumiu nada e a
  Pedra foi preservada. A plataforma e pilhas eram do ensaio.
- `tools/check_block_ids.gd`: 2.647/2.647; catálogo com 305 IDs
  e 212 receitas, sem expor a lâmpada acesa como item.
- A regressão WSS da fase anterior passou no loopback; não
  implica energia no multiplayer ou validação no Windows.
