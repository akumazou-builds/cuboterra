# Cuboterra · O que espreita abaixo de nós?
## Fase 2 · Mina do Sino Partido · 27/12/2026

Primeira integração da [Parte 5, Os Reinos Sob a Terra](FASE_5.md), sobre a prévia 5a0185aeeeb8987f751d7a5250d4a7bcf10ec68f. Branch dev/0.1.5. A referência de desempenho é a Brisa local ff371232c76ef03de9345d93a128512ee3546dc2. O pacote de entrega identifica a revisão exata em REVISAO.txt. Nenhum envio ao remoto.

## Como experimentar

1. Crie um mundo novo em Mundo Vivo com seed 121126. No Godot em Criativo, Alt+G leva aos guardas da galeria e Alt+Y à chave. Para lutar, pegue arma, comida e flechas, e digite `/gamemode survival`. No navegador use G ou Y. P e Alt+P continuam levando ao píer nos respectivos motores.
2. Após passar o arqueiro e o mineiro, siga para oeste, em direção a X negativo. A chave fica à esquerda, sobre a pedra rústica, em (−76, 33, −10). Mire nela e clique com o botão direito. Na Web também vale Q. Só a grade da entrada deve abrir.
3. O Brocaço mira no início da preparação e avança em linha reta. Mova-se para o lado. Uma colisão com a parede dá 2,4 s para atacar com dano integral. A couraça reduz o dano recebido a um quarto no resto da luta. O Criativo não recebe investidas.
4. Após vencer, passe pela grade a oeste e recolha o selo em (−98, 33, −12). O túnel ao norte volta à entrada. O selo fica pendente se a mochila estiver cheia. Não derrube a base do pedestal antes de coletar.
5. Para iniciar a campanha clássica no Windows, crie outro mundo em Sobrevivência com Geração → Os Reinos Sob a Terra. Esse gerador possui os sete encontros da Parte 5. O Mundo Vivo inclui apenas o primeiro. A prévia não transfere selos nem converte mundos entre geradores.

## Verificações automatizadas

Usei perfis descartáveis e o Godot 4.8 Standard no Windows. As execuções gráficas ocorreram sem foco, com tempo máximo e sem testar os desligamentos anteriores do PC. A validação não inclui uma sessão humana prolongada.

|Sistema|Resultado|
|---|---|
|Terreno|29 amostras de blocos e mapas de altura comparadas byte a byte. Zero diferenças entre Godot e Web, inclusive nos seis chunks da mina.|
|Mundo Vivo|20 verificações em check_bell.gd e repetição sobre o pacote Windows. Entrada de teste na galeria, deslocamento a pé, três grades de nove células, suporte do sino, chave, combate com espada, atalho, mochila cheia, duas reaberturas, um selo e nenhum segundo chefe.|
|Campanha clássica|26 verificações de ciclo com o Brocaço e a Dona Brota no mesmo mundo. Outras 47 verificações de geometria na seed 121126, incluindo os sete ambientes. A campanha inteira não foi rejogada.|
|Regressão Godot|Brisa 52 verificações, 347 entradas do Criativo, 230 receitas, IA e áudio sem falhas. Atlas com 366 células em 16, 32 e 64 px. Interface de jogo em quatro idiomas, 22/22.|
|Windows|EXE com pacote embutido, inicialização headless com saída 0. O primeiro registro relativo não foi localizado e a repetição com caminho absoluto confirmou a saída. Menu, seleção de geração, combate e 18 checagens de galeria e fauna usando Godot 4.8 com --main-pack sobre o EXE.|
|Compatibilidade|Mundo criado pelo pacote Brisa, com vidro em (−54, 33, −12), tijolos em (−67, 33, −10) e ovo 436. Leitura, gravação e nova abertura no pacote atual preservaram os três valores.|
|Web|31 testes Node aprovados, inclusive saves sem o novo campo e rejeição de progresso inválido. Edge em perfil limpo com teclado automatizado, Y, Q, arco, duas esquivas, vitória, coleta e recarga com um selo. Nenhum erro de página.|
|Fauna Web|Em perfil de demonstração separado, paleta aquática, soltura e recarga de peixe, áudio de eventos, guardas, disparo de flecha, vida de 20 para 17 e recarga com dois inimigos. As capturas do duelo são de jogo normal.|
|Rede|Dois processos em 127.0.0.1 com exploração CBT1. Host e visitante passaram, com quatro arquivos de controle idênticos por perfil. Não cobre co-op de chefes, Radmin ou LAN entre dois PCs.|

