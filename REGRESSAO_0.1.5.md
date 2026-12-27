# Cuboterra · O que espreita abaixo de nós?
## Prévia 1 · A Galeria Perdida · 27/12/2026

A base é a Brisa local ff371232c76ef03de9345d93a128512ee3546dc2, presente em dev/0.1.4 e web/mundo-vivo-0.1.4. As referências locais main e origin/main apontam para 0ef837b (0.1.2). Há 180 commits entre main e a Brisa. Destes, 22 não são alcançáveis a partir das referências remotas do clone. A versão da Brisa, a [limpeza de código](AUDITORIA_0.1.5.md) em 4550b00e3b1d148b046605f37778b9d8dabba373 e esta prévia estão disponíveis localmente. A árvore web-014 permanece na Brisa. Nenhum envio ao remoto.

## Cinco minutos na seed 121126

1. Comece um **Mundo Vivo novo** no Criativo, com dificuldade Normal e monstros ativados. Use Alt+P no Windows ou P no navegador. Na Web, a primeira tecla ou clique libera o som. Observe a família de tartarugas, os saltos e as diferenças entre margem e mergulho. Esc abre a opção Sons da natureza na Web.
2. Prepare ferramentas, escudo e arma. Use Alt+G no Windows ou G na Web. A entrada fica em X −52,5, Y 32, Z −11,5. O mineiro de capacete fica à esquerda, o arqueiro de lenço azul está um bloco acima. No Windows, use `/gamemode survival` para lutar após o atalho do Criativo. Na Web, desmarque Criativo na pausa se necessário.
3. Escolha entre usar a primeira viga para bloquear o arqueiro e enfrentar o mineiro separado ou subir na plataforma para interromper o tiro. O braço do mineiro sobe durante 0,45 s. O arqueiro prepara o disparo durante 0,8 s. O acerto é resolvido na ação e a flecha desenhada representa a trajetória.
4. Siga as travessas. Há cobre e ouro em X −67 e ferro e diamante atrás. Volte com ferramentas adequadas se a primeira incursão for só de reconhecimento. É um depósito finito de blocos normais. O encontro não cria uma nova moeda ou um novo item.

## Código e som

- O verificador de trechos literais marca 375 linhas em 21 dos 274 scripts nativos no fim da prévia, ante 529 em 24 arquivos na Brisa. Na Web continua com zero blocos iguais de oito linhas entre arquivos. A mira e os disparos Web compartilham o percurso de células. A planta, as partes dos inimigos e os dados dos saltos são comuns aos dois motores.
- Há sete WAV mono, 24 kHz, com 576 kB aproximadamente no total. A margem usa um ciclo de seis segundos com transição e consulta blocos locais a cada 0,35 s. O mergulho abafa a camada e aciona bolhas. A volta do peixe à água varia de tom conforme a espécie. Tartarugas acompanham a remada, aves o pouso e esquilos a coleta de nozes. Ossos acompanham o disparo.
- No Godot as ações próximas usam o conjunto de emissores 3D existente, com limite de distância de 15 blocos e intervalo por tipo. Dano tem prioridade. A água vai ao barramento de efeitos. Na Web os seis sons estão dentro do HTML e passam por ganho e panorama estéreo. A simulação de esquilos só existe no Godot. A amostra de 14 s do pacote é uma montagem dos efeitos, sem música. A mixagem final em fones e alto-falantes ainda depende de escuta humana.

## Rota curta de desempenho

Windows, RX 7600, seed 121126, 1920 × 1080, FOV 74, 16 chunks, texturas de 64 px, VSync e limite de FPS desligados. Perfis temporários. Godot 4.8, MSAA 2×, áudio Dummy, janelas sem foco e fora dos monitores, limite de 65 s por execução. Cópias de teste com captura do mouse desativada. Câmeras após estabilização na mesma rota, incluindo Pétalas e Carvalho entre Sakura e Clareira. Vulkan Forward+ confirmou ray query no píer com 184 malhas. Edge headless com WebGL 2 e ANGLE D3D11 na RX 7600, 797 chunks, sem modo de demonstração, até 50 s. Na cópia de teste Web, C recebeu a posição e os ângulos do antigo G para repetir a câmera da mina. O G novo aparece em linha própria. A galeria já muda o que se vê na posição antiga.

Medianas de três séries de 240 quadros no Godot e 120 no Edge. Cada P95 é a mediana dos três percentis do tempo por quadro. Travadas somam quadros acima de 16,667 ms. O pico é o maior tempo das séries. A seta indica Brisa → prévia.

