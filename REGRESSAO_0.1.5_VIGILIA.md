# Cuboterra 0.1.5 · Vigília dos Sete

**O que espreita abaixo de nós?** · 30/12/2026 · Candidata local de Windows, site e iPhone

A campanha solo da seed **121126** chega à festa na Vila das Flores. O percurso por controles na dificuldade Normal, a meta de desempenho em movimento, o Safari físico e a LAN em duas máquinas seguem em aberto. A entrega permanece local na branch `dev/0.1.5`. O manifesto do pacote identifica o commit e os arquivos por SHA-256.

## Como chegar ao final

1. Crie um mundo de Sobrevivência em Mundo Vivo com a seed **121126**. Escolha biomas de 32 ou 64 chunks na criação normal. As galerias, arenas e a vila fazem parte do mesmo mundo.
2. Abra o Diário da Descida com **J** ou o livro do celular e escolha **Seguir objetivo**. Pegue a chave da mina, vença os guardiões e recolha cada selo no pedestal. Cada um acende uma lanterna na praça.
3. Após a vitória sobre Odran e a restauração do Jardim, use o **Guia da vila**. Entre na praça, a até nove blocos do centro. Abra o diário e escolha **Tocar o sino**. Quem já restaurou o Jardim pode voltar diretamente à praça.

O sino de bronze balança por 4,5 segundos. Os sete disparos de luz usam 140 fagulhas instanciadas com a opção de lanternas ligada. A festa pode ser repetida sem gastar ou duplicar os selos. A carga do mundo recupera a iluminação da praça pelos registros da campanha. A animação transitória termina e a recarga não a dispara sozinha.

O gerador `tools/build_vigil.py` produz o mesmo modelo voxel, a mesma paleta, as trajetórias e uma batida de sino original para os dois motores. O som segue o volume dos efeitos. O Godot desenha as instâncias com MultiMesh e o Three.js com InstancedMesh. A celebração não acrescenta uma luz ao jogador. As licenças estão em [LICENSES.txt](LICENSES.txt).

## Validação funcional

Windows, Godot Standard 4.8.stable.official.6b1d9928d, Radeon RX 7600. As rodadas usaram mundos, diretórios de dados e perfis descartáveis. Os testes lógicos do Godot rodaram sem janela. Os registros gráficos vieram de rodadas distintas.

| Cobertura | Resultado observado |
|---|---|
| Campanha 121126 · Godot | 97 verificações passaram em `check_living_realms.gd`. Brocaço, Dona Brota, Vitral, Barão, Ferrúm, Ardelume e Odran, seis selos, restauração, fechamento e recarga. O teste posicionou o personagem em etapas e aplicou dano controlado. Depois da recarga, a caminhada contínua do Jardim à praça percorreu 562,17 blocos em 10.339 passos de física. O diário liberou o sino e bloqueou a batida dupla. |
| Inventário e mundo | 20 verificações de rolagem e transferência, inclusive combustível. A auditoria encontrou 347 entradas do Criativo e verificou 230 receitas estáticas. As 65.536 colunas de horizonte conferiram com o gerador. Rota das Lanternas preservou o registro e os 12 lingotes após recarga. |
| Fauna e áudio | Brisa passou nas 79 verificações. IA e áudio passaram sem falhas, inclusive sela, carga e recarga. A lógica e os recursos do sino foram inspecionados. Falta escuta em caixas, fones e iOS. |
| Entrega Windows | O executável exportado abriu sem janela e saiu com código zero. Com o pacote exportado carregado no motor, Brisa passou em 79 verificações e Impulso em 53, incluindo saltos de quatro blocos e a picareta encantada após recarga. Passaram também a Rota das Lanternas, 166,75 blocos até a chave, 210,06 de volta à vila e o teste de horizonte. |
| Site e iPhone | 62 testes Node passaram. Edge com teclado e WebKit com toque usaram perfis preparados para a festa e para a chave. O disparo com escudo equipado gastou uma flecha, de 12 para 11. A coleta com **Usar** preservou a munição. Passaram defesa, troca de mão ativa, persistência e sino. A campanha Web inteira por controles continua sem certificação. |
| Celular | O teste WebKit emulou um iPhone 14 em paisagem e retrato. Passaram criação, corrida, rotação, configurações, mochila, encantamento, galeria, guia e recarga. Com balanço em zero, a inclinação medida na corrida foi zero. O FOV configurado em 86 persistiu. Falta Safari em aparelho físico, áudio, aquecimento e retomada. |
| Rede | Anfitrião e visitante em processos separados no mesmo PC, via 127.0.0.1. Ambos passaram e os quatro arquivos de controle de cada perfil ficaram idênticos. Faltam LAN em dois PCs e campanha cooperativa com autoridade e persistência dos chefes. |

