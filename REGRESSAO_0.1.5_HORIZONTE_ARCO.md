# Cuboterra 0.1.5 · Horizonte e arco de freixo

29/12/2026 · Windows · Godot 4.8 estável e Edge WebGL2 · seed 121126

Trabalho na branch local `dev/0.1.5`, a partir de `ce8aa85324dae218dd778e3bcbeb2c7b7654c35c`. A main local em `0ef837b` não contém a Brisa `ff37123` nem as entregas da 0.1.5. O manifesto do pacote e o comentário Git do ZIP de fontes identificam a revisão entregue. Nenhum envio remoto.

## Para testar

1. Em **Criar mundo**, use Normal para biomas de 32 × 32 chunks ou Estendido para 64 × 64. A distância ativa pode continuar em 16. Os dois tamanhos oferecem o mesmo conteúdo. Os mundos já salvos preservam o gerador de origem.
2. Em voo acima da vila, olhe para leste e ajuste **Gráficos → Alcance do horizonte** de 32 a 256. O alcance passa de 512 a 4.096 blocos. Na altura de 180 blocos as duas capturas foram feitas no mesmo ponto do mesmo mundo Estendido.
3. Use o arco com a outra mão livre. Segure o botão direito e solte. Repita trocando de mão com K, trocando de slot e abrindo E antes da soltura. Use F5 para as outras câmeras. Em Sobrevivência, coloque flechas na mochila ou na outra mão no Godot. O Criativo dispensa munição.
4. No Edge, o primeiro mundo usa Normal. Abra a pausa e crie um mundo Estendido num espaço livre. Use V para voar. Na Web, o escudo na outra mão prioriza a defesa. Tire-o para mirar com o botão direito.

## Origem e paridade

A referência local foi `Cuboterra-0.1.3.9-Arco-Win64.exe`, edição do Dot de 20/12. O recurso compilado `bow_mesh.gdc` dessa edição tem SHA-256 `3fa8881d067ed14049a4567bbbd4bc5ff1efd0f1ce71866b3eb2bc3b022bf5e0`. A malha e a animação recuperadas foram integradas ao jogador da fase 3. Foram mantidos os IDs do arco e da flecha. O exportador gera para a Web as geometrias das duas câmeras, poses, articulações e a flecha. Na Web a orientação de terceira pessoa e a volta ao repouso são simplificadas. O disparo resolve a colisão por raio. No Godot a flecha que viaja após a soltura é visual.

O novo terreno utiliza sete regiões de clima e vegetação com bordas nas divisões de chunks. A região central é um prado. Os demais biomas variam por seed. A resolução da paisagem distante e a representação da vegetação diferem por motor. Em ambos, a paisagem distante não aumenta a área de simulação. Na Web, a altura da paisagem vem de uma grade de tamanho fixo. O navegador jogável continua na seed 121126. As demais seeds da regressão foram verificadas diretamente no gerador.

## Regressão local

Diretórios temporários separados do perfil do jogador. Testes automatizados, com capturas do framebuffer do Godot e do navegador. Os testes de janela usam cópia do projeto com captura do mouse desabilitada para não interferir no uso do PC. A inicialização do executável final foi headless. O teste do conteúdo exportado usou o pacote do executável no Godot.

| Verificação | Resultado |
| --- | --- |
| Criação normal, criação com seed herdada, personagem, bloco editado, inventário, salvamento e recarga | 21/21. A largura 64 persistiu e a distância ativa de teste ficou em 3 |
| Paridade de terreno | 18 hashes iguais de blocos e mapas de topo, solo e piso em duas larguras. Oito bordas conferidas no Godot. A Web também testa vizinhos em duas seeds |
| Brisa, balão, fauna aquática, madeira orientada, lava, horizonte e persistência | 79/79 no projeto e no conteúdo exportado |
| Arco, espada, barcos e escudos | 200/200. Dano nas duas mãos, parede, cooldown, flecha na corda e cancelamento por mochila, slot e mão |
| Catálogo e inventário | 347 IDs, 35.396 verificações de encaixe sem alerta obrigatório, 230 receitas e inventário 21/21 |
| Natação, IA e eventos de som, montaria e recarga | Sem falhas nos scripts. Áudio com driver de teste |
| Cotas e cobertura do horizonte | 6/6, incluindo os 225 valores inteiros de 32 a 256 |
| Web | 44/44 no Node. No Edge, clique e soltura, cancelamento, criação no segundo espaço com 64, conservação do primeiro, alcance 256 e recarga sem erro de página |