A primeira execução dos testes de terreno detectou a nova sala no antigo ponto de rocha maciça em X −98. O teste agora verifica a parede externa em −101 nessa camada, mantém as outras camadas em −98 e confere o pedestal e o espaço livre sobre ele em três seeds. O primeiro sino feito de blocos de minério foi substituído por uma malha única de bronze com fenda e badalo. Ele some se a viga for removida.

## Desempenho

RX 7600, 1920 × 1080, FOV 74, raio 16, texturas 64 px, seed 121126, VSync desligado e sem teto de FPS. Mesma rota e método da [prévia](REGRESSAO_0.1.5.md). No Godot, MSAA 2× e áudio Dummy, janela fora dos monitores, captura do mouse desativada na cópia de medição, limite de 65 s. No Vulkan Forward+, confirmação de ray query para sol, luzes locais e água com 184 malhas. Edge headless, ANGLE D3D11, 797 chunks, limite de 50 s. Para repetir a câmera da mina antiga, o atalho C recebeu a posição da Brisa somente na cópia de medição.

Cada célula mostra Brisa → Fase 2. Medianas de três séries de 240 quadros no Godot e 120 no navegador. P95 é a mediana dos percentis de tempo de quadro por série. Travadas contam quadros acima de 16,667 ms. Pico é o maior tempo das três séries.

|Motor e vista|FPS|P95 em ms|Travadas|Pico em ms|
|---|---:|---:|---:|---:|
|OpenGL Sakura|321,9 → 294,0|4,87 → 5,85|5 → 1|35,59 → 19,52|
|OpenGL Clareira|270,3 → 249,0|6,64 → 6,48|4 → 4|68,60 → 108,75|
|OpenGL Campo|232,4 → 205,3|6,82 → 8,13|3 → 1|52,21 → 27,27|
|Vulkan RT píer|224,4 → 205,0|6,92 → 7,00|3 → 5|32,05 → 26,32|
|Edge clareira|366,6 → 314,2|3,60 → 4,60|0 → 0|4,90 → 6,10|
|Edge píer|358,9 → 355,1|3,70 → 4,20|0 → 0|5,90 → 5,40|
|Edge mina anterior|798,4 → 756,1|1,60 → 2,10|0 → 0|2,30 → 3,10|
|Edge Galeria Perdida|794,2|1,60|0|2,40|

Memória em MB decimais na rota comum. Memória estática do Godot com OpenGL 837,60 → 838,68 e com Vulkan 803,02 → 804,12. Heap JS reportado pelo Edge 76,6 → 81,4. Essas leituras não incluem toda a memória do processo ou a VRAM.

Todas as medianas da rodada final ultrapassaram 200 FPS, com queda em relação à Brisa nas vistas comuns. O Campo teve séries de 194,1, 205,3 e 233,1. O píer com RT teve 205,0, 212,6 e 204,6. Na rodada preliminar com o sino de blocos, o píer teve mediana 180,2. As condições da sessão e a captura antes das séries podem afetar a variação. A meta sustentada ainda está aberta. As câmeras fixas não medem o custo durante a luta.

## Diferenças e limites

O Godot usa o controlador da mina, o registro de chaves e selos e a física voxel da campanha clássica. A Web importa a mesma planta, os modelos, o ícone, quatro efeitos e os parâmetros principais da luta. Usa mira e animação simplificadas e não aplica o empurrão do Godot. Nenhuma luz nova foi presa ao jogador. A escuta humana da mixagem ainda está pendente.

O Windows conserva colunas já salvas. A Web recalcula o terreno sob as edições. Isso pode deixar uma passagem bloqueada em mundos anteriores. O encontro não tem autoridade compartilhada em rede. Reflexos fora da tela, colisão lateral do balão e lava estática permanecem na [lista de pendências](KNOWN_ISSUES.md).
