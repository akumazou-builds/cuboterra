# Cuboterra 0.1.5 · Impulso e mineração

Windows e Web, 29/12/2026. Base local `5a7acf082623feb2148f9713d9e02a6a44d04565`, branch `dev/0.1.5`. O manifesto do pacote contém a revisão da entrega e os hashes dos arquivos.

## Como jogar

1. Na seed 121126, selecione uma picareta e segure o botão esquerdo mirando em pedra. A cabeça recua, uma ponta entra em direção à mira e a mão a puxa de volta. Em primeira pessoa o modelo aparece perto da câmera. Na visão externa o braço segue a inclinação da mira.
2. No Sobrevivência, junte lingotes de cobre e abra **E → Encantar**. O custo de subir um nível é o número do nível novo em lingotes. Eficiência V custa 15 ao todo. No Criativo os níveis são gratuitos. Um brilho ✦ marca as ferramentas encantadas. Os níveis atuais aparecem ao passar o mouse.
3. Equipe uma pá ou machado. Eficiência e Durabilidade continuam disponíveis. Fortuna é exclusiva das picaretas. No Godot solo com comandos, experimente `/enchant @s efficiency 5`, `/enchant durabilidade 3` e `/enchant fortuna 3`.
4. Deixe quatro blocos vazios entre duas plataformas na mesma altura. Tome dois ou três blocos de impulso com W e um toque em Ctrl. Salte perto da beirada. Mantenha W e Espaço para encadear os saltos. No Godot, fome baixa, guarda e agachamento impedem a corrida.

## Resultado funcional

| Área | Resultado |
|---|---|
| Golpe | 28 combinações passaram no Godot, com as sete picaretas, ambas as mãos e duas perspectivas. A ponta de ferro avançou 0,370 bloco durante o ataque em primeira pessoa. No perfil, a ponta dianteira chegou a 0,780 bloco à frente do jogador e a traseira a 0,285. Na retirada a dianteira voltou a 0,642. |
| Impulso | A pista tem quatro células vazias entre z=9 e z=5. Com saída a 0,487 bloco da borda, a versão anterior já tinha caído 0,3 bloco após avançar 3,357. Na entrega, o jogador avançou 4,680 em 36 passos de 1/60 s e pousou em z=4,807. O ponto mais alto ficou a 1,252 bloco do piso. A caminhada falhou como previsto. |
| Entrada | O Godot aceita até 70 ms após perder o chão e guarda um toque de Espaço por até 100 ms antes de pousar. A velocidade horizontal de salto com corrida plena é 7,8 blocos/s, com limite de 8,1 ao emendar na mesma direção, antes de efeitos. Um segundo toque durante a subida não gera outro impulso. |
| Encantar | A picareta de ferro passou de 0,375 s para 0,136 s de tempo calculado na pedra com Eficiência V. O tempo no tronco ficou igual. Durabilidade III gastou aproximadamente um ponto em quatro tentativas. Fortuna III produziu unidades extras na quebra de carvão. O teste cobriu a mochila, os comandos, a recusa de níveis inválidos, a cópia independente, Q, coleta e recarga do mundo a partir do disco. |
| Pacote Windows | O EXE iniciou em modo headless. O Godot 4.8 carregou seu pacote com `--main-pack` e passou nas 53 verificações do Impulso e 79 da Brisa. |
| Regressão do projeto | 200 verificações visuais de equipamento, 38 de entrada, 21 de inventário e 80 de IA e eventos sonoros. A auditoria encontrou 347 entradas no Criativo e verificou 230 receitas. O teste de encantamentos de combate e armadura passou. |
| Mundo Vivo | 92 verificações integradas dos sete confrontos e 43 da Rota das Lanternas passaram. O teste dos chefes usou atalhos e dano acelerado. Validou os seis selos, o diário e a reabertura após Odran. |
| Navegador | 51 testes do Node passaram, incluindo o vão a 30, 60 e 120 Hz. No Edge, uma partida de teste com picareta de ferro começou com 23 lingotes. Cinco compras deixaram 15. Após recarregar, a ferramenta manteve Eficiência III, Durabilidade I e Fortuna I. O clique mantido coletou um bloco. O píer abriu e a página não registrou exceções. |