### Roteiro legado em dificuldade Normal

O teste automático `check_phase5_full_journey.gd` usa a seed **1557406479** e combina trechos por controles com deslocamentos entre regiões. A [execução anterior em Pacífico](REGRESSAO_0.1.5_VOLTA.md) registrou 129 verificações. Nesta rodada o piloto recebeu arco e flechas no kit fabricável e passou a reagir aos inimigos dos corredores. Esses ajustes são exclusivos do teste. As regras dos chefes e o dano do jogo foram preservados.

**O piloto não completou o Normal.** A melhor tentativa chegou a Ferrúm, quinta vitória, e parou no marco 105 de 143 antes das Fornalhas. Houve ainda uma falha na verificação de esquiva de Dona Brota. Na última tentativa o piloto morreu contra ela. O teste de resposta a arqueiros distantes dentro da arena foi retirado após essa tentativa. A versão conservada limita o revide em Dona Brota ao alcance da espada. Faltam uma rodada integral bem-sucedida e uma partida humana para avaliar dificuldade.

### Diferenças de controle e persistência

Na Web, **K** ou **Alternar mão ativa** na mochila alterna a ferramenta. A mão secundária usa o slot 36 e o campo opcional `secondary`. A ausência do campo mantém a mão principal. Desgaste e encantamentos acompanham a pilha. **X** ou **Defesa** usa o escudo. Segure e solte o botão direito ou **Usar** para atirar. A chave, os altares e os pedestais na mira têm prioridade.

O navegador ainda tem menos metais e diferenças nos modificadores da mão secundária. WebGL não oferece o caminho de ray query do Vulkan. As opções específicas do renderizador de Windows não se aplicam ao navegador. O site e o iPhone compartilham o mesmo HTML e o progresso depende do armazenamento local de cada origem e aparelho.

## Desempenho · vistas fixas

Seed 121126, 1920 × 1080, FOV 74, 16 chunks ativos, horizonte 32, texturas de 64 px e sem limite de FPS. Rodadas gráficas sequenciais, sem tomar foco, com teto de 65 s no Godot e 50 s no Edge. A cópia de medição do Godot desativou a captura do mouse. MSAA 2×, HUD e mãos ocultos, três séries de 240 quadros. Edge com ANGLE D3D11, interface visível e 797 chunks, três séries de 120 quadros. A cópia de medição Web reposicionou uma câmera para repetir a vista antiga da mina.

Cada par mostra **Brisa → Vigília**. A referência é a [medição histórica da Brisa](REGRESSAO_0.1.5_VOLTA.md) na mesma vista. FPS e P95 são medianas das três séries. A coluna de travadas soma quadros acima de 16,667 ms e o pico mostra o pior quadro. A Galeria Perdida entrou na 0.1.5.

