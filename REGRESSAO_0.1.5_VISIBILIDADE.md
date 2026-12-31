# Cuboterra 0.1.5 · Visibilidade nas cavernas

31/12/2026 · desenvolvimento local em dev/0.1.5 a partir de d05add0. O manifesto do pacote inclui o SHA final e os hashes dos arquivos.

## Como verificar

1. Na seed 121126, visite a mina com Alt + G no Godot ou G na Web. Pressione F3 e procure a linha de seções ocultas. Compare com a clareira. As contagens abrangem as malhas próximas, antes do descarte adicional do motor.
2. Atravesse uma abertura e vire a câmera. A busca começa no espaço dos olhos e só propaga a visão entre lados ligados. A primeira parede de uma sala fechada permanece desenhada. Escavar ou recolocar um bloco recalcula as passagens da seção afetada.
3. Segure F3 e aperte A ou toque em Vídeo → Terreno → Recarregar terreno. A fila normal prioriza o que está na frente, mantendo a malha anterior até receber a substituta. O próximo pedido é aceito após 1,5 s. O atalho não carrega um save, não reinicia a física e não regenera os blocos pela seed.

## Verificações

- Godot 4.8 Standard em Windows. Importação e exportação sem erros. O executável iniciou sem janela. Os dois testes de visibilidade e recarga também passaram sobre o pacote exportado. Os testes de visibilidade passaram para sala fechada, câmera dentro de sólido, túnel de um bloco, vidro, água, folhas, parede, abertura e fechamento. Eventos F3 e A passaram pelo fluxo de entrada do jogo. Preservaram painel e colisão durante a solicitação.
- Em perfis temporários, a verificação da Brisa passou nos 79 casos. Criação, inventário, kit de moinho, salvamento e recarga passaram. O catálogo deu 348 itens e 231 receitas. Brocaço passou nos 41 testes. A verificação de IA, danos, fauna, montarias e eventos de som terminou sem falhas. Sem avaliação de áudio audível.
- A casa junto ao moinho foi inspecionada antes da mudança de renderização. Na geração da seed, os 207 blocos conferidos no Godot coincidiram com a planta, incluindo 37 dos fundos e 81 do telhado. O teste Web da casa também passou nesta revisão.
- A Web passou nos 89 testes Node. Foram comparados os quads, materiais e orientações antes e depois da divisão em faixas. No Edge, o atalho manteve o item, a localização e a quantidade de chunks. WebKit emulado passou em retrato e paisagem com toque, inventário, preferências e recarga. PC e iPhone receberam o mesmo HTML de 7.686.629 bytes na versão 7 dos dois sites. SHA-256 b509c083429d1dd96c90b7623325b5b109f29e0f9f429b83bb887f4e13241ae5.
- Na mina, o Godot retirou da camada de desenho 149 de 198 seções próximas na amostra OpenGL e 145 de 192 em Vulkan. A Web suprimiu 194 de 260 faixas opacas. As seções que chegam à GPU ainda dependem do enquadramento e dos oclusores. Na Web o contador de triângulos agora soma todos os passes do quadro. No executável anterior, ele podia mostrar apenas a mão.

## Rota e medições

RX 7600, Windows, 1920 × 1080, FOV 74, raio de 16 chunks, atlas 64 px, sem limitador. Rodadas separadas em perfis descartáveis, sem foco, até 65 s no Godot e 50 s no navegador. Godot com 150 intervalos por ponto, MSAA 2× e captura do mouse desativada na cópia de teste. Ray query em Vulkan confirmada nos logs da Brisa e desta versão. OpenGL não usa esse caminho.

No Godot os pés foram posicionados em (8.5, 65.001, 11.5) na clareira e no campo com ângulos diferentes e (−52.5, 32.001, −11.5) na mina. O teste Vulkan curto usou clareira e mina. No Edge sem janela, foram coletados 120 intervalos de requestAnimationFrame por ponto na sequência R, P, G com o limitador e a sincronização do navegador desativados. Na cópia Web da Brisa, somente a posição e a orientação de chegada do G foram alinhadas ao ponto atual. O relatório de posição confirmou as três poses idênticas. A geometria e os personagens mudaram entre versões.