|Motor e vista|FPS|P95 (ms)|Travadas|Pico (ms)|
|---|---:|---:|---:|---:|
|OpenGL Sakura|321,9 → 289,8|4,87 → 5,53|5 → 2|35,59 → 23,50|
|OpenGL Clareira|270,3 → 294,9|6,64 → 5,42|4 → 2|68,60 → 63,58|
|OpenGL Campo|232,4 → 233,5|6,82 → 6,69|3 → 4|52,21 → 27,74|
|Vulkan RT píer|224,4 → 211,3|6,92 → 6,88|3 → 3|32,05 → 36,86|
|Edge clareira|366,6 → 369,3|3,60 → 3,50|0 → 0|4,90 → 4,60|
|Edge píer|358,9 → 393,7|3,70 → 3,40|0 → 0|5,90 → 5,00|
|Edge mina anterior|798,4 → 779,7|1,60 → 1,50|0 → 0|2,30 → 2,40|
|Edge galeria|845,7|1,50|0|1,90|

Memória estática do Godot ao fim da rota comum, antes das fotos adicionais da galeria, em MB decimais. OpenGL 837,60 → 838,04 e Vulkan 803,02 → 803,56. Heap JS informado pelo Edge 76,6 → 86,4 MB, em faixas arredondadas. As métricas são parciais. Não medem o total do processo nem a VRAM.

A meta de 200 FPS sustentados permanece aberta. Uma série do píer Vulkan ficou em 191,5. Capturas próximas das primeiras séries podem afetar picos. O Campo exigiu cerca de 384 chamadas de desenho na prévia, ante 82 na Sakura. A variação não permite atribuir a queda de FPS a linhas repetidas. A melhoria mais clara na auditoria foi a leitura de 24 colunas gravadas, com mediana de 1010 para 663 ms no ensaio isolado.

## Validação local

- Godot em perfis descartáveis. Brisa 52 verificações, entrada 35, IA e áudio 80, esquilo 15 e galeria 18. Criação, mochila com alforjes, inventário, corrida, fauna, dano, cobertura, morte, lava, recuperação de gravação, persistência de equipamento e ciclo de chefes. A falha de world.json.tmp em check_save_exit foi provocada para testar o retorno ao jogo e nova tentativa bem-sucedida.
- Catálogo de 347 entradas e 230 receitas estáticas. Atlas de 366 células em 64, 32 e 16 px. Volume em 12 níveis. As 24 amostras de terreno geradas pelo Node foram comparadas byte a byte com o Godot, incluindo blocos, topo, solo e piso. Nenhuma diferença.
- Exportação Windows 64 bits com pacote embutido. O executável iniciou e saiu com código 0 usando --quit-after. O primeiro ensaio com script externo direto no executável expirou em 48 s. O Godot 4.8 com --main-pack carregou o conteúdo exportado e passou as 18 verificações, inclusive o ciclo da margem, remada, salto, mergulho e combate. A captura do menu foi feita pelo mesmo mecanismo.
- Compatibilidade entre pacotes. Um mundo novo na Brisa recebeu vidro em (−54, 33, −12), tijolos em (−67, 33, −10) e ovo 436 no inventário. Os três valores sobreviveram à abertura, gravação e reabertura na prévia. No Windows, colunas antigas podem ocultar parte da galeria. Na Web a base se regenera sob as edições.
- Web com 28 testes Node. O HTML final no Edge em perfil de demonstração descartável confirmou subtítulo, inventário, seis opções da paleta aquática, soltura e recarga, dupla na galeria, dano de 20 para 17, salvamento e retorno com dois inimigos. Foram registrados inícios de reprodução de margem, peixe, tartaruga e arqueiro. As capturas de desempenho usam a iluminação normal. A captura separada dos guardas no Criativo usa o modo de demonstração.
- Dois processos reais no mesmo PC por UDP 127.0.0.1, teste de exploração legado CBT1. Entrada, posições, saída, reentrada e desconexão passaram. Em cada perfil os quatro arquivos do mundo de controle ficaram idênticos. O ensaio não cobre cooperação na galeria, Radmin nem rede entre dois PCs.

## Limites

O Godot usa o arco articulado de freixo e navegação com rotas. O HTML mostra arco simplificado e deslocamento direto. A dupla da galeria é controlada por sessão no Godot. A Web salva a visita e a classe dos inimigos, e pode removê-los por distância. O desenho da sala tem posição fixa. As colunas do Windows já salvas não são substituídas. Nenhuma luz extra acompanha o jogador em jogo normal.

Reflexos fora da tela ainda dependem de aproximações. O envelope do balão pode atravessar paredes laterais. Lava continua em poças estáticas. Fios, baldes, máquinas e parte dos equipamentos permanecem mais completos no Windows. Ver [pendências](KNOWN_ISSUES.md) e [ordem de trabalho](ROADMAP.md).
