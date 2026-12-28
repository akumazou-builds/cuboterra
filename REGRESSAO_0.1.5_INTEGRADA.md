# Cuboterra · O que espreita abaixo de nós?

**Prévia da fase 3 · 28/12/2026 · Windows e Web**

A integração da fase 2 e os sete duelos estão na criação normal. A fase 3 começa com as sete espadas equipadas no Godot. A identificação da revisão e os hashes dos arquivos distribuídos acompanham o pacote em `MANIFESTO.txt`. O commit anterior é `fc973a3bc62da71da0fcb243db49665313466d47`.

## Como jogar

Use um mundo novo de seed **121126**. Em Criativo no Windows, Alt+P visita o píer, Alt+G vai à mina e Alt+Y leva à chave. Equipe-se antes de usar `/gamemode survival`. Interaja com o botão direito. No navegador use P, G, Y e Q. A tela de criação acompanha os chunks. O Windows libera o controle depois dos nove iniciais e continua carregando. A Web usa seu próprio carregador.

Recolha o selo depois do Brocaço. Da sala do tesouro, siga para norte até Z −27 e para oeste até X −112. Desça para norte pelas cinco alas até o Jardim. Ative o altar oeste com os seis registros e use o leste para enfrentar Odran.

| Guardião | Como lutar |
|---|---|
| Brocaço | Saia da trajetória da broca. Um impacto sem defesa atordoa por 0,72 s. Ataque pelos flancos a qualquer momento. Contra a parede ele fica vulnerável a mais dano. |
| Dona Brota | Atraia raízes até a copa e escape do círculo. Ela drena vida quando acerta e deixa espinhos pelo chão. |
| Vitral | Acerte a faceta iluminada para multiplicar o dano e mudar a luz de lugar. Desvie do feixe de resposta. |
| Barão | Salte durante a ressaca para escapar da corrente e bater com o dobro da força. |
| Ferrúm | Desvie dos três golpes. Só ele exige esperar a armadura abrir. Acerte o centro laranja do peito. |
| Ardelume | Interrompa o sopro com dois golpes na mesma preparação. Evite as brasas se o ataque sair. |
| Odran | Aproxime-se, afaste-se ou pule no instante indicado. Cumprir a ordem fortalece o golpe seguinte. |

A arte usa 16 espaços de material num atlas comum, com desenho-base em 64 px e reduções de 32 e 16 px. Os modelos e as poses da Web vêm da exportação do Godot. O navegador simplifica movimento, avisos, colisão e janelas de ataque. As espadas de mão novas são exclusivas do Godot nesta prévia. O arco de freixo e os atributos dos equipamentos continuam como antes. Armaduras, personagem e outros itens seguem para as próximas entregas.

## O que foi testado

Todos os mundos de teste eram descartáveis. Nenhum teste exigiu apagar partidas reais.

- Godot 4.8 Standard, Windows x64. Abertura do executável com vídeo desativado e saída 0. O pacote embutido foi carregado com o motor e um teste externo. Passaram chave, portões, investida, luta, inventário cheio, selo pendente, coleta única e duas recargas. O teste gráfico usou o projeto numa cópia com captura do mouse desabilitada.
- Terreno com 64 amostras pareadas, zero diferenças. Teste de caminhada em ordem pelas seis alas, descida de 24 blocos sem voo. O teste da campanha ativou sete encontros, registrou os seis selos, restaurou o pórtico e reabriu o mesmo mundo. Após o Brocaço o roteiro reposicionou o jogador e acelerou o dano com chamadas diretas. A dificuldade de uma partida completa ainda precisa de avaliação humana.
- Brisa com 64 verificações e controles com 38, sem falhas. Foram exercitados ovos, filhotes e peixes, recarga de carvão, fim do combustível, voo com Ctrl, inventário e fabricação. IA, gatilhos sonoros, mochila, alforjes e persistência da carga passaram com áudio Dummy. A escuta humana permanece pendente.
- Web com 37 testes sem falhas. No Edge, uso da chave, arco contra o Brocaço, coleta e recarga. Para capturar os demais chefes foram preparadas partidas de teste junto aos respectivos altares. Barão foi capturado em 16 px e Ardelume em 32 px. Os demais usam 64 px. As fotos do Brocaço e das espadas no Windows também usam 64 px.
- A primeira simulação de rede perdeu a conexão durante o carregamento. O ajuste do tempo de espera do ENet vale somente nessa etapa. A repetição em 127.0.0.1 passou com dois processos, duas saídas por lado e oito arquivos de controle idênticos. LAN entre dois PCs e chefes sincronizados continuam pendentes. O progresso dos duelos é local.