FPS corresponde ao inverso do intervalo mediano da amostra. P95 e pico em ms. Travadas são intervalos acima de 16,67 ms. Memória em MB decimais, usando memória estática do motor no Godot e heap JS aproximado no Edge. Esses contadores não incluem toda a memória do processo nem a VRAM. Os intervalos do navegador medem callbacks, sem comprovar a taxa de apresentação no monitor.

| Motor | Versão | Ponto | FPS mediano | P95 | Travadas | Pico | MB |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| OpenGL | Brisa | Clareira | 288,9 | 6,191 | 0 | 11,908 | 751 |
| OpenGL | Brisa | Campo | 172,9 | 10,434 | 2 | 29,775 | 765 |
| OpenGL | Brisa | Mina | 328,4 | 7,209 | 1 | 20,594 | 916 |
| OpenGL | d05add0 | Clareira | 331,1 | 5,51 | 0 | 10,848 | 751 |
| OpenGL | d05add0 | Campo | 232,6 | 8,829 | 1 | 17,792 | 778 |
| OpenGL | d05add0 | Mina | 288,1 | 7,154 | 1 | 26,342 | 930 |
| OpenGL | Atual | Clareira | 306,5 | 6,291 | 0 | 15,518 | 753 |
| OpenGL | Atual | Campo | 233,8 | 9,343 | 1 | 18,679 | 779 |
| OpenGL | Atual | Mina | 339,1 | 5,767 | 1 | 20,853 | 932 |
| Vulkan RT | Brisa | Clareira | 266,4 | 5,539 | 0 | 14,657 | 764 |
| Vulkan RT | Brisa | Mina | 270,1 | 6,599 | 0 | 14,631 | 919 |
| Vulkan RT | Atual | Clareira | 216,3 | 7,265 | 0 | 15,639 | 778 |
| Vulkan RT | Atual | Mina | 219,1 | 8,872 | 2 | 24,405 | 947 |
| Edge | Brisa | Clareira | 384,6 | 3,80 | 0 | 4,80 | 81,4 |
| Edge | Brisa | Píer | 384,6 | 3,90 | 0 | 4,50 | 81,4 |
| Edge | Brisa | Mina | 1000,0 | 1,10 | 0 | 1,40 | 81,4 |
| Edge | d05add0 | Clareira | 357,1 | 4,10 | 0 | 6,30 | 97,4 |
| Edge | d05add0 | Píer | 263,2 | 5,80 | 0 | 8,20 | 97,4 |
| Edge | d05add0 | Mina | 714,3 | 2,20 | 0 | 2,30 | 97,4 |
| Edge | Atual | Clareira | 263,2 | 4,80 | 0 | 6,20 | 103,0 |
| Edge | Atual | Píer | 322,6 | 5,30 | 0 | 7,40 | 103,0 |
| Edge | Atual | Mina | 500,0 | 2,60 | 0 | 3,90 | 103,0 |

## Leitura e limites

As medianas da rodada final passaram de 200 FPS. Não há garantia de 200 FPS estáveis nem de ganho em todos os cenários. Nas duas primeiras rodadas com o descarte no Godot, o campo caiu para 147,5 e 153,3 FPS. A primeira clareira teve um pico de 172,345 ms. Depois de preservar o oclusor e reutilizar o grafo entre envios de malhas, o campo marcou 233,8 FPS. O resultado ficou perto da revisão imediatamente anterior e acima da Brisa nesse ponto. A clareira OpenGL ficou abaixo de d05add0, Vulkan ficou abaixo da Brisa e o Edge variou bastante entre amostras. São rodadas curtas com conteúdo e estados de carregamento variáveis. Elas não isolam o efeito de cada alteração.

A busca é conservadora entre seções. Ambientes que dividem uma face podem continuar desenhados juntos. O horizonte, as entidades, a física, os dados de reflexão e as edições salvas são independentes do grafo. Não houve teste de LAN entre PCs nem de Safari físico. Os testes gráficos foram automatizados. Os logs e capturas estão no pacote.
