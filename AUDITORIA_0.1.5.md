# Cuboterra • revisão anterior à Galeria Perdida

Brisa local ff371232c76ef03de9345d93a128512ee3546dc2. Verificação automática de 27/12/2026 em perfis descartáveis.

## Onde havia repetição

- Aplique tools/check_repetition.py no código de cada revisão. Oito linhas consecutivas iguais entre arquivos marcam as duas ocorrências. O programa ignora linhas em branco, comentários de linha e indentação. Não detecta equivalência semântica nem mede trabalho em execução. No Godot, de 529 linhas marcadas em 24 arquivos para 375 em 21 após a limpeza. A Web não apresentou blocos desse tamanho. Há estruturas semelhantes com nomes diferentes.
- Quatro chefes passam a usar a mesma montagem do duelo, placa de vida, conexão de sinais e recuperação depois da morte do jogador. Odran tem outra sequência de ritual. As formas de ataque e suas pistas continuam individuais.
- Um construtor de lotes atende à fauna do campo, píer e cardumes. A tabela de altura, duração e período de salto agora existe só em cove.json. O navegador descarta animações fora da câmera com margem de quatro blocos. O diário e as solturas continuam independentes do desenho.
- O shader deixa de calcular cor clássica para depois descartá-la na iluminação do Mundo Vivo. A água do Mundo Vivo evita buscar a textura clássica. Uma medição com erro de redefinição no horizonte foi descartada. A declaração agora é restrita aos shaders próximos.
- Colunas salvas antes geravam um novo volume completo para aproveitar apenas os pisos. Agora o jogo descomprime o arquivo, lê os topos reais e calcula os pisos com o mapa de alturas e a entrada da mina. Quatro leituras de 24 colunas gravadas, X de −4 a 1, Z de −3 a 0. Brisa 971, 1048, 960 e 1059 ms. Revisão 687, 642, 683 e 614 ms. Medianas de 1010 e 663 ms. Cada leitura conferiu blocos, topos e pisos. É um ensaio de recarga local, sem extrapolação para a abertura do mundo todo.
- Mantidos os geradores nativos pareados, as rotinas legadas de saves e a interface de prévia enchanter_sounds.gd. Ausência de preload por si só não prova que uma interface pública está morta.

## Medição curta antes do conteúdo

RX 7600, Windows, seed 121126, 1920 × 1080, FOV 74, 16 chunks, 64 px, sem limite e sem VSync. Godot 4.8 MSAA 2×, perfil novo, sem foco, áudio Dummy, três séries de 240 quadros por vista após estabilização inicial. Rota de REGRESSAO_0.1.4_BRISA.md com posições intermediárias Pétalas e Carvalho. Vulkan Forward+ só no píer com consultas de raio confirmadas. Edge headless WebGL 2 D3D11 com 797 chunks, R, P e G, três séries de 120. A seta vai da Brisa à limpeza. Medianas das taxas e dos P95. Travadas são quadros acima de 16,667 ms somados nas três séries.

|Motor e vista|FPS|P95 em ms|Travadas|
|---|---:|---:|---:|
|OpenGL Sakura|321,9 → 305,7|4,87 → 5,34|5 → 4|
|OpenGL Clareira|270,3 → 280,2|6,64 → 6,14|4 → 6|
|OpenGL Campo|232,4 → 234,3|6,82 → 6,69|3 → 6|
|Vulkan RT píer|224,4 → 213,2|6,92 → 6,92|3 → 0|
|Edge clareira|366,6 → 348,6|3,60 → 3,80|0 → 0|
|Edge píer|358,9 → 369,9|3,70 → 3,70|0 → 0|
|Edge mina|798,4 → 820,8|1,60 → 1,40|0 → 0|

Memória estática final em MB decimais, OpenGL 837,60 → 837,69 e Vulkan 803,02 → 802,84. Heap JS informado pelo Edge em ambas as séries 76,6 MB, valor arredondado. Métricas parciais, sem medição de memória total ou vazamento. Mudanças pequenas e resultados mistos. A captura de tela próxima da primeira série pode afetar os picos. As chamadas de desenho cresceram de cerca de 79 na Sakura a 375 no Campo da Brisa. Repetir com rastreamento de CPU e GPU antes de mudar a malha.

## Verificação

Passaram os quatro ciclos individuais dos chefes, check_seal_encounters, check_release, check_brisa, check_ai_audio, check_save_exit com falha de gravação intencional, check_living_volume, 23 amostras de terreno e 26 testes Node. Corrigido o cenário legado dos testes de duelo. O primeiro ensaio procurava um altar do CBT1 no Mundo Vivo. A guarda de perfil exige isolamento também no Windows. Nenhum teste em dois PCs ou de áudio audível nos alto-falantes.
