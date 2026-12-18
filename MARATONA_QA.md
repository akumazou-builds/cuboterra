# Rotas de QA do Cuboterra

Referência: Godot Standard 4.8. Cada script cria um perfil e mundo de teste
quando invocado com `XDG_DATA_HOME` e `XDG_CONFIG_HOME` descartáveis em /tmp.
São rotas automatizadas por entradas no motor, não testes humanos nem
evidência do render em janela no Windows.

- `tools/playtest_terrain_route.gd`: Sobrevivência/Normal, seed 121126,
  spawn natural → lago → outra margem, sem teleporte durante a rota.
- `tools/playtest_transport_route.gd`: sela, barco e trilho em terreno
  preparado, cruzando chunks; `-- --roof-probe` reproduz o teto baixo.
- `tools/qa_marathon_village.gd`: vila real na seed 1; cama, trigo irrigado
  e baú com posicionamento inicial assistido; saída e reabertura.
- `tools/check_phase5_journey.gd -- --normal`: tentativa longa com
  Brocaço e retomada por save. O processo foi interrompido externamente
  antes de fechar a rota; as provas curtas de Vitral e Dona Brota completaram
  lutas e reabertura separadamente. Não confundir os recortes com campanha.
- `tools/playtest_workshop_walk.gd`: clique no piso, circuito e grade
  do dispenser; movimento real e ajustes instrumentados de yaw/pitch,
  porque a captura do mouse não existe no driver headless.

## Achados e regressões

- Barco montado interrompe avanço antes do teto que bloquearia o jogador,
  sem mudar flutuação, comandos ou persistência do passageiro.
- Segurar W+Espaço em água aberta não dá mais o impulso de margem repetido.
  A saída desta forma funciona na margem natural e numa margem construída.
- O teste histórico da fase 2 criava um inimigo fora do caminho normal
  de registro e o liberava sem limpar o setor. A prova usa o spawn oficial
  e o índice também tolera entradas inválidas ao descarregar.
- Na seed 1, o ferreiro ficava preso na lateral da oficina por 40 s sem
  produzir. Agora passa pela entrada antes de mirar na bancada interna,
  sem mudar o terreno. Ensaio de jogo e comércio em
  `tools/check_village_smith_route.gd` e `tools/check_phase2.gd`.

- Regressão encontrada no primeiro circuito natural: a quina submersa perto
  de (1,7; 40,8; 1,7) bloqueava a mira diagonal do impulso apesar de haver
  um degrau seco no eixo lateral. A procura usa o mesmo princípio de eixos
  separados da colisão. Na seed 121126, a rota voltou de 2/6 para 6/6; os
  quatro testes de água passaram, sem impulsos em água aberta.

- Cama ocupada e saída bloqueada: `tools/qa_bed_occupied_edge.gd` vai
  de 37/39 a 39/39. Se o corredor estiver bloqueado, o morador acorda numa
  posição lateral livre. Se todas estiverem fechadas, fica na cama sem
  atravessar a parede e volta a tentar quando uma passagem fica livre.
- Barco com cavalo sob um teto que só o jogador consegue atravessar:
  `tools/playtest_transport_route.gd -- --horse-roof-probe`. O cavalo
  sai em local livre, sem duplicar e sem perder a sela nem a carga ao reabrir.

## Controles

- Com o ponteiro na interface, 1–9 pode guardar a pilha da barra rápida
  num slot vazio da mochila, encaixar armadura compatível ou pôr carvão
  na fornalha. A saída da fornalha continua somente para retirada.
  O teste exercita o evento de teclado e a roda no painel real.
- `tools/check_java_hands.gd`: ações na cena real, troca com F (inclusive um
  slot vazio), metadados, K, carga de atalhos remapeados, foco do inventário,
  contagem de objetos soltos com Q e Ctrl+Q, e troca durante alimentação.
- `tools/check_sneak_edge.gd`: borda, inércia sem W, laje, remapeamento,
  corrida, câmera e pausa com entradas no motor.
- Faça a importação do projeto no Godot antes dos ensaios. Estes testes
  são automatizados; eles não substituem uma execução física no Windows.