| Vista | FPS | P95 em ms | Travadas | Pico em ms |
|---|---:|---:|---:|---:|
| OpenGL · Sakura | 321,9 → 325,9 | 4,87 → 4,732 | 5 → 2 | 35,59 → 22,515 |
| OpenGL · Clareira | 270,3 → 293,0 | 6,64 → 5,297 | 4 → 2 | 68,60 → 20,891 |
| OpenGL · Campo | 232,4 → 251,2 | 6,82 → 6,137 | 3 → 2 | 52,21 → 21,303 |
| Vulkan RT · Píer | 224,4 → 200,1 | 6,92 → 7,477 | 3 → 2 | 32,05 → 40,729 |
| Edge · Clareira | 366,6 → 348,9 | 3,60 → 4,10 | 0 → 0 | 4,90 → 5,80 |
| Edge · Píer | 358,9 → 349,9 | 3,70 → 4,00 | 0 → 0 | 5,90 → 6,00 |
| Edge · Mina antiga | 798,4 → 753,8 | 1,60 → 1,40 | 0 → 0 | 2,30 → 2,40 |
| Edge · Galeria Perdida | 739,8 | 1,90 | 0 | 3,00 |

O Vulkan Forward+ registrou **ray query na RX 7600** para sol, luzes e água por triângulo, com 184 malhas no píer. A geometria principal continua rasterizada. As três séries marcaram 200,1, 207,8 e 200,0 FPS. Há perda em relação à Brisa nesse local. O teste não prova mais de 200 FPS sustentados.

Memória estática do Godot ao fim da rodada em MB decimais. OpenGL passou de 837,60 para 849,18 e Vulkan de 803,02 para 818,33. O heap JavaScript passou de 76,6 para 97,4 MB. Esses indicadores parciais excluem a memória total do processo e da GPU.

## Horizonte de 256 chunks em movimento

OpenGL, mesma qualidade, 16 chunks ativos e três voltas de 360 quadros. A câmera em voo percorreu uma elipse a 80 blocos de altura, com raios de 12 e 14 blocos e variação de direção. A referência aqui é a própria 0.1.5 antes da otimização. O recorte passou a intersectar os planos da câmera uma vez por fileira. A comparação geométrica confirmou **49.440 posições em 96 poses**.

| 0.1.5 · movimento | FPS | P95 em ms | Travadas | Pico em ms | Estática / GPU estimada em MiB |
|---|---:|---:|---:|---:|---:|
| Seleção original | 86,1 | 24,675 | 176 | 205,092 | 1.000,0 / 397,8 |
| Por fileira | 83,3 | 25,041 | 194 | 257,738 | 1.005,2 / 401,8 |
| Por fileira com medição adicional do mundo | 85,4 | 24,311 | 171 | 226,557 | 1.004,7 / 397,3 |

Nas duas voltas aquecidas, o tempo acumulado de seleção caiu de 384,375 para 263,914 ms, cerca de 31%. O FPS geral não melhorou. A medição adicional encontrou até 25,963 ms na primeira etapa de integração do mundo. No quadro de 226,557 ms, os cinco trechos medidos do horizonte somaram 1,082 ms. É preciso medir os intervalos restantes de renderização, sincronização e envio de geometria antes de atribuir a travada a uma causa. **A meta de 200 FPS em movimento continua aberta.**

## Entrega local

- O executável Windows traz os dados do jogo embutidos. As páginas `index.html` e `iphone.html` saíram da mesma compilação e são idênticas. No Safari, abra a página servida por HTTP ou HTTPS. Nenhum serviço de rede ficou aberto para esta entrega.
- A pasta de capturas do pacote contém imagens reais das rodadas. As imagens da celebração usam progresso preparado em perfil de teste. A pasta de resultados inclui as tentativas incompletas do Normal e as medições. O manifesto informa o SHA completo das fontes.
- O [guia Web](web/README.md), os [limites conhecidos](KNOWN_ISSUES.md) e a [lista de build](CHECKLIST_DE_BUILD.md) acompanham as fontes. Nenhum save pessoal foi distribuído. Sem push, publicação ou tag de lançamento.
