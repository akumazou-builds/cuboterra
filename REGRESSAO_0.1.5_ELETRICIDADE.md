# Cuboterra 0.1.5 · Eletricidade

## Montagem em solo

Use a [sequência do guia](README.md) na criação normal ou estendida do mundo. Na seed 121126, um trecho de seis módulos na clareira serviu para conferir o conjunto. Da esquerda para a direita, uma eólica, um condutor, uma bateria, uma lâmpada, outro condutor e uma turbina hidráulica. A água corre pelo canal atrás da roda. Essa bancada de ensaio foi construída num mundo descartável. Ela não é uma estrutura nova da seed.

No primeiro clima, a geração total foi de 7 unidades por segundo, com 3 do vento e 4 da corrente. A luminária consome 1. Abrir os dois condutores deixa a bateria alimentando a lâmpada. Na captura de reserva, a produção está zerada e a bateria está com 11 de 12 unidades. A chave de cobre não consome o lingote. Ao recarregar, a função e a carga são lidas do mundo.

## O que foi conferido

- Godot 4.8 Standard no Windows, mundo solo. Passaram os testes do núcleo elétrico (17), fontes (22), integração por cliques (31), apresentação dos circuitos (20) e moinho e farol (22). Os testes cobrem a divisa de chunks, cobertura do vento, calmaria, água parada, corrente, desligamento, consumo, quebra, salvamento, recarga e carga por alquimia.
- Brisa com 79 verificações, criação e inventário com 348 entradas do Criativo e 231 receitas. Também passaram clima, IA e eventos sonoros, fauna, combate do Brocaço e recarga da Rota das Lanternas. Não houve avaliação auditiva humana.
- O executável Windows abriu em modo sem janela. As 79 verificações da Brisa, as 22 de farol e moinho e as 31 da integração elétrica passaram também com o pacote exportado. SHA-256 do executável `df0c28fb3edc00f96cd01248e619f3468ecec69df531a0b025becd63d6477c30`.
- No projeto, passaram fluxo industrial (26), oficina com entradas reais (20) e trilho energizado (14). Foram conferidos bloqueio das saídas, débitos, passagem do carrinho e recarga sem duplicar pagamentos ou produtos.
- Os 98 testes em Node passaram. No Edge e WebKit, a partida automatizada montou um módulo no vão, trocou de função, encheu a bateria até 12, despejou e recolheu água, recarregou a partida e utilizou a chave. O farol acendeu, girou, apagou com o corte do fio, preservou a parede e voltou a funcionar após o reparo. Também houve teste de inventário, controle por toque, opções e rotação da tela. A ação da rede por toque foi testada na horizontal.
- Ambos os sites receberam a versão 11. O HTML de cada pacote publicado corresponde aos dois arquivos locais de 7.862.809 bytes. SHA-256 `279519f259f33083063617815f8755e6488bcd94293b2286281d3234037fc567`. [iPhone](https://cuboterra-015-iphone.blackauk8192.chatgpt.site) e [PC](https://cuboterra-015-pc.blackauk8192.chatgpt.site).
- Sem testes de LAN entre PCs ou Safari em iPhone físico. As imagens são de partidas de teste do projeto Godot, Edge e WebKit emulado. Os ensaios usaram diretórios ou contextos temporários.

## Diferenças dos motores

| Recurso | Godot | Web e iPhone |
| --- | --- | --- |
| Energia | Grafo refeito por eventos, liquidação por timer | Grafo de módulos carregados no passo de um segundo e prévia ao editar a rede |
| Vento | Clima regional do mundo | Valores exportados do mesmo calendário de 121126, com repetição após 64 períodos e 17 regiões por eixo |
| Água | Fluxo de voxels do mundo | Fontes de balde com corrente limitada a 7 passos horizontais e 32 de queda acumulada. Máximo de 24 fontes e 768 células de corrente. O nível usa a aparência da água normal |
| Carga | 12 por bateria, luz prioritária, oficina, trilho e catalisador | 12 por bateria, iluminação, farol, sem oficina industrial, trilho ou alquimia |
| Luz | Emissão no terreno e no caminho Vulkan | Até seis fontes locais próximas compartilhadas com tochas e cogumelos |
| Limites | 128 módulos registrados por mundo | 94 livres e 34 posições reservadas para o farol |

Circuitos distantes param fora dos chunks simulados. A lâmpada pode aguardar o primeiro débito ao passar para a reserva. Apenas o farol usa fiação embutida na fachada com recuperação da parede. O condutor do jogador mantém suporte de madeira e seleção de um bloco. Reconfigurar ou destruir uma bateria descarta sua carga. O sistema é de jogo solo.

## Desempenho

Windows, Radeon RX 7600, 1920 × 1080, FOV 74, 16 chunks, texturas de 64 px, sem limite de FPS. Mesmos pontos e instrumentos da [referência Brisa](REGRESSAO_0.1.5_VISIBILIDADE.md), reaproveitando as medições arquivadas de base. Os testes de desempenho usam a rota fixa, sem a bancada montada para as capturas. Até 65 segundos por execução gráfica no Godot e 50 no Edge. Janelas sem foco, perfis isolados e áudio de teste desativado. O log do Vulkan registra ray query na RX 7600 para sol, luzes e água.

FPS calculado pelo inverso da mediana de 150 intervalos do motor ou 120 callbacks de animação no Edge. P95 e pico em milissegundos. Travada significa intervalo acima de 16,67 ms. MB decimais de memória estática do Godot ou estimativa do heap JavaScript. A medida exclui VRAM.

| Motor | Ponto | FPS Brisa | FPS atual | P95 ms | Travadas | Pico ms | MB |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| OpenGL | Clareira | 288,9 | 336,6 | 5,295 | 1 | 35,936 | 753,7 |
| OpenGL | Campo | 172,9 | 235,3 | 9,077 | 0 | 15,502 | 780,0 |
| OpenGL | Mina | 328,4 | 310,5 | 5,525 | 0 | 13,161 | 931,4 |
| Vulkan RT | Clareira | 266,4 | 254,4 | 5,797 | 0 | 11,368 | 778,8 |
| Vulkan RT | Mina | 270,1 | 252,1 | 7,654 | 0 | 16,570 | 948,2 |
| Edge | Clareira | 384,6 | 312,5 | 4,10 | 0 | 5,50 | 103 |
| Edge | Píer | 384,6 | 333,3 | 4,60 | 0 | 6,20 | 103 |
| Edge | Mina | 1000,0 | 833,3 | 1,40 | 0 | 2,10 | 103 |

As medianas superaram 200 FPS nas amostras. O campo em OpenGL subiu de 172,9 para 235,3. A mina em OpenGL, os dois pontos de Vulkan e a rota do Edge ficaram abaixo das medianas da Brisa. No Edge o heap estimado passou de 81,4 a 103 MB. As versões diferem em outras áreas além da rede elétrica. As rodadas curtas não demonstram 200 FPS sustentados nem o custo no limite de módulos. O navegador mede intervalos do callback, não a taxa de apresentação do painel.