## Ray tracing no Windows

Em Efeitos ligue **Ray tracing na GPU · Vulkan** e **Reflexos na água**. Feche e reabra o jogo. A medição no píer registrou Vulkan Forward+ na Radeon RX 7600, 184 malhas e consultas de raio em hardware para sombras e água.

O shader lê o triângulo atingido, interpola UV e iluminação com as coordenadas baricêntricas e consulta o atlas. Com RT ligado, a água dispensa a cópia da tela, inclusive para terreno fora do campo de visão. O céu entra quando o raio escapa. Uma cópia de auditoria instrumentou um quadro. Dos 1.217.618 raios refletidos, 503.031 atingiram geometria, 285.859 fora da câmera. Entre estes, 282.023 retornaram RGB diferente de zero. Um texel preto também pode produzir zero. Os contadores ficaram fora da distribuição.

A imagem principal é rasterizada. Há um salto de reflexão na água, com alcance de 64 blocos, sobre terreno opaco em até 9 × 9 chunks, sol e até oito luzes locais. Personagem, fauna, chefes, vidro e partículas ficam fora da estrutura de aceleração. A água distante fica sem espelho em RT. OpenGL e WebGL usam os reflexos comuns. Não há path tracing integral.

## Desempenho

Mesma rota e câmeras da [referência Brisa](REGRESSAO_0.1.5_FASE_2.md). A coluna inicial é histórica. A segunda medição é da prévia na sessão atual. RX 7600, seed 121126, 1920 × 1080, FOV 74, raio de 16 chunks, texturas 64 px, sem teto de FPS ou VSync. Godot com MSAA 2×, áudio Dummy, janela fora da tela e limite de 65 s. Edge sem janela, ANGLE D3D11, 797 chunks, limite de 50 s. O atalho C da cópia de medição reproduz a câmera da mina anterior.

Três séries por vista, 240 quadros por série no Godot e 120 no navegador. FPS e P95 em milissegundos são medianas das três séries. Travadas contam todos os quadros acima de 16,667 ms. O pico é o maior tempo de quadro. Cada par segue a ordem Brisa → prévia.

| Motor e vista | FPS | P95 em ms | Travadas | Pico em ms |
|---|---:|---:|---:|---:|
| OpenGL · Sakura | 321,9 → 307,9 | 4,87 → 4,945 | 5 → 2 | 35,59 → 25,885 |
| OpenGL · Clareira | 270,3 → 267,2 | 6,64 → 6,036 | 4 → 4 | 68,60 → 98,338 |
| OpenGL · Campo | 232,4 → 223,4 | 6,82 → 7,126 | 3 → 4 | 52,21 → 28,346 |
| Vulkan RT · píer | 224,4 → 197,1 | 6,92 → 7,650 | 3 → 2 | 32,05 → 17,006 |
| Edge · clareira | 366,6 → 322,9 | 3,60 → 4,50 | 0 → 0 | 4,90 → 5,10 |
| Edge · píer | 358,9 → 346,6 | 3,70 → 4,10 | 0 → 0 | 5,90 → 5,20 |
| Edge · mina anterior | 798,4 → 808,1 | 1,60 → 1,50 | 0 → 0 | 2,30 → 3,20 |
| Edge · Galeria Perdida | — → 802,7 | — → 1,80 | — → 0 | — → 4,00 |

Memória em MB decimais. Godot estática no OpenGL 837,60 → 838,86 e no Vulkan 803,02 → 815,92. Heap JS informado pelo Edge 76,6 → 86,4. Uso total do processo e VRAM ficam fora dessas leituras.

**A meta sustentada de 200 FPS permanece aberta.** O píer com RT variou entre 186,4, 212,0 e 197,1 FPS. Uma série do Campo marcou 194,9 FPS. A clareira ainda apresenta travadas. Em uma versão intermediária, as medianas no Campo e no píer com RT chegaram a 138,0 e 147,8 FPS. Uma primeira rodada com capturas extras atingiu o limite e foi dividida. A variação entre sessões impede atribuir a diferença a uma única mudança. Os resultados medem vistas fixas. Exploração prolongada, combate contínuo e travessia durante streaming precisam de novas medições.

## Outras limitações

Os salões ocupam posições fixas. Chunks gravados por versões anteriores podem cortar o percurso. A lava continua em poças estáticas. O balão testa o teto pelo centro, pode usar a última unidade de carvão e perde a sobra ao ser recolhido. Alguns avisos novos aparecem em português nas demais localidades. Confira também [problemas conhecidos](KNOWN_ISSUES.md).