Ao repetir cliques rápidos, a soltura anterior podia ser lida no mesmo tick do novo clique. O tratamento passou a observar o botão atual. A regressão também separa a pilha de munição do slot ocupado pelo arco. A comparação gráfica foi feita antes desta correção de entrada e da extração do cálculo idêntico do raio em uma função. A Web foi medida novamente com o HTML final.

## Medições

AMD Radeon RX 7600, 1920 × 1080, FOV 74, texturas de 64 px, 16 chunks ativos, FPS sem limite, MSAA 2× no Godot. Três séries de 240 quadros por vista no Godot, sem mãos nem HUD. Três séries de 120 no Edge com ANGLE D3D11, mão e interface. A câmera da mina antiga é reproduzida pela automação. FPS e P95 são medianas das séries. Travadas somam quadros acima de 16,667 ms. O pico é o pior quadro. Cada processo gráfico teve limite externo de 65 s no Godot ou 50 s no Edge. Referência histórica da Brisa na mesma máquina e rota, registrada na [fase 3](REGRESSAO_0.1.5_FASE_3.md).

| Motor e vista | FPS Brisa → atual | P95 ms Brisa → atual | Travadas Brisa → atual | Pico ms Brisa → atual |
| --- | --- | --- | --- | --- |
| OpenGL 32 · Sakura | 321,9 → 299,1 | 4,87 → 5,611 | 5 → 1 | 35,59 → 17,944 |
| OpenGL 32 · Clareira | 270,3 → 271,5 | 6,64 → 5,974 | 4 → 3 | 68,60 → 30,864 |
| OpenGL 32 · Campo | 232,4 → 216,8 | 6,82 → 7,303 | 3 → 5 | 52,21 → 46,665 |
| Vulkan RT 32 · Píer | 224,4 → 207,3 | 6,92 → 7,338 | 3 → 2 | 32,05 → 21,369 |
| Edge 32 · Clareira | 366,6 → 345,6 | 3,60 → 4,00 | 0 → 0 | 4,90 → 6,40 |
| Edge 32 · Píer | 358,9 → 356,5 | 3,70 → 4,20 | 0 → 0 | 5,90 → 7,30 |
| Edge 32 · Mina antiga | 798,4 → 757,6 | 1,60 → 1,50 | 0 → 0 | 2,30 → 2,50 |
| Edge 32 · Galeria Perdida | — → 716,8 | — → 2,20 | — → 0 | — → 3,60 |

O log Vulkan confirmou consultas de raios na RX 7600 sobre 184 malhas para sol, luzes e água. A medição RT cobre o píer com alcance 32. A Web usa WebGL. Os testes de alcance no máximo foram separados do RT.

| OpenGL com biomas 64 e horizonte 256 | FPS por série | Mediana | P95 ms | Travadas | Pico ms |
| --- | --- | --- | --- | --- | --- |
| Sakura | 265,4 / 311,0 / 312,4 | 311,0 | 4,683 | 0 | 13,653 |
| Clareira | 255,4 / 284,0 / 257,1 | 257,1 | 5,744 | 5 | 27,299 |
| Campo | 180,5 / 220,3 / 238,1 | 220,3 | 6,910 | 2 | 25,910 |

A passagem anterior a 256 registrou medianas de 198,7 / 199,7 / 142,3 FPS e pico de 232,683 ms na Sakura. O limite de tempo encerrou essa rodada antes da captura aérea e da leitura final de memória. A repetição separou as capturas aéreas da medição. Há grande variação entre rodadas. **Os testes não demonstram 200 FPS sustentados.** Ainda faltam travessia prolongada, sessão humana, escuta, iPhone e LAN entre dois PCs.

Memória estática do Godot ao final, em MB decimais, de 837,60 na Brisa para 853,12 no OpenGL 32 e 922,61 no OpenGL 256. No Vulkan passou de 803,02 para 817,62. No Edge o heap JS foi de 76,6 para 91,7 MB com 797 chunks. Os contadores excluem VRAM e o total do processo.
