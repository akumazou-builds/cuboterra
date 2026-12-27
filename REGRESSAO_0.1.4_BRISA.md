# Cuboterra 0.1.4 • Brisa

Rodada local de 27/12/2026 no Windows. A base anterior é `b9e6610` de `dev/0.1.4`. O código desta revisão inclui o Godot e a versão WebGL independente em Three.js. A referência de teste é Bosques e Forja. O arquivo [KNOWN_ISSUES.md](KNOWN_ISSUES.md) delimita as funcionalidades em cada plataforma.

## Ordem para repetir

1. **P0 • Inventário e gravação.** Criar um mundo descartável no Criativo com seed 121126. Deixar itens num baú e testar primeiro cancelar e depois confirmar a limpeza. Verificar cursor, fabricação, armadura e mão secundária. Reabrir e conferir o baú. No navegador, ativar Criativo na pausa, experimentar os ovos e recarregar o mesmo slot.
2. **P0 • Água e dispositivos.** Jogar água sobre flor, capim alto, condutor e cabo de sinal na fronteira de dois chunks. Remover a fonte e reabrir. Confirmar que não sobram metades de capim nem fios ativos na gravação, que a corrente drena e que máquinas adjacentes permanecem intactas.
3. **P1 • Enseada.** Visitar o píer com Alt+P no Godot ou P na Web. Observar durante 12 s. Confirmar nado antes e depois do salto de cada espécie, três cascos de observação, seis filhotes e doze carpas do grupo fixo. Recuar 34, 51 e 70 blocos mantendo a câmera voltada ao píer. No Godot, desligar e religar as opções de fauna e movimento. Usar os ovos 433–437 na água, salvar e reabrir.
4. **P1 • Controles e exploração.** Tocar em Ctrl enquanto anda, soltar Ctrl, parar e andar de novo. A segunda caminhada começa sem corrida. Verificar equipamento no retrato e na terceira pessoa. Inflar o item 438 em terreno livre, subir com Espaço e descer com Shift. Validar pouso sem dano. No subsolo, conferir a rota seca em Z −12 e as poças próximas de X −63, Y −98. Usar água sobre a lava no Godot.
5. **P1 • Iluminação e desempenho.** Repetir as vistas abaixo. Abrir uma queda perto de flores e borboletas. Observar as bordas enquanto vira a câmera. Levar uma tocha de um lado para o outro de um pilar de pedra. Com Vulkan ativo a área de sombra deve mudar com a fonte. Alternar reflexos, vento e recortes de folhas sem alterar os 16 chunks.
6. **P0 pendente • Dois PCs.** Usar cópias de mundo e a mesma versão. O anfitrião abre uma sessão LAN, o convidado entra pelo endereço do anfitrião na rede virtual. Cada pessoa anda e faz uma alteração de bloco permitida, verifica a posição do outro e o bloco. O convidado desconecta e retorna. Conferir o estado da sala ainda em execução. Registrar perfis, horários, logs dos dois lados e texto exato se houver erro de conexão. Evitar extrapolar para persistência entre salas ou para recursos exclusivos do solo.

## Automação

Usar perfis descartáveis separados de jogo real. As suites do Godot executam com `--headless --audio-driver Dummy --script res://tools/check_NOME.gd`. Para as antigas que exigem um caminho Linux, foram utilizadas cópias de teste com a guarda de diretório apontando para um perfil temporário Windows. O teste de fronteira voltou a abrir a vila CBT1 que ele espera, além de selecionar português antes de conferir as duas frases de memória no F3.

| Área | Resultado observado |
|---|---|
| Catálogo e construção | 347 entradas e 230 receitas em check_release, 2.878 verificações dos IDs, sem falhas |
| Equipamento e animação | 52 verificações alquímicas, 44 de roupa e 181 de itens prioritários aprovadas. 35.396 verificações de encaixe sem alertas obrigatórios |
| Controles e fauna | 35 verificações de entrada, 52 da Brisa, 15 de esquilos. Rota das Lanternas, fronteira e IA/áudio passaram |
| Água | 329 verificações de fluxo, queda, persistência e dispositivos em alturas de superfície e nos volumes ampliados |
| Arte | 366 células. Reduções de 32 e 16 px a partir dos mestres de 64 px verificadas por check_art e check_texture_sizes. Galeria com 347 itens nas três densidades |
| Geração | 23 amostras de blocos e alturas sem divergência entre Godot e Three.js. A comparação não cobre todos os sistemas de jogo |
| Navegador | 26 testes Node. Edge em perfil temporário, demo, troca de textura, limpeza com cancelamento e confirmação, ovos, gravação e retorno à enseada |
| Windows | Pacote incorporado do executável aberto com Godot 4.8 e validado por check_release, check_brisa, check_water_rivers e check_squirrel_forage |

## Desempenho observado

Radeon RX 7600, Godot 4.8 Standard, 1920 × 1080, MSAA 2×, FOV 74, 16 chunks, texturas de 64 px, seed 121126, folhas recortadas, FPS ilimitado e VSync desligado. Execução gráfica automatizada com janela fora da tela, sem capturar o mouse e com áudio Dummy. Três séries de 240 quadros por vista após estabilizar a fila de chunks. Medianas em OpenGL, sem ray tracing. O P95 abaixo é a mediana dos três P95 de tempo de quadro.

| Vista | FPS base | FPS Brisa | P95 base | P95 Brisa |
|---|---:|---:|---:|---:|
| Sakura | 325,9 | 310,8 | 5,16 ms | 4,95 ms |
| Clareira | 303,3 | 286,1 | 5,42 ms | 5,54 ms |
| Campo | 250,2 | 234,1 | 6,33 ms | 6,97 ms |

A mediana de FPS caiu de 4,6% a 6,4%. A medição de memória estática do motor ao final passou de 833 para 870 MB em roteiros com número diferente de capturas e mudanças de configuração. Esses valores não representam a memória total do processo. Não houve teste prolongado de vazamento. A meta de 200 FPS é uma preferência do jogador e não equivale a um mínimo garantido.

No píer com Vulkan Forward+ e consultas de raio ativas, três séries de 160 quadros registraram **195,2, 217,6 e 212,4 FPS**. Essa vista não tem referência equivalente da versão anterior. As capturas da queda e das duas posições da tocha usam o mundo de teste. Ainda falta repetir no save da captura original do jogador.

## Ficha de falha

Registrar versão, renderer, configuração, seed, posição, data, caso, passos, esperado, observado, frequência, log e captura. Guardar uma cópia do mundo anterior à falha. Para FPS, anexar a rota, tempos por quadro, memória e duração. Para uma sala, separar evidências do anfitrião e convidado. Ficam pendentes o ensaio humano prolongado, áudio audível, troca de monitores e LAN entre dois PCs.