A geometria pertence ao jogo. A orientação do golpe seguiu a descrição da ponta de trabalho no [manual do USDA Forest Service](https://www.fs.usda.gov/sites/default/files/fs_media/fs_document/trail-maintenance-notebook.pdf#page=273) e na [referência de ferramentas da American Trails](https://www.americantrails.org/resources/trail-tools-grubbing-and-raking-tools). O perfil forjado tem duas pontas. A empunhadura gira 90° ao redor do cabo, mantendo uma delas voltada à rocha. O teste compara o eixo das pontas com a direção de ataque, a profundidade da cabeça, o avanço e a retirada. A animação dura 0,33 s. O tempo de quebra continua independente do período da animação.

## Rota fixa e desempenho

RX 7600, Windows, Godot 4.8, Edge ANGLE D3D11, seed 121126, 1920 × 1080, FOV 74, 16 chunks ativos, horizonte 32, textura 64 px, sem limite de FPS. Três séries por vista. Foram 240 quadros por série no Godot, com MSAA 2× e mãos e HUD ocultos, e 120 no Edge com interface. A tabela mostra a mediana das taxas de cada série, a mediana dos P95 de tempo de quadro, a soma dos quadros acima de 16,667 ms e o pior quadro. A coluna inicial de cada par usa o [histórico da Brisa](REGRESSAO_0.1.5_DIARIO.md). A cópia de medição do navegador usa a câmera antiga na vista da mina.

| Vista | FPS Brisa → atual | P95 ms Brisa → atual | Travadas Brisa → atual | Pico ms Brisa → atual |
|---|---|---|---|---|
| OpenGL · Sakura | 321,9 → 313,1 | 4,87 → 4,859 | 5 → 3 | 35,59 → 24,494 |
| OpenGL · Clareira | 270,3 → 290,1 | 6,64 → 5,334 | 4 → 3 | 68,60 → 24,866 |
| OpenGL · Campo | 232,4 → 243,4 | 6,82 → 6,099 | 3 → 2 | 52,21 → 39,365 |
| Vulkan RT · Píer | 224,4 → 207,0 | 6,92 → 7,144 | 3 → 3 | 32,05 → 40,150 |
| Edge · Clareira | 366,6 → 344,9 | 3,60 → 3,80 | 0 → 0 | 4,90 → 6,40 |
| Edge · Píer | 358,9 → 368,3 | 3,70 → 3,60 | 0 → 0 | 5,90 → 5,90 |
| Edge · Mina antiga | 798,4 → 803,2 | 1,60 → 1,30 | 0 → 0 | 2,30 → 2,30 |
| Edge · Galeria Perdida | — → 804,8 | — → 1,40 | — → 0 | — → 2,20 |

O registro do Vulkan confirmou ray query na RX 7600 para sol, luzes e água com 184 malhas. A memória estática final passou de 837,60 para 848,89 MB no OpenGL e de 803,02 para 818,07 MB no Vulkan. O heap JS passou de 76,6 para 91,7 MB, com 797 chunks. São MB decimais. A leitura exclui a VRAM e o restante do processo.

As medianas ficaram acima de 200 FPS nessas vistas fixas. O maior pico foi de 40,15 ms no píer com RT. A medição precedeu a última rotação da empunhadura. O pacote, as capturas de golpe e os testes geométricos já usam a orientação final. Os números não representam mineração contínua, giros ou o horizonte de 256 chunks.

## Escopo e falha reproduzida

- Perfis e mundos descartáveis. Rodadas gráficas sequenciais, sem foco, com limite externo de 65 s no Godot e de 50 s no Edge. As capturas usam cenas em execução com passos controlados, plataformas e parede de teste. O perfil usa uma câmera lateral auxiliar. A imagem da mochila do Godot usa itens preparados e custo de Sobrevivência.
- O teste legado `check_phase5_full_journey` travou no primeiro acesso da seed 1557406479. Tanto a base `5a7acf0` quanto a versão com o novo salto pararam em (−157,699, 46,001, 340,5), rumo a (−158,5, 46,02, 340,5). O pacote traz os dois registros em `diagnostico`. Na cópia de teste, a proteção de perfil de /tmp foi direcionada ao diretório temporário do Windows.
- A Web conserva velocidades em terra e tempos de quebra simplificados. O sistema de Fortuna só considera blocos de carvão, diamante e deborita sem edição anterior e exige ferro nos dois últimos. No Godot o bônus exige que o minério forneça seu material. Cada nível dá 20% a mais de chance de uma unidade extra. O estoque, os biomas e a geração por seed não foram regenerados.
- A interface de compra do Godot é solo. O navegador usa a barra principal e os três materiais implementados nele. A verificação foi automatizada no Windows. LAN entre dois computadores, Safari no iPhone e áudio audível ficaram fora da rodada.
