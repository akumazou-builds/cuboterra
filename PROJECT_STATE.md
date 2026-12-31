# Cuboterra 0.1.5 · O que espreita abaixo de nós?

## 0.1.5 · Montagem de geradores elétricos

Base 17a1e1f. Novos itens 440 (corpo eólico), 442 (hidrelétrica), 443 (lâmpada); 439 permanece pá de moinho, compartilhada entre sistemas. Os blocos físicos e IDs 254/255 não mudam. Metadados opcionais por dispositivo persistem orientação, quantidade e pás pagas; mundos anteriores e planta do farol continuam válidos. No Godot, índices locais de células da face/área e coluna de céu despertam as fontes por evento; na Web, a validação e os dados de montagem usam o também opcional electricDevices. Modelos de madeira/metal e rotores compartilham geometria original de assets/living/energy_models.json. Os efeitos hidráulicos usam contatos ativos e as opções gráficas existentes, sem alterar a simulação. Nenhuma área reservada impede o jogador de construir; a obstrução para o giro. [Regressão](REGRESSAO_0.1.5_MONTAGEM_ELETRICA.md).

## 0.1.5 · Água corrente e geração hidráulica

Base 1ae8669. No Godot, o simulador existente recupera fontes com dois vizinhos-fonte e apoio sólido ou de água parada. Quedas isoladas continuam sendo corrente, não fonte. A fila e os índices de retomada preservam o alcance de sete passos e evitam varreduras globais. A rede elétrica indexa somente as pequenas vizinhanças das tomadas, e o rotor acompanha a face horizontal alimentada. Nenhuma mudança de ID ou formato de save nativo. A Web recebe notificação local de edições/chunks, raízes naturais/promovidas opcionais nos saves e processamento limitado a 96 edições por passagem; o medidor consulta corrente alimentada, distinta da lista de fluxo usada pelo balde. [Regressão](REGRESSAO_0.1.5_AGUA_HIDRO.md).

## 0.1.5 · Eletricidade · 31/12/2026

Godot e a aplicação Web única para PC e iPhone receberam carcaças distintas, chave de cobre e leitura da rede pela mira. As baterias e o medidor usam a carga do circuito. Na Web, os módulos livres e a torre pertencem ao mesmo grafo. Água despejada passa pelo canal e pode acionar a turbina. A geração do mundo e o horizonte permanecem como na revisão 6471015.

[Como jogar](README.md) · [Regressão e paridade](REGRESSAO_0.1.5_ELETRICIDADE.md)

## 0.1.5 · Fios do Farol da Sakura

O gerador web/build-trail.mjs registra o suporte e os segmentos de cobre em assets/living/lighthouse.json. Os dois motores usam o mesmo desenho. O worker constrói o revestimento em uma cópia dos dados de malha. A grade elétrica e o sistema de mira leem os módulos reais. Os 27 trechos são exibidos em lote e reagem à alteração da linha. Na fachada, o reparo consome um módulo em Sobrevivência. [Regressão](REGRESSAO_0.1.5_FIOS.md).

## 0.1.5 · Horizonte em blocos na Web

O worker gera em web/src/horizon.js faces verticais e horizontais com as alturas, a cobertura e as raízes de web/src/terrain.js. A Web repete as texturas por bloco e junta topos no mesmo plano. As coordenadas da simulação cortam a área já detalhada. Os limites dos setores são calculados no worker. [Resultados e limites](REGRESSAO_0.1.5_RELEVO.md).

## 0.1.5 · Farol da Sakura e pás de moinho · 31/12/2026

A receita da torre foi substituída. O item 439, Pá de moinho, conserva o ícone de atlas 366 com arte nova e pilha de oito. A bancada produz uma por vez. Instalações em suporte existente gravam [x, y, z, face, 2, quantidade, quantidade paga]. A última coluna impede obter peças grátis do Criativo. As linhas antigas de quatro e cinco campos continuam legíveis. A montagem usa as mesmas pás e folga da Vila das Flores.

O gerador compartilhado `node web/build-trail.mjs` escreve os blocos e a planta elétrica em `assets/living`. A rede do Godot registra apenas módulos presentes, com as funções e cargas já salvas tendo prioridade. A chave corta o contato entre a reserva e as lâmpadas. O módulo 254 é obtido na bancada com cobre, vidro e ferro. O estado 255 indica lâmpada acesa e fica fora do inventário. A versão Web simula os nós previstos no farol e salva a chave e as duas cargas. [Regressão](REGRESSAO_0.1.5_FAROL.md).

## 0.1.5 · Visibilidade nas cavernas

Base d05add0. A eliminação de faces internas, a seleção pelo campo da câmera, os lotes distantes e os oclusores do Godot continuam em uso. O worker de malha calcula as ligações entre as faces de cada seção próxima no mesmo conjunto de blocos. A câmera parte da região que contém seus olhos. A busca segue vizinhos sem inverter o sentido em cada eixo e inclui a primeira parede que recebe o raio. O resultado é reutilizado enquanto os acessos, a posição relevante da câmera e os limites não mudam.

No Godot as camadas de desenho controlam as seções. O oclusor e a geometria de ray tracing continuam disponíveis. A Web ordena quads opacos próximos por altura, seleciona intervalos de índices e mantém o desenho integral no espelho. O enquadramento em terceira pessoa usa a posição real da câmera. Nenhum campo novo de save, protocolo, seed ou ID de bloco. [Verificação](REGRESSAO_0.1.5_VISIBILIDADE.md).

## 0.1.5 · Moinho das Flores · 30/12/2026

Base local 37ce94a. O kit 439 agora usa a planta real do Mundo Vivo. O gerador web/build-trail.mjs extrai o corpo da torre, a posição do eixo e a área de giro em assets/living/windmill.json. A malha normal do terreno desenha a construção. O rotor usa o mesmo modelo animado da seed 121126. No gerador clássico do Godot, a torre de vila usa a mesma fachada com piso e escada adaptados para os moradores.

O campo opcional windmills grava [x, y, z, orientação, 1] a partir da soleira. As quatro orientações são +X, −Z, −X e +Z. Registros antigos de quatro campos conservam a base e o modelo compacto. A Web valida as peças ao carregar e agrupa as alterações na comunicação com o worker. [Teste da torre](REGRESSAO_0.1.5_TORRE.md).

## 0.1.5 · Forno e Moinho · 30/12/2026

Partimos de cc1d5d5, preservando a revisão de vidro, os alimentos, os ajustes de mundo e o reset individual. O item 439 usa o ícone 366 e pilhas de oito. A bancada física é o bloco 25. O campo opcional windmills contém as coordenadas inteiras da base e uma das quatro orientações. O kit não ocupa um novo ID no byte do chunk. O volume é verificado antes de colocar e liberado ao quebrar a base.

O gerador web/build-windmill.mjs fornece as medidas, cores e ícone da torre em assets/living/windmill.json. O comando node web/build-trail.mjs também regenera esses dados. O moinho usa o mesmo rotor da Rota das Lanternas. O Godot compartilha o construtor de MultiMesh com a praça, a Web usa o construtor de instâncias da trilha. A malha de mão sai de tools/export_web_gear.gd e o ícone usa o mesmo desenho nas duas versões. [Regressão e escopo](REGRESSAO_0.1.5_MOINHO.md).

## Configuração e reset Web - 30/12/2026

Base local e916371. Os painéis de vídeo e efeitos reaparecem na aba Mundo com os mesmos campos, valores e eventos, antes da criação do novo mundo. O reset individual usa uma sessão de gravação para bloquear o autosave antigo após a exclusão confirmada da chave ativa, mantendo o perfil de bioma, URL e demais preferências. Nenhuma exclusão automática de mundo.

A suíte Node desta rodada passou 82/82 testes. Com perfis descartáveis, o teste `web/tools/check-world-reset.cjs` conferiu em Edge e WebKit emulado a criação, cancelamento e confirmação da exclusão individual, recarga, preservação byte a byte dos demais espaços e preferências, além dos controles em retrato e paisagem. A sessão antiga da própria aba não volta a gravar após o reset; fechar outras abas da mesma origem e espaço antes da operação continua recomendado, pois cada documento possui uma sessão independente.

A build conjunta produziu `web/dist/index.html` e `web/dist/iphone.html` com bytes idênticos: SHA-256 `C1803A4DC312BE51EC69D7DD655EFB552E7AC927F15933BA25CA233BC9386F4F`. O Safari físico não foi verificado nesta rodada.

Publicação v4 confirmada nos dois endereços públicos, [PC](https://cuboterra-015-pc.blackauk8192.chatgpt.site) e [iPhone](https://cuboterra-015-iphone.blackauk8192.chatgpt.site), sem login. Não houve push ao repositório GitHub.

## Polimento Web e iPhone — 30/12/2026

Base local: `5e3d168`, branch `dev/0.1.5`. O vidro (ID 20) sai do lote opaco para um lote transparente específico em `web/src/mesh.js`; o trabalhador, as regiões distantes e o compositor transportam a nova geometria. As faces internas entre blocos iguais são descartadas. O shader de vidro usa alfa do atlas, sem escrita de profundidade, e o bloco continua sólido.

`scripts/player/held_consumables.gd` define modelos distintos das duas tortas, e `web/src/equipment.json` usa a exportação do Godot. Os IDs e as texturas do trigo e dos alimentos foram registrados no catálogo Web. `web/src/inventory.js` contém valores de fome e receitas correspondentes, com pão na bancada e consumo sem cura direta. Nenhum campo novo no save.

A redução radial de 12% do rotor e a horta estão nos dados compartilhados de `assets/living/trail_models.json` e `assets/living/trail_plan.json`, com verificação da envoltória de giro e do caminho. É a estrutura predefinida da Rota das Lanternas; não há item de moinho fabricável ou mecanismo de fabricação nativo nesta entrega.

O combate de `web/src/adventure.js` usa recuperação independente em cada mão; em corpo a corpo, a secundária causa 70% e usa os intervalos específicos por ferramenta. Arco: dano 5 e intervalo 0,85 s por mão. Mantidos os campos existentes de seleção e mão ativa.

Verificação desta rodada: 77 testes Node passaram. Edge headless e WebKit com emulação iPhone passaram a verificação de contraste através do vidro. O teste da Vigília nos dois navegadores executou o botão real do diário, festa, escudo, flecha de 12 para 11, recarga da mão ativa sem repetir a animação e prioridade da chave sem consumir flecha. Uma rodada adicional em WebKit emulado passou os controles de toque, inventário, guia, salvamento/recarga, retrato e paisagem sem erros de página. O iPhone físico, a campanha completa em Normal e a LAN em dois PCs permanecem sem nova validação.

A build conjunta produziu `web/dist/index.html` e `web/dist/iphone.html` com bytes idênticos: SHA-256 `B5AB58B8FF5EFF48F25AB64E05412297ADDC409DC2058E2A896012A48E97E41C`. A verificação de contraste é independente de inspeção humana do Safari físico.

## Vigília dos Sete · 30/12/2026

Base local a1d878b, branch dev/0.1.5. A história solo agora tem uma celebração jogável na Vila das Flores. Os seis registros de selo acendem os lampiões correspondentes. A vitória de Odran libera o bronze central e o diário permite tocar o sino na praça. Usamos o mesmo raio da Rota das Lanternas e o progresso existente. A animação de 4,5 s termina sozinha e a recarga não a dispara de novo.

O modelo, as trajetórias das fagulhas e o efeito de sino vêm de tools/build_vigil.py. O gerador lê a paleta de descent.json e escreve assets/living/vigil.json e assets/audio/brisa/vigil.wav. O sino não cria uma luz que acompanha o jogador. O Windows usa MultiMesh e o navegador usa InstancedMesh. Os sinais de progresso e recompensas continuam nos sistemas existentes.

O campo Web opcional secondary indica a mão ativa e usa a posição 36 da mochila. Na ausência do campo o jogo mantém a mão principal. A tecla X e o botão de defesa atendem aos dois lados. As ações sobre a chave, os pedestais e os altares têm prioridade na mira.

O recorte do horizonte em distant_surface.gd calcula um intervalo por fileira no mesmo raio e conserva a cobertura próxima. O teste check_vigil_horizon.gd compara a seleção geométrica com os planos originais em 96 poses. Consulte a [regressão da Vigília](REGRESSAO_0.1.5_VIGILIA.md) para os limites e as medições. Nenhuma publicação ou alteração no remoto.

## Toque e câmera · 30/12/2026

A partir desta revisão, o site e o iPhone saem do mesmo código Three.js em cada build. O modo de toque incorpora os controles da edição de iPhone de 27/12 e a campanha atual, incluindo o Guia da vila. O Godot continua como referência de opções e do balanço. O calendário regional da seed 121126 sai de uma ferramenta do Godot.

O perfil de toque começa com raio ativo de 6 chunks. O perfil de computador começa com 16. Ambos mantêm biomas de 32 ou 64 e horizonte de 32 a 256. O balanço começa em 70%. O [relatório de toque e câmera](REGRESSAO_0.1.5_TOQUE.md) registra os testes, as diferenças de motor e a comparação com a Brisa. Entrega local, sem publicação.

## Caminho de Volta · 29/12/2026

Partida em `22739b0`, branch local `dev/0.1.5`. A escolha de direção fica na sessão do diário, sem novos campos no save. A interface lê chave, vitórias e selos já registrados. A volta continua disponível após Odran. Ao chegar ao raio da praça definido em `trail.json`, o jogo avisa e desativa a seta.

Os pontos da espiral, do atalho e da margem oeste ficam em `assets/living/descent.json`. As salas continuam vindo de `realms.json`, a arena de `bell_mine.json` e o destino de `trail.json`. `scripts/living/descent.gd` e `web/src/descent.js` escolhem o trecho mais próximo pela projeção em 3D. As duas rotas de saída ficam em memória. O diário usa a atualização periódica já existente. A rotação da seta acompanha a câmera a cada quadro.

A travessia da seed 121126 está em `tools/check_gallery_route.gd`, `tools/check_living_realms.gd` e `web/tests/descent.test.mjs`. A seed 1557406479 e a remoção de metadados do Mundo Vivo ficam restritas ao mundo descartável do teste de campanha antiga. No Pacífico, a campanha antiga passou pelas sete vitórias e recarga com 129 verificações. [Resultados e limites](REGRESSAO_0.1.5_VOLTA.md).

## Impulso e mineração · 29/12/2026

Base local `5a7acf0` em `dev/0.1.5`. Em `player_controller.gd`, o eixo X da picareta de `hand_tool_detail.gd` liga as pontas e Y segue o cabo. O perfil gira em Y na empunhadura e o braço e o pulso animam o impacto. A Web importa essa transformação por `tools/export_web_gear.gd` e anima os mesmos tempos em `equipment.js`. Em movimento, a velocidade de saída depende do embalo. As janelas de entrada expiram com voo, água, balão, montaria, atordoamento, teleporte ou perda de controle.

`scripts/systems/tool_enchantments.gd` centraliza níveis e compatibilidade. O campo opcional 7 de uma pilha guarda um dicionário com chaves `efficiency`, `unbreaking`, `fortune`. Pilhas antigas conservam o formato anterior. A interface usa o inventário e seus sinais. O comando segue as permissões existentes. Encantar pela mochila é local, fora de LAN, arena e espectador. A Web usa `runes` opcional dentro do item, valida níveis ao abrir e exclui células editadas do bônus de minério. Sem alterações em chunks ou na geração.

[Relatório da entrega](REGRESSAO_0.1.5_IMPULSO.md)

## Diário da Descida · 29/12/2026

Base local `f56fb26`. `scripts/living/descent.gd` lê o manifesto a partir de `odran_ritual_progress.gd`, da chave da mina e das vitórias regionais. `web/src/descent.js` lê `bell` e `realms`. A ordem é a da mina e dos seis salões em `realms.json`. A consulta distingue acesso, desafio, recompensa pendente e conclusão. Só os controladores de cada encontro concedem o selo. O diário não altera inventário, terreno, dano nem formato de save.

`assets/living/descent.json` reúne os marcos, dicas e deslocamentos dos altares. Os retratos em `portraits.json` foram renderizados a partir dos modelos da Web exportados pelo Godot. Nenhuma cena 3D adicional roda com o diário aberto. A bússola usa o intervalo de 0,2 s do guia da superfície. A rotação acompanha a câmera por quadro.

O horizonte conserva a malha mais detalhada quando a câmera oscila até 32 blocos da borda da página. A aproximação ainda aumenta a resolução de imediato. Uma página distante de passo 32 já agrupada pode ficar pronta atrás da câmera até sair do raio. O descarte de geometria fora da vista fica com o renderizador. [Relatório da descida](REGRESSAO_0.1.5_DIARIO.md).

## Biomas e arco · 29/12/2026

Base local `ce8aa85` em `dev/0.1.5`. A criação solo do Mundo Vivo grava `living_regions = 1` e reutiliza `biome_scale` para regiões de 32 ou 64 chunks. Na Web o campo por espaço é `biomeChunks`. Sem o marcador, a geração antiga continua ativa. As regiões ocupam quadrados centrados numa grade fixa. A seed altera a distribuição de sete biomas. A vila central continua no prado. Cada worker, a recarga de colunas e a superfície distante usam a largura escolhida.

A preferência `video.horizon_chunks` substitui `extended_horizon`. Valores antigos migram para 32 ou 64, e a faixa atual é 32–256. As páginas do Godot cobrem a diagonal. A Web mantém uma grade de 289 × 289 amostras, com espaçamento progressivo ao longe.

O arco de freixo da edição do Dot reutiliza os IDs 361 e 362. A flecha acompanha a corda e a mão de apoio até a soltura. A preparação leva 0,4 s. O tiro tem alcance de até 32 blocos, dano base 5 e intervalo de 0,85 s. A Web recebe as poses pelo exportador do jogo. [Relatório e medições](REGRESSAO_0.1.5_HORIZONTE_ARCO.md).

## Fase 3 · Jogador e equipamento · 28/12/2026

O corpo, a prévia, as mãos e a pintura continuam no fluxo de aparência do jogador. `tailor.gd` agrupa os detalhes por articulação e usa linhas reservadas da cópia da pele. O capacete cobre o cabelo, o peitoral substitui a gola e as botas cobrem o calçado. As sete famílias compartilham os moldes e usam cores, cristas e ornamentos próprios. A peça na mão reutiliza sua malha vestida.

As ferramentas passam pela forja da classe correspondente. As espadas em queda usam uma silhueta simplificada. O arco e o escudo preservam os geradores articulado e pintável. As superfícies de objetos menores seguem os contornos opacos do desenho. A Web importa malhas e poses do mesmo código via `tools/export_web_gear.gd`. Veja [a regressão](REGRESSAO_0.1.5_FASE_3.md). A seed, os IDs, as regras de combate, os saves e a distância de geração continuam iguais.

## Histórico · Horizonte de 64 chunks · 28/12/2026

A opção global anterior `video.extended_horizon` afetava névoa e páginas do Mundo Vivo. O navegador usa a altura da mesma seed no worker, uma superfície simplificada e preferência local. `wood_axes` guarda índices por chunk no mundo solo. A Web grava `axes` nas edições. Os IDs continuam estáveis. Raul é o quarto registro do mercado. `rabbit.json` e `burner.json` contêm peças e cores nos dois motores. O balão exige alimentação manual nos dois modos.

[Validação desta correção](REGRESSAO_0.1.5_64_CHUNKS.md).

## Prévia da fase 3 · 28/12/2026

As sete espadas equipadas no Godot usam `forged_blade.gd`. A guarda, o punho e a seção da lâmina variam por material. Os itens no chão mantêm a representação leve. O inventário, o dano, os IDs e a progressão de equipamento permanecem os mesmos.

Os modelos de chefe usam `cave_sculpt.gd` e o atlas de `tools/paint_guardians.py`. Depois de alterar um rig, exporte os dados para a Web com `tools/export_bell_web.gd` antes de executar `node build.mjs` na pasta `web`. As habilidades ficam em `duel_arts.gd` e `guardian-arts.js`. O Brocaço usa o controlador da mina.

O teste de rede local passou após dar ao ENet mais tempo durante o carregamento inicial. O primeiro movimento aceito restaura os limites normais. O prazo da saudação inicial continua em seis segundos.

## Fase 2 integrada · 28/12/2026

Branch `dev/0.1.5` após `fc973a3`. A criação normal de Sobrevivência, Criativo e Espectador gera as galerias nos chunks do Mundo Vivo. O menu conserva o nome, a seed, o modo, a dificuldade e a distância em chunks. As nove colunas iniciais liberam o jogador no Windows. O streaming continua durante a partida.

`tools/build_realms.py` gera `assets/living/realms.json`. Village e terrain.js indexam os recortes por chunk. RootGrotto consulta os salões ao mudar de célula e reaproveita os controladores da Parte 5. O HTML usa `bell` para a chave e o primeiro selo, e `realms` com seis posições para as salas seguintes. Cada posição vai de 0 a 2. A última representa ritual fechado, aberto ou pórtico restaurado. Use `tools/export_bell_web.gd` antes do build Web se alterar as malhas, poses ou avisos.

O compositor Vulkan usa BLAS de terreno e água, TLAS por instância e leitura de material no triângulo via endereço de buffer. A cena principal continua rasterizada. [Evidências e limites](REGRESSAO_0.1.5_INTEGRADA.md).


## Prévia 1 · A Galeria Perdida · 27/12/2026

A branch local dev/0.1.5 parte da Brisa ff37123. [A auditoria](AUDITORIA_0.1.5.md) foi separada no commit 4550b00. A galeria usa a lista de caixas em assets/living/gallery_plan.json na geração de colunas e o arquivo lost.json para as peças dos dois inimigos em ambos os motores. O ponto de referência é fixo, na mina do Mundo Vivo. Nenhum ID acrescentado. Aparecimento natural e navegação do Godot agora incluem alturas negativas. O encontro segue a dificuldade e a opção de monstros.

Há sete WAV em assets/audio/brisa. A água é uma camada local por mundo. As outras seis amostras usam o gerenciador de efeitos. O HTML incorpora seis sons, sem o esquilo. A Web admite os campos opcionais archers e galleryVisited no mesmo formato de save v1. Consulte [regressão e paridade](REGRESSAO_0.1.5.md).

## Brisa · 27/12/2026

A partir de `b9e6610`, a versão Windows tem 347 itens no Criativo, 230 receitas estáticas e 366 células de atlas com matriz de 64 px. IDs 432 a 438 e texturas 358 a 364 correspondem a couro, ovos de tartaruga, peixe-palhaço, salmão, carpa, betta e balão. A textura 365 é de lava. Os IDs 283 a 286 preservam as peças de entrada, agora de couro. A lava ocupa a camada interna de meio bloco 45 somente abaixo de Y 0 no volume estendido. A neve continua na faixa da superfície. Não tornar 45 um item avulso.

As duas versões leem o mesmo catálogo de formas e pontos do píer em `assets/living/cove.json`. Ovos persistem no campo opcional `aquatic_homes`. O limite de 24 solturas por mundo é independente do grupo fixo do píer e dos animais naturais. Consulte a [regressão da Brisa](REGRESSAO_0.1.4_BRISA.md) antes de mudar os limites ou a geometria.

## Bosques e Forja · 26/12/2026

A partir de `8cecec9`, a 0.1.4 usa um atlas de duas páginas com 358 células e três densidades derivadas da mesma matriz. Os moldes de pacotes personalizados continuam no Godot. A web lê a primeira página. O terreno é reproduzido nos dois motores. A [rodada local](REGRESSAO_0.1.4_BOSQUES.md) inclui equipamentos, interface, terreno, WebGL e pacote Windows.

## Enseada · 26/12/2026

Base local `4ca3b77` com as texturas, a janela, a vila e a enseada. Controles e inventário em `3aff467`. Consulte [resultados](REGRESSAO_0.1.4_ENSEADA.md) antes de exportar. A versão WebGL usa o mesmo catálogo, terreno, plano da rota e atlas básico. A física, a fabricação e os saves são próprios de cada motor.

O gerador `tools/gen_assets.py --atlas-only` incorpora as três densidades desenhadas por `tools/materials.py`. O Godot mantém a grade lógica de 32 px para as máscaras da mão e muda o recurso de exibição já vinculado aos materiais. Os ícones em cache acompanham a seleção. Somente monitor, modo e resolução de janela provocam reposicionamento.

A [Rota das Lanternas](REGRESSAO_0.1.4.md) compartilha as paradas e o prêmio em `assets/living/trail.json`. Gere as caixas e modelos com `node web/build-trail.mjs`. O gerador preserva os IDs e mantém os minérios raros em profundidade. A chave opcional `lanterns` usa os bits 1, 2 e 4 para as visitas e 8 para o resgate. No Godot, a rota vale nos mundos solo com `living_layout=1`. No navegador, cada slot tem progresso próprio.

A verificação do Radmin em scripts/network/lan_session.gd consulta os IPv4 locais e as interfaces. No Windows, se o endereço não aparecer, a verificação consulta ipconfig e valida a associação local sem transmitir pacotes.

O HTML independente mantém inventário, edições, progresso da feira e posição em localStorage. A versão web tem combate e rotinas próprios em JavaScript. A descrição anterior da sessão temporária está superada.

A Vila das Flores usa a planta de `assets/living/square.json` e as falas e ofertas de `assets/living/village.json` nos dois motores. O Godot grava estoque e confiança por pessoa nos metadados do mundo. A edição de navegador grava os dois com os demais dados do slot. O HTML incorpora o catálogo necessário de `assets/i18n/front_end.tsv` e os dados da vila na compilação. O contrato de compra cobre custo, quantidade entregue, espaço disponível, estoque, desbloqueio e reposição.

A versão de navegador fica na branch local `web/mundo-vivo-0.1.4`. Para comparar os dois motores use a semente `121126` em um mundo novo. A comparação de terreno inclui a praça, as construções e as três posições de atendimento no nível 65.

O gerador de `scripts/living` usa a mesma grade que `web/src/terrain.js`. Os novos mundos solo normais recebem `living_layout=1`. A edição nativa lê e grava as 48 seções por coluna, com compressão e escrita atômica. As duas versões compartilham a semente de referência e os locais de visita. [Validação](MUNDO_VIVO.md).

A pasta `web` continua excluída do pacote Godot. A versão Windows usa Compatibility por padrão. O efeito opcional usa consultas de raios Vulkan no Forward+.

Em `perf/vista-aerea`, a geração, a montagem de malhas e o envio ao renderizador usam o movimento recente. A superfície distante e o terreno completo têm ordens verticais próprias. O jogo mantém o raio configurado, os orçamentos por quadro e os formatos de mundo. Os testes de direção, orçamento e cobertura estão em `tools/check_phase3.gd`.

A branch local `perf/0.1.3.9` acrescenta oclusão de terreno e reduz o trabalho da fila de envio durante giros. Consulte as [medições no Windows](DESEMPENHO_0.1.3.9.md). A branch de desempenho parte da revisão descrita abaixo.

A [Revisão da 0.1.3.9](REVISAO_0.1.3.9.md) parte de `dev/0.1.3.9` em `b41b5c9`. Compilação e auditoria do executável Windows x64 passaram no Godot 4.8. As mudanças mantêm IDs e formatos de mundo.

Veja [FASE_9.md](FASE_9.md). Inglês é a língua padrão; o catálogo cobre menus e interfaces de jogo nos quatro idiomas disponíveis, sem alterar o formato dos mundos ou IDs. [COMANDOS.md](COMANDOS.md) descreve o subconjunto solo inspirado no Minecraft Java.

Os comandos cobrem 90 de 90 nomes da referência Java 1.21.11, com escopo solo parcial e moderação restrita ao anfitrião LAN, além de mensagens privadas na LAN compatível. Placar, tags, barras, regras, pontos de renascimento, Afiação, borda, velocidade base, cronômetros, avanços, receitas marcadas e rotinas agendadas persistem no mundo. `/tick query` mostra medições do motor, `/dialog` abre dois painéis nativos e `/execute store` grava consultas no placar. A rodada seguinte uniu calendário persistente, pacote de rotinas e controles da gravação periódica. Também há perfil local do terreno, retenção RAM de quatro chunks sem simulação distante e testes de crafting/chunk pelo chat. `/return` encerra rotinas internas com resultado tipado. `/defaultgamemode` sugere o modo de um novo mundo solo criado pela mesma semente, sem carregar progresso. Não há paridade completa nem sincronização LAN dos comandos de mundo.

Nesta rodada, `/reload` recompila as rotinas internas sem executá-las; `/whitelist` protege novas conexões à LAN com convites; e `/clone replace` copia também ar sobre blocos simples. `/publish` compartilha o terreno salvo do mundo atual como uma cópia LAN, com confirmação e sem transferir o progresso.

Chat de equipe LAN (`/teammsg` e `/tm`): o anfitrião atribui os membros só pela sessão atual. As mensagens chegam apenas à equipe e a quem enviou. Equipes do solo e saves continuam separados.

Na LAN compatível, `/op` e `/deop` delegam somente organizar hóspedes comuns em equipes durante a conexão; não alteram a administração, convites nem o save.

`/fetchprofile` é opcional, manual e assíncrono. Consulta identificadores públicos do Minecraft e exibe apenas nome e UUID, sem autenticar nem tocar no save.

`/jfr start|stop` registra até 20 s de quadros e contadores do Godot em JSON, sem interferir em `/perf` nem nos saves. É um equivalente nativo, não JVM JFR. O painel de `/publish` explica em quatro idiomas quais dados seguem para a cópia de terreno. Convidados podem trocar de sala segura com `/transfer`, após usar o convite do destino numa entrada normal. O comando é local e não migra progresso. O terreno só segue para clientes LAN compatíveis depois da verificação do convite.

`/ban-ip` e `/pardon-ip` permitem ao anfitrião bloquear ou liberar um IPv4 já conhecido durante a sessão segura. O jogo não mostra, transmite nem grava o endereço como registro de moderação.

## Cuboterra 0.1.3.8 · fase 8

Veja [FASE_8.md](FASE_8.md). A fase começa com limite de FPS por escolha e economia fora de foco, preservando o formato dos mundos.

A revisão atual usa **Godot Standard 4.8 stable**, com o renderer Compatibility (OpenGL). Para migrar uma cópia local, reimporte os fontes em uma pasta nova para não reaproveitar o cache .godot da 4.7.2. Os mundos continuam no mesmo formato. Não apague saves para reimportar.

A exportação local atual usa Godot Standard 4.8. Nesta rodada o pacote de dados do preset Windows abriu no Linux headless; isso não valida a execução do .bat ou do EXE no Windows. Nenhum EXE novo foi distribuído.

Os sete chefes agora têm ovos no Criativo solo, IDs 422–428. Invocações de treino reutilizam os atores e avisos, não ferem o jogador e não ficam no save.

## Oficina industrial experimental

A continuação da fase 7 adiciona 14 kits, com circuitos simples separados da alimentação. A oficina, a porta de quatro aderentes e a porta de guincho rodam em mundos solo. Veja [OFICINA_INDUSTRIAL.md](OFICINA_INDUSTRIAL.md).

O funil deixa passar itens compatíveis com o baú, mesmo com outros tipos bloqueados. A retirada manual respeita o espaço real da mochila. Na porta 3×3, carregar ou descarregar a fonte não aciona o motor; pedidos feitos antes de salvar podem ser retomados.

A fase 7 tem circuito elétrico solo, recarga por Pedra Filosofal, transmutação de tulameenita e bancada com três poções. A Pedra é liberada pelos seis selos no modo Sobrevivência. Eólica e hidrelétrica respondem ao ambiente. As missões de clérigos, magos e bruxas liberam livros de nível distinto, com casas de clérigo e mago próprias em mundos novos.

O polimento inclui as duas mãos e três modos de câmera, modelos próprios de escudo, arco, barcos, ferramentas e consumíveis, além dos três especialistas e sete chefes. Veja [FASE_7.md](FASE_7.md) para o registro de validação. Janela e áudio físico ainda não verificados.

## Cuboterra 0.1.3.6 · fase 6 · LAN experimental

A sessão **Multiplayer local** compartilha exploração e avatares em um mundo separado. A lotação é configurável, e a interface do Radmin VPN pode ser escolhida na criação da sala. Construções com tábuas, estoque pessoal e posições são guardados apenas pelo anfitrião. A sessão usa TLS e convite individual; não há combate, inventário de Sobrevivência ou criaturas sincronizadas. Veja [FASE_6.md](FASE_6.md) para o protocolo de teste e as limitações atuais.

## Cuboterra 0.1.3.5 · fase 5 encerrada nos fontes

A primeira Mina do Sino Partido já tem chave, portão, Brocaço, atalho e recompensa persistente em mundos novos. O terreno dos mundos normais continua em CBT1; o encontro é ativado separadamente pela metadata do mundo. O incremento anterior e121439 passou 26 suítes headless na 4.7.2. A passagem pela superfície usa o layout 2 em mundos novos com metadados v3. O polimento acrescenta animações de combate, pedestais, áudio posicional, reutilização de malhas e preservação dos backups em caso de falha. Há integração CBT2 experimental, isolada em mundos de teste que não aparecem na lista normal; o padrão continua CBT1. Grutas das Raízes tem um primeiro passe visual em salões secos, sem alterar chunks. Dona Brota acrescenta um desafio opcional com vitória persistente nas Grutas adequadas e o Selo da Raiz Desperta, coletável uma vez por mundo em uma Gruta vencida. As Galerias Ferruginosas e as Catedrais de Cristal usam a mesma infraestrutura de ambientação, sem sobrepor as Raízes. Vitral pode ser desafiado por interação em Catedrais aptas. É o terceiro chefe e tem o Selo do Prisma, coletável uma vez por mundo sem migração de saves. O percurso guiado do patamar da superfície até as Ferruginosas passou no mesmo mundo em Sobrevivência/Pacífico, com os dois chefes, reaberturas e selo único. Lagos do Silêncio acrescentam uma bacia real e ambientação de margem em mundos normais novos, com identificação aditiva no manifesto. Barão das Comportas é o quarto chefe, opcional e com vitória por lago e o Selo da Maré, coletável uma vez por mundo. Ferrúm é o quinto chefe e pode ser desafiado em Galerias Ferruginosas aptas. O Selo da Magnetita é sua recompensa de coleta única por mundo. As Fornalhas da Terra têm um primeiro passe visual e Ardelume, o sexto chefe opcional, com o Selo da Brasa. O confronto não cria lava, edita blocos ou muda a iluminação. O ritual de Odran já lê as seis coletas no Jardim Petrificado e não consome itens; o duelo separado no altar leste já está ativo. A vitória persiste e restaura visualmente o pórtico sem bloquear a passagem nem alterar o terreno. A jornada dos sete chefes passou em Sobrevivência/Pacífico no mesmo save novo 1557406479: registros e coletas pelo jogo, seis transferências técnicas entre regiões e reabertura com o pórtico. Sem flags pré-semeadas ou mudança de formato. Lumélia completa a primeira ambientação dos sete ambientes previstos: piso fixo em salão seco, formas voxel em damasco, marfim e turquesa, sem iluminação ou simulação extra; não disputa os temas anteriores nem altera o trial CBT2. Vitral ganhou setas de preparação dentro da cruz fixa e um impacto de padrão distinto; tempo, geometria de dano e Selo do Prisma não mudaram. As placas de Ferrúm distinguem próxima batida, impacto e placa já usada. Até três ordens cíclicas são guardadas somente pelo aviso do duelo; a bancada voltou a usar as mesmas malhas em 33 de 36 anúncios. A marca só avança após o evento real; não altera alcance, terreno ou o Selo da Magnetita. Ardelume distingue o leque anunciado da crista em avanço, preservando intervalo, área, dano e Selo da Brasa. A onda do Barão marca a faixa inteira antes do impacto e separa setas de aviso da crista de espuma. O nado, o escudo, as 62 fontes da bacia e o Selo da Maré foram preservados. Dona Brota agora indica a erupção com um contorno fixo e folhas animadas no interior. Centro, raio e combate seguem os sinais originais; saves e Raiz Desperta permanecem iguais. Brocaço distingue preparação, investida e atordoamento no mesmo visor. As poses (inclusive da broca) e a mira foram preservadas. A regressão consolidada reaplicou a jornada dos sete chefes aos fontes com os polimentos e validou novamente o trial de armazenamento isolado. Odran também foi vencido e reaberto no Normal a partir da cópia do checkpoint real do rito. Falta validação em janela e na máquina de referência. O escopo entregue da fase 5 está fechado nos fontes e registrado em FASE_5.md; não houve exportação, lançamento ou merge na main.

Base 36a6faa na dev/0.1.3.5. Consulte [FASE_5.md](FASE_5.md) para os resultados no Godot 4.7.2. Sem exportação.

## Transição para a fase 5

Usar a revisão mais recente da dev/0.1.3.4 como base da dev/0.1.3.5. A fase 4 termina nos fontes por solicitação do responsável. Nenhuma exportação, publicação ou integração à main. O catálogo ampliado de acessórios, as opções adicionais de rosto, a grade, o zoom e a paleta permanecem como melhorias futuras. As validações gráficas e o problema do ferreiro constam em KNOWN_ISSUES.md.

O reteste final em Linux com Godot 4.8 headless somou 287 verificações positivas e 10 falhas, todas da suíte phase2 na semente 1 e já reproduzidas na base. O contrato do Criativo passou com 297 IDs e 210 receitas estáticas. Ver FASE_4.md para a divisão por suíte.

## Nado e biblioteca · c707cef e f66081b

Na dev/0.1.3.4, o crawl usa articulações adicionais só durante o nado. A biblioteca mantém cópias independentes da skin ativa. No Godot 4.8 headless em Linux, passaram 186 verificações em check_swim, check_player_motion, check_skin_library, check_skins, check_ai_audio e check_phase3. A auditoria check_release confirmou 297 entradas no Criativo e 210 receitas estáticas. O teste de nado usou água em um mundo descartável da semente 1557406479. A prévia das malhas foi renderizada por software fora do jogo. Seguem pendentes a inspeção em tela na 4.7.2 e o desempenho no notebook.

## Movimento e expressão · 00924ee

Na dev/0.1.3.4, os testes de pose usam o jogador e os assentos reais. A semente 1557406479 foi usada nos testes de movimento. Em Godot 4.8 headless no Linux, passaram 188 verificações nas seis suítes de movimento do jogador e fauna, skins, aparência da fauna, IA/áudio e fase 3. O contrato de itens também passou. As pendências de ferraria, Godot Standard 4.7.2 e desempenho gráfico continuam abertas.

## Primeira integração da fase 4

A dev/0.1.3.4 nasceu de b517b34. Os commits 9742ba1, 046c66e e 30c6cc2 integram fauna, editor de personagem e variações de moradores. A fase foi encerrada nos fontes, sem exportação. Ver FASE_4.md para testes, lacunas e próximos passos.

## Histórico da fase 3

## Vila da Pradaria florida · 01f2059

O código de jogo está em 299c628 e 5bc5cc1. A revisão 01f2059 acrescentou a reprodução gráfica em `tools/bench_render.gd`. O trabalho segue na dev/0.1.3.3, sem exportação. A fase 4 começa pela aparência de jogadores, animais e personalização de skins, conforme ROADMAP.md.

### Custo da câmera parada

A captura do jogador mostrava 37 FPS, VSync desligado, 607 chamadas e 1.706.824 primitivas na semente 1557406479. A comparação abaixo foi gerada em dois mundos novos da mesma semente. Posição do jogador (25,2 / 72,5 / 10,7), 08h02, Criativo, 1366 × 768. Para aproximar o enquadramento, usamos FOV de 100°, rotação horizontal de −2,32 rad, inclinação de −0,535 rad e raio local de 3 chunks. As duas versões estabilizaram com 324 regiões. O cache de dados do horizonte da versão otimizada ocupou 183,4 MiB. O tamanho do cache não inclui todo o uso de RAM ou memória de vídeo. A fauna pode estar em posições diferentes.

Godot Standard 4.7.2 com OpenGL Compatibility em Linux, Xvfb e Mesa llvmpipe por software. O driver virtual recusou a troca de VSync. Usamos o mesmo script nas duas revisões, simulação pausada após carregar o mundo, 4 quadros de aquecimento e 24 intervalos medidos. Os tempos variam com a carga da máquina virtual. O teste não mede o FPS do i3 nem a apresentação no Windows.

| Código | Primitivas | Chamadas | Mediana em ms | p95 em ms |
|---|---:|---:|---:|---:|
| 92aad06 | 1.767.928 | 668 | 1.527,83 | 2.135,79 |
| 01f2059 | 1.254.202 | 553 | 2.023,71 | 2.108,48 |
| Variação | -29,1% | -17,2% | +32,5% | -1,3% |
| 92aad06 · repetição | 1.767.786 | 659 | 1.556,00 | 2.133,89 |
| 01f2059 · repetição | 1.255.266 | 630 | 2.029,66 | 2.164,00 |
| Variação da repetição | -29,0% | -4,4% | +30,4% | +1,4% |

Para controlar a posição da fauna, uma comparação adicional alternou a malha anterior e a atual na mesma cena congelada. A ordem foi A, B, B, A, B, A, A, B. Cada grupo teve dois quadros de aquecimento e três amostras, totalizando 12 intervalos por versão. As duas malhas ficaram em memória, com apenas uma sendo exibida por vez. O número de primitivas passou de 1.767.748 para 1.254.684 (-29,0%), as chamadas de 655 para 594 e a mediana de 2.066,11 para 1.536,21 ms (-25,6%). A redução de geometria se repetiu. Entre as capturas dessa cena, 5 dos 1.049.088 pixels diferiram em apenas um nível por canal afetado. Os tempos de desenho por software oscilaram entre rodadas. A primeira rodada da versão integrada levou 32,5% mais tempo na mediana. O ganho de FPS no hardware do jogador permanece em aberto.

No teste `--verify-sides`, reativar 185 lotes na mesma cena levou o total de 1.254.202 a 1.681.042 primitivas. A comparação dos 1.049.088 pixels resultou em zero diferenças nessa câmera. Essa verificação isola as faces verticais. Numa conferência separada em quatro poses durante o desenvolvimento, a comparação conjunta com a malha anterior de flores produziu de 4 a 16 pixels diferentes por vista. Portanto, não há garantia de identidade pixel a pixel em todas as posições.

### Geração, visibilidade e voo

Os workers agrupam as faces pela orientação, usam uma tabela de índices por lote e reutilizam cores e modelos de árvores. A câmera reavalia as faces verticais ao mudar de célula de 16 blocos. A máscara usa a área efetivamente alterada e a montagem de cada página pode parar entre os lotes. A página anterior continua visível até a substituição. Com 221 páginas, raio 6 e 120 repetições headless, o tempo mediano da atualização da janela caiu de 541 para 180 µs e o de uma célula de divisa de 157 para 34 µs em relação ao primeiro protótipo da divisão por orientação.

Em uma medição separada de montagem, mediana de sete gerações por página, a região (0, 0) de passo 1 da semente da vila passou de 585,613 para 515,004 ms. A floresta (0, −3) de passo 4 da semente 121126 passou de 140,433 para 124,830 ms. No voo por entrada com 1.200 amostras de CPU em `bench_route.gd -- --flight`, mediana de 0,980 ms, p95 de 2,043 ms e pico de 11,956 ms. São tempos entre sondas de processo, sem física ou apresentação. Há detalhes do método na seção histórica abaixo.

Nova rodada de `bench_streaming.gd` com a semente 121126, raio 6, a 145 blocos de altura. Cada percurso teve 102.176 leituras de centros à frente. Os três chegaram a 287 de 287 regiões no detalhe previsto após a parada. A cobertura inclui a malha provisória da semente. No giro, o detalhe da distância ficou abaixo dos 42,22% da execução histórica, e a conclusão após parar foi mais rápida. Na reta rápida, a conclusão foi ligeiramente mais lenta. Uma execução por rota não permite atribuir essas variações a uma única mudança.

| Trajeto | Cobertura | Local ou árvores | Detalhe da distância | Após parar | Pico amostrado |
|---|---:|---:|---:|---:|---:|
| 272 blocos/s em linha reta | 100,00% | 88,14% | 26,40% | 5,900 s | 545,5 MiB |
| 272 blocos/s com giro de 180° | 100,00% | 85,63% | 39,31% | 2,537 s | 582,3 MiB |
| 13 blocos/s em linha reta | 100,00% | 96,72% | 90,25% | 0,001 s | 384,1 MiB |

### Fase 3 e regressões

A grade do recipiente aberto fecha ao quebrá-lo. O salvamento com mochila cheia calcula onde devolver uma pilha retirada do móvel sem alterar o arraste em curso. A estante preservou o escudo com brasão e durabilidade após reabrir. O teste também cobre divisão de pilhas, reposição do barril durante o arraste e queda única do conteúdo. Não houve alteração no formato dos saves.

Duas simulações em modo Pacífico, com tempo limpo e duração de dia configurada em 2 minutos, acompanharam 16 moradores na semente 1 e 25 na 1557406479, das 06h48 às 23h39. Nas duas, o teste aproximou o jogador do vendedor e comprou trigo, tesoura e leite, conferindo o estoque e o pagamento em cobre. Não houve compra de mel nesses dias curtos. A suíte phase2 cobriu a produção e a venda de mel com a colmeia preparada. Às 23h36 dormiam 16 e 24 moradores. Em outra passagem noturna na vila maior, os 25 já dormiam às 23h36 e as sete portas abertas no percurso estavam fechadas. A verificação acompanhou as alterações dos blocos até as 04h00.

Importação, lint de 61 scripts sem avisos, nove testes de algoritmos e 12 suítes passaram em diretórios descartáveis. As 11 suítes com linhas PASS somaram 609 verificações, incluindo 125 de vila e 50 de fase 3. A auditoria release conferiu 297 entradas públicas, 210 receitas e a equivalência de 250.203 faces e 8.998 flores, além dos índices acima de 65.536 vértices. Uma rodada preliminar de ai_audio com carga simultânea sinalizou recursos retidos ao encerrar. Duas repetições com logs detalhados e a rodada integrada terminaram sem esse aviso. Não houve teste auditivo humano. Ver pendências em KNOWN_ISSUES.md.

## Revisão de desempenho e ferreiros · 1ac4c3c

Código na dev/0.1.3.3, sem exportação. Base de comparação 9e5abb3, anterior à ferraria e às otimizações desta rodada. A primeira referência disponível foi a 0.1.1 de e33803c. O preset de exportação e o README.txt histórico continuam com números antigos. Revisar na etapa de empacotamento autorizada.

### Voo e continuidade

O vídeo de referência mostra, aos 16 s, contadores de 95% dos chunks a 272 blocos/s e 31% a 54 blocos/s. A porcentagem de cobertura abaixo usa uma métrica própria do Cuboterra. Em Linux headless a cena informa quais malhas estão prontas. Essa medida não representa FPS, pixels efetivamente rasterizados ou a quantidade de chunks simulados.

`tools/bench_streaming.gd` usa o relógio real, com limite de 60 quadros/s, semente 121126, raio local 6 e altura 145. Após três segundos parados, o teste desloca o jogador sinteticamente a cada quadro durante 12,25 s. O percurso rápido mede 3.332 blocos. A cada 0,1 s o teste consulta 824 centros de chunks num leque frontal de 90° até 512 blocos. São 124 amostras em movimento e 102.176 pontos por execução. O modo de voo do jogo continua com suas velocidades originais.

- **Cobertura** conta terreno local enviado ou página visível com qualquer detalhe.
- **Local ou árvores** exige superfície local ou malha de passo 1 ou 4, níveis que incluem vegetação e construções quando existem.
- **Detalhe da distância** exige superfície local ou nível igual ou mais detalhado que o original naquela distância. O teste de parada espera o envio de todas as páginas solicitadas, inclusive as distantes. Os valores são de uma execução por cenário.

| Revisão e voo | Cobertura | Local ou árvores | Detalhe da distância | 95% de cobertura inicial | Após parar | Pico amostrado no motor |
|---|---:|---:|---:|---:|---:|---:|
| 9e5abb3 · 272 em linha reta | 1,44% | 1,44% | 1,44% | Não atingiu | 11,819 s | 511,2 MiB |
| 1ac4c3c · 272 em linha reta | 100,00% | 85,85% | 25,37% | 0,343 s | 5,751 s | 519,8 MiB |
| 1ac4c3c · 272 com giro de 180° | 100,00% | 88,29% | 42,22% | 0,404 s | 3,478 s | 579,6 MiB |
| 1ac4c3c · 13 em linha reta | 100,00% | 95,90% | 87,01% | 0,328 s | 0,001 s | 387,4 MiB |

A velocidade está em blocos por segundo. As três rotas da revisão atual atingiram todas as 287 regiões ao parar, contra 277 regiões na reta anterior. A diferença inclui a reserva de giro. Os picos amostrados do Godot não incluem toda a memória externa e de vídeo.

A fila prioriza o terreno que falta. Regiões densas ainda sem malha recebem uma primeira superfície da semente em passo 8. A malha anterior permanece durante a montagem da seguinte. Em deslocamento rápido, a previsão de 200 ms dá prioridade à faixa de árvores adiante. As regiões externas avançam em paralelo. Há uma reserva em volta da câmera para os giros. A malha final usa os mesmos passos 1, 4, 8, 16 e 32. A grade de chunks interativos, o alcance dos controles e a física permanecem independentes dessa estratégia.

Em duas capturas adicionais, as versões foram posicionadas em (8,5 / 145 / −1623,5), após seis segundos de voo sintético a 272 blocos/s. O desenho ficou suspenso durante o deslocamento e a simulação foi pausada para capturar a imagem. Na 9e5abb3 só se viam céu, nuvens e interface sobre a mão do jogador. Na 1ac4c3c já havia relevo, água, florestas e casas, com desníveis mais grosseiros nas bordas distantes. Essas imagens demonstram a disponibilidade de terreno nesse ponto, sem medir a fluidez de uma partida.

### CPU e desenho

Máquina virtual Linux, Xeon Platinum 8573C, três processadores lógicos visíveis, cota de duas CPUs. Godot Standard 4.7.2. No voo por entrada de movimento, semente 121126, raio 8 e 158,73 blocos, o teste de CPU mede entre duas sondas de `_process` ao longo de 1.200 amostras. Exclui física, apresentação e GPU. Valores em ms. A tabela usa a mediana dos percentis de três execuções, com o maior pico das três. A 0.1.1 teve uma execução indicativa.

| Revisão | Mediana | p95 | p99 | Maior pico |
|---|---:|---:|---:|---:|
| 0.1.1 | 0,862 | 1,572 | 3,672 | 57,968 |
| 9e5abb3 | 0,601 | 6,248 | 9,106 | 29,601 |
| 1ac4c3c | 0,776 | 2,247 | 5,263 | 20,302 |

O p95 caiu 64% em relação a 9e5abb3. O custo mediano subiu 0,175 ms com a cobertura mais ampla. Uma rodada intermediária chegou a 92,6 ms de pico. A instrumentação encontrou envios individuais de 200.540 vértices em 22,2 ms que motivaram a divisão da segunda faixa em setores. A causa de todos os picos não ficou determinada. Na medição isolada da máscara com 221 páginas, restringir as verificações às janelas antiga e nova baixou a mediana de 1,070 para 0,347 ms em 120 repetições.

Renderização OpenGL Compatibility em Xvfb, Mesa llvmpipe por software, tela de 1280 × 720, qualidade média, semente 121126, raio 6, posição (8,5 / 94 / 8,5) e câmera fixa. Quatro quadros de aquecimento e 24 amostras com a simulação pausada. A medição gráfica foi feita antes da última restrição da atualização da máscara em movimento, no código 9362db3.

| Revisão | Primitivas | Chamadas | Mediana por software | p95 por software |
|---|---:|---:|---:|---:|
| 0.1.1 | 408.164 | 404 | 412 ms | 569 ms |
| 9e5abb3 | 1.093.428 | 405 | 879 ms | 1.247 ms |
| 9362db3 | 604.324 | 480 | 730 ms | 1.107 ms |

A cena passou a enviar 44,7% menos primitivas que a 9e5abb3 com 75 chamadas adicionais. A primeira versão usava passo 4 onde hoje há passo 1, por isso o custo das cenas não é diretamente equivalente. O VSync está ligado por padrão desde a 0.1.1. A meta de 3,33 ms por quadro completo continua pendente no notebook.

### Verificação nos fontes

Importação, 61 scripts do lint, algoritmos e 12 suítes em dados isolados, sem tempo fixo. Após os últimos ajustes na máscara e na tipagem, foram repetidos a importação, o lint, os algoritmos, `phase3`, `release` e os voos. Corrigidos cinco avisos do lint por anotação explícita de inteiros e uma atribuição inválida de Array no próprio teste de planos de câmera. Resultado final sem avisos do lint. O teste do horizonte compara os setores à montagem contínua, incluindo 92.096 e 49.386 faces em duas regiões, além de 65.536 alturas, 875 troncos e a equivalência das paredes antes e depois de unir faces nos cinco espaçamentos. O catálogo tem 297 entradas públicas e 210 receitas. Nenhum ID novo para o ferreiro.

| expansion | phase2 | frontier | village_blocks | ai_audio | ecology | demo | lake | weather | phase3 | spawn |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 35 | 79 | 149 | 115 | 76 | 40 | 31 | 6 | 11 | 36 | 7 |

Na semente 1, a simulação adicional de 123 segundos acompanhou 16 moradores durante um turno das 14h às 18h, com tempo limpo e uma colmeia preparada cheia. Sem antecipar os temporizadores, o ferreiro fabricou uma tesoura, o apicultor coletou três frascos, o ordenhador dois e dois lavradores colheram seis trigos cada. Dois salvamentos automáticos ocorreram durante o acompanhamento. A suíte de comércio verifica a confirmação e a recusa de consertos, entrega de ferro, preservação do escudo, falta de fornalha e ausência de saque.

Uma nova leitura de compatibilidade preservou o escudo 371 com durabilidade 98, o caixote 74 e as nove nozes 366 no espaço 23 de um mundo da 0.1.3.2. Foram duas reaberturas com gravação intermediária.

### Reprodução no Linux

Usar uma pasta descartável diferente para cada execução. O teste gráfico exige sessão gráfica e diretório de dados sem mundos. Para comparar com revisões anteriores, executar o mesmo script de medição da revisão atual nas duas árvores importadas.

```sh
XDG_DATA_HOME=$(mktemp -d) godot --headless --script tools/bench_streaming.gd -- --settle
XDG_DATA_HOME=$(mktemp -d) godot --headless --script tools/bench_streaming.gd -- --turn --settle
XDG_DATA_HOME=$(mktemp -d) godot --headless --script tools/bench_streaming.gd -- --normal --settle
XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --script tools/bench_route.gd -- --flight
XDG_DATA_HOME=$(mktemp -d) godot --audio-driver Dummy --script tools/bench_render.gd
```

## Ampliação nos fontes · 0aafb32

Na dev/0.1.3.3, sem exportação. As contagens desta seção substituem as do fechamento anterior. Godot Standard 4.7.2 Linux headless, dados descartáveis, importação, lint de 61 scripts sem avisos e algoritmos aprovados. Doze suítes sem falhas na rodada final. Auditoria de 297 IDs e slots com 210 receitas estáticas. Contagens de verificações aprovadas por suíte abaixo.

| expansion | phase2 | frontier | village_blocks | ai_audio | ecology | demo | lake | weather | phase3 | spawn |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 33 | 68 | 125 | 115 | 76 | 40 | 31 | 6 | 11 | 23 | 7 |

A nova rodada de compatibilidade preservou o escudo 371 com durabilidade 98, o caixote 74 e as nove nozes 366 no espaço 23 em duas leituras do mundo da 0.1.3.2 com gravação intermediária. Na rota 121126, raio 8 e 1.200 amostras, a mediana foi de 659 µs, p95 de 5.163 µs, p99 de 8.239 µs e máximo de 32.192 µs. Uma execução de callbacks de CPU com tempo fixo, sem medição de GPU, FPS ou memória no Windows.

Blocos 109–148 para as peças, 149–175 para orientações internas, 176–205 para materiais coloridos, 206–209 para troncos e flores, 210–213 para tábuas e 214–253 para portas e alçapões. Só os deslocamentos 0 e 8 de cada grupo de dez painéis entram no catálogo. Itens 374–383 para pigmentos, 384–387 para barcos e 388 para leite. Atlas ampliado em memória, sem modificar os dados gerados. O catálogo reutiliza espaços e filtra por sinal.

O mundo guarda `village_stock` por centro e índice de morador e `village_herds` para impedir duplicação da vaca inicial. Entidades tipo 5 preservam `cargo` e aceitam `milk_ready`, `pasture`, `boat_item` e `heading`. A ordenha usa a fila local, uma referência fraca e um temporizador de 12 segundos do ordenhador. O acesso ao comércio valida vendedor, distância, alerta, produto, saldo e espaço antes da cobrança.

Uma rodada de frontier teve congestionamento na porta. O retorno agora reconhece a entrada assim que cruza a soleira. Duas rodadas seguintes ao ajuste colocaram os 16 moradores na cama. O teste de comércio passou a comparar quantidades numéricas por vendedor após a leitura do JSON e a usar a mão livre para preservar a durabilidade do escudo no cenário de agressão. Consultar KNOWN_ISSUES.md para revisão manual.

## Registro anterior à ampliação · dev/0.1.3.3

A main permanece na 0.1.2. Próxima fase prevista no ROADMAP, sem exportação. IDs de bloco 107 e 108 para armário e estante, separados dos estados de cama até 106. Itens 372 e 373 para balde vazio e cheio. Texturas nas células livres 78, 79, 95 e 110, geradas na carga do atlas. Os móveis usam entidades tipo 3, sem alterar o formato das pilhas. A coleta consulta o raio de mira apenas na ação. As casas usam a planta compartilhada e preservam os chunks salvos.

Godot Standard 4.7.2 Linux headless, dados descartáveis. Importação, lint de 61 scripts, algoritmos, release com 196 IDs e slots e 112 receitas, demo 31, lake 6, ecology 40, ai_audio 76, weather 11, village_blocks 115, frontier 125, phase2 49, phase3 23 e spawn 7. O teste de mobiliário usou inicialmente texto inválido para o brasão. A repetição usa RGB8 comprimido. A auditoria de pilhas exigiu declarar Variant explicitamente. Uma cópia de mundo criada nos fontes 0.1.3.2 foi reaberta, salva e reaberta na 0.1.3.3. Escudo com durabilidade 98, caixote em (2,105,-1) e nove nozes no espaço de índice 23 preservados.

Rota 121126, raio 8, 1.200 amostras de callbacks em CPU, uma rodada por versão com tempo fixo apenas no benchmark. Tempos em microssegundos.

| Fontes | Mediana | p95 | p99 | Máximo |
|---|---:|---:|---:|---:|
| 0.1.3.2 | 625 | 5632 | 12335 | 68478 |
| 0.1.3.3 | 617 | 5089 | 8105 | 38582 |

Uma rodada não demonstra ganho geral nem mede FPS, GPU ou RAM total.

## 0.1.3.3 · primeiro incremento

Base 21885e89, branch dev/0.1.3.3. A publicação continua na 0.1.2. Consulte FASE_3.md para os comandos atuais. As instruções de exportação no histórico não fazem parte desta etapa.

O teste do canal entre os chunks −1 e 0 reproduziu uma fonte imóvel ao salvar antes do primeiro passo. O carregamento agora indexa saídas abertas durante a leitura de fontes no worker. Edições atualizam o índice local e a reativação usa a fila existente. Expansão em 8 passos, pico de 6 células. Retração em 6, pico de 17. Lote de 129 células únicas consumido em dois passos. O formato do chunk permanece igual.

O céu envia 0,14 à meia-noite e o antigo corte abaixo de 2 impedia nascimentos na superfície. F3 combina céu e emissores, e o nascimento consulta as duas contribuições. Tentativas em caverna examinam até 13 alturas por coluna perto do jogador coberto. Cada rodada continua limitada a três tentativas e um nascimento. O teste spawn usa o ciclo do céu e chama a rodada diretamente, sem ovos. A vila da semente 1 tinha quatro pisos desprotegidos na borda do raio de iluminação. A luz artificial passou a contribuir até a distância estritamente inferior a dez blocos. Na repetição, 3.052 pisos elegíveis e nenhum desprotegido.

A espera da montaria no teste agora acompanha a restauração em vez de consultar após 18 quadros. A população tem temporizador de 0,4 s. O teste da praça aguarda o carregamento da população. A ordem das camas no lote espaça partidas em 1,5 s. Esquilos sem toca usam o campo opcional homeless no tipo 5. Colmeias mantêm o tipo 6.

Godot Standard 4.7.2 em Linux headless com dados descartáveis. Importação, lint de 61 scripts e algoritmos passaram. As nove suítes herdadas e as duas novas passaram ao longo das rodadas, com repetição das afetadas. Catálogo com 192 slots e 109 receitas. Últimos resultados de phase3 com 23 verificações, spawn com 7, phase2 com 49 e frontier com 125. Sem validação gráfica ou sonora no Windows.

## Estado da fase 2 · dev/0.1.3.2

Base 5070f4b2 da fase 1. Código em 9e53fbb2. Continuar em dev/0.1.3.3 seguindo [FASE_3.md](FASE_3.md). A publicação continua na 0.1.2. Não houve exportação, ZIP ou atualização de main. O pedido de aprovação do plano em FASE_2.md é histórico.

Godot Standard 4.7.2 Linux headless, importação, lint de 61 scripts sem avisos, algoritmos e nove suítes aprovados nos fontes. A suíte lake esperava a versão anterior. Após atualizar o teste, as seis verificações passaram. O ensopado exigiu a ordem canônica dos IDs. A colisão expôs bloqueios na porta e no trajeto do apicultor. A solução inclui desvio local e replanejamento limitado. O nascimento natural aguarda dados dos chunks vizinhos após a detecção de áreas aparentemente escuras durante o carregamento.

- `actor_contacts.gd` indexa corpos por setores de 2×2. A física usa subpassos. A navegação mantém busca local e fila de planos.
- `village_work.gd` calcula os pontos por lote, usa o turno, um temporizador de ação e o evento de colmeia cheia. world.json preserva village_crops, village_rows e village_bees. O tipo 6 continua com o apiário. Os quadros de tipo 7 não são consumidos.
- Pilhas antigas mantêm o formato de quatro campos. Apenas escudos pintados usam o quinto, RGB8 de 128×128 comprimido. Cache de 16 pinturas. Um mundo criado nos fontes 0.1.3.1 foi reaberto duas vezes com gravação intermediária. Preservou nove nozes, arco com durabilidade 37, mão esquerda ativa e Difícil.
- `local_light` combina céu e emissores locais na tentativa de nascimento e no F3. A luz portátil atualiza parâmetros de material sem refazer malhas. O horizonte permanece separado da simulação com meta gerenciada de 4 GiB.

### Rota de CPU na semente 121126

Raio 8, 1.200 amostras por rodada. Tempos das callbacks em microssegundos. A dispersão dos máximos impede concluir ganho geral. O parâmetro `--fixed-fps 60` só foi usado no benchmark.

| Fontes | Mediana | p95 | p99 | Máximo |
|---|---:|---:|---:|---:|
| 0.1.3.1 A | 363 | 1385 | 4071 | 17376 |
| 0.1.3.2 A | 398 | 1225 | 4278 | 9728 |
| 0.1.3.1 B | 377 | 1528 | 4660 | 13708 |
| 0.1.3.2 B | 369 | 1315 | 4251 | 18300 |

Veja CHECKLIST_DE_BUILD.md e KNOWN_ISSUES.md para os retestes. As seções abaixo registram as etapas anteriores.

## Revisão da fase 1 · b74b41e6

A ponta de dev/0.1.3.1 substitui o primeiro fechamento. Os oito testes nos fontes passaram em Godot Standard 4.7.2, Linux headless, no ritmo normal, com importação, lint e algoritmos. A execução experimental com --fixed-fps 60 antecipou leituras de chunks e áudio e falhou. Usar os comandos das suítes sem essa opção. Sem exportação. O Criativo agora tem 187 entradas. A remoção de teste da Noz retornou erro para o ID 366 e 186 slots. Os scripts de build exigem check_release antes e depois da exportação.

## Transição para 0.1.3.2

Ponto de partida em dev/0.1.3.1, fontes e4848bd. A main continua em 0ef837b. Consultar FASE_2.md. Sem exportação ou publicação de versão.

O vídeo de voo mostrava mudanças de encosta, rio e vegetação durante a chegada de chunks. Nas nove páginas centrais, o horizonte agora amostra cada coluna. O worker reaproveita os pares de altura e bioma ao decidir os troncos na grade de 4 × 4. O gerador local compartilha os critérios e alturas. A primeira exibição espera as seções preenchidas. Uma troca posterior preserva a máscara enquanto há envios. A simulação continua limitada ao raio ativo.

Medição pontual em Linux headless com seed 121126, região (-1,1). O passo anterior de quatro blocos produziu 1.802.136 bytes em cerca de 40 ms. O passo atual de um bloco produziu 10.582.488 bytes em cerca de 324 ms no script de medição. São custos de geração de uma página em CPU. O agendador interrompe o lote após enviar uma página fina. Conferir tempo de quadro em GPU real, memória e giro rápido. O cache segue sob a meta gerenciada de 4 GiB.

IDs 361 e 362 para arco e flecha, ícones 205 e 206 preenchidos ao carregar se vazios. A simulação resolve acerto imediato com obstáculo e mostra o trajeto por tempo limitado. Esqueletos têm 30% de chance por nascimento hostil elegível. Dois postos adicionais por vila das categorias 3 e 4. Cavaleiros preservados. Esquilo é o tipo 11 da fauna. Até três tocas ativas, com uma raiz por chunk indexada no worker. A noz usa o estado interno 102 em uma célula de solo livre sob folhas. Sem inventário próprio, física contínua da noz ou lista crescente. Dentro da toca, a física do esquilo fica desligada até o temporizador de saída.

Godot Standard 4.7.2 Linux headless, importação, lint de 58 scripts sem avisos, algoritmos e oito suítes aprovados nos fontes. Houve falhas intermediárias na referência Ids, atualização repetida do retrato e conferência da noz numa célula invadida pelo teste de água. Corrigimos o preload, a comparação da pose e a separação dos cenários. O teste de catálogo encerra a reprodução antes de sair. Verificações finais sem erros ou avisos nos logs. Não houve teste gráfico, audição real nem novo teste de PCK.

## Terreno, defesa e mobiliário · 0.1.3.1

Atlas compartilhado com mipmaps até nível 5 na amostragem. Custo adicional de 349.524 bytes na imagem. Página (-1,8,1) da seed 121126 com 548.856 bytes de malha antes e depois. O horizonte usa UV.y para o bioma e recebe luz por sinal. A altura opaca em cache orienta o nascimento noturno, com teste de solo e espaço. Oito suítes Linux headless passaram após corrigir o preload de Ids no cavaleiro.

## Cerejeiras e memória · 0.1.3.1

O único item é 91. O catálogo passa a 181 entradas. Ao carregar inventários, baús e alforjes antigos, os itens 92–97 viram 91 com a quantidade original do espaço. O terreno conserva a contagem antiga no próprio byte. Clique e queda natural compartilham o limite inteiro 7.

Os IDs 91 a 97 representam uma a sete pétalas no mesmo plano. A malha usa seis vértices por pétala, rotação determinística e colisão nula. O intervalo continua em 120 segundos. Em 4.096 células candidatas da seed 121126 com bioma e altura fixados, o filtro selecionou 319 árvores antes de considerar terreno e vilas. A geração local e o horizonte compartilham a regra.

Quando a leitura estática é zero ou menor que os dados conhecidos, o F3 exibe o subtotal do horizonte, dos vetores básicos dos chunks e das malhas à espera de envio. O orçamento de descarte compara a maior das leituras com a meta de 4 GiB. As filas atualizam a contagem ao inserir, substituir, enviar ou descartar seções. check_frontier exercita a leitura zero, espaçamento e contagem de pétalas.

## Vilas · revisão da 0.1.3.1

Cada povoado ativo recebe dois cavaleiros adicionais. O índice de moradores por áreas de 8 × 8 blocos muda com posição, visibilidade e remoção. A mudança de célula do zumbi ou a aproximação de moradores invalida o alvo local. Um planejamento de rota por quadro, com prioridade para fuga e defesa. A recuperação após esgotar a vida dura 30 segundos na vila ativa. Horário, vida e combate dos moradores são locais à sessão de simulação.

Estados internos 98–101 representam portas laterais e reutilizam o item 80. Os efeitos de dobradiça e batente são sintetizados na inicialização. Os degraus mantêm o lado alto em −Z. O projeto do prédio adapta o lance e deixa o vão livre. A tabela de armazenamento é compartilhada entre geração e primeira consulta do lote. A entidade de tipo 3 guarda as pilhas, inclusive o inventário vazio. Colocação manual cria uma entidade vazia.

Em Linux headless, check_village_blocks exercita 15 tipos de lote nas quatro direções com dois estilos, subida dos lances, mira curta, acionamento dos efeitos e reabertura do mundo. check_frontier testa distribuição de 16 e 80 destinos e o combate com o jogador parado em Criativo. Na primeira rodada, a mira ignorou o painel dentro da própria célula de origem. A correção permite atingir a parte visível quando a câmera está fora da caixa do painel.

### Correção de renderização · 0.1.3.1

As copas de cerejeira entravam no índice top_hard e o corte da malha simplificada descartava chão e faces sob as folhas. A tabela de folhagem agora alimenta top_soft também para cerejeiras. O carregamento recalcula essas alturas ao ler chunks existentes. O atlas usa 184 para tronco e 185 para folhas. A tela do quadro e a madeira usam materiais sem iluminação de cena, inclusive na restauração. O RGB salvo permanece no formato anterior.

Cinco verificações de check_frontier falharam antes da correção e passaram depois. Cobrem altura e textura da copa, chão sob a copa em seção distinta na borda de chunk negativo e materiais do quadro novo e restaurado. Falta conferir imagem em tela no local da captura.

Branch dev/0.1.3.1 a partir de 0ef837b9. A referência publicada continua na 0.1.2. Aguardar teste do jogador antes de concluir esta etapa. Próximas fases e idiomas em ROADMAP.md.

A mão ativa alterna sem troca de pilhas com Shift + K. K conserva a transferência. As poses usam as mesmas malhas em cache para os dois lados. A câmera inclina em torno do eixo de visão e conserva a origem da mira. A animação atualiza os membros visíveis na câmera atual. A prévia isolada reutiliza o avatar e solicita um quadro ao abrir, girar ou mudar equipamento. O cursor usa eventos do mouse.

Godot Standard 4.7.2 em Linux headless. Importação, lint de 57 scripts, algoritmos e oito suítes nos fontes passaram. check_ai_audio executou 74 verificações. check_release registrou 187 entradas e 102 receitas. A primeira prévia buscava nomes automáticos alterados ao duplicar o avatar. A correção usa a ordem dos filhos. As execuções finais terminaram sem erros ou alertas. Em dados isolados, um mundo criado no PCK 0.1.2 foi aberto duas vezes nos fontes com gravação intermediária. Mão esquerda ativa, seleção de índice 3, durabilidade 42 e pilha de 11 blocos preservadas. A sessão Xorg falhou ao abrir sockets. Faltam revisão visual, áudio audível e FPS em Windows.

## Medições nos fontes

Duas rodadas por revisão. Rota de tools/bench_route.gd com seed 121126, raio 8, 1.200 amostras e --fixed-fps 60. Antes das sondas, o ensaio temporário aguardou 600 quadros com o jogador parado em voo e mediu 10.000 chamadas de player._process(0). A coluna de repouso mede só o controlador. Os tempos da rota abrangem as callbacks de processo em CPU. O p99 variou entre rodadas.

| Revisão | Repouso total (ms) | Mediana (µs) | p95 (µs) | p99 (µs) | Máximo (µs) |
|---|---:|---:|---:|---:|---:|
| 0.1.2 | 69,171 | 422 | 1359 | 4298 | 7098 |
| 0.1.2 | 51,119 | 428 | 1334 | 3242 | 8400 |
| 0.1.3.1 | 36,966 | 422 | 1218 | 4227 | 7771 |
| 0.1.3.1 | 43,419 | 421 | 1205 | 3342 | 7574 |

# Continuidade · Cuboterra 0.1.2 · 13/12/2026

## Fechamento e medições

A base para a etapa seguinte é main, também registrada em release/0.1.2. Godot Standard 4.7.2 em Linux headless. Importação limpa, lint, algoritmos e oito suítes de fontes aprovados. 187 entradas no catálogo e 102 receitas. O teste de compatibilidade criou um mundo no PCK 0.1.1 e o reabriu duas vezes na 0.1.2 com gravação intermediária, preservando geração, bloco de fornalha e gravetos.

- A fila de envio local acorda quando muda a câmera, a projeção, a área carregada ou chegam malhas. O horizonte usa filas separadas de geração e envio. O F3 consulta contadores de chunks e regiões desenhadas.
- simulation_activated e simulation_deactivated atualizam itens e fornalhas por chunk. Fornalhas recebem trabalho ao abrir ou alterar a grade e ao reativar a região. Só as ocupadas continuam no passo de 0,2 s. Água e gravidade usam filas limitadas. Entradas, simulação local, tarefas pendentes, animações e clima continuam ligados ao relógio do jogo.
- A revisão do terreno invalida os resultados de mira, câmera, luz das mãos, contato dos itens em repouso e alcance do ataque dos inimigos. O salvamento usa um índice de chunks modificados e reaproveita o RGB comprimido dos quadros.
- O valor 4 294 967 296 usa int de 64 bits. Os padrões antigos de 96 MiB sem versão e 192 MiB da configuração anterior migram para 4096 MiB. As outras escolhas válidas são mantidas. A revisão carregou os scripts com avisos de divisão inteira e conversão com perda configurados como erros.
- Comparação com a integração cacaf30, uma rodada por PCK, seed 121126. Em repouso com 161 chunks e 74 malhas fora de vista, 3.000 chamadas de VoxelWorld._process(0) consumiram 195,85 ms antes e 3,78 ms depois. Memória estática reportada de aproximadamente 146 MiB nos dois casos. A rota de tools/bench_route.gd usou raio 8, 1.200 amostras e --fixed-fps 60. Tempos das callbacks em µs, sujeitos à variação de carga da máquina.

| PCK | Mediana | p95 | p99 | Máximo |
|---|---:|---:|---:|---:|
| Antes | 465 | 1736 | 3968 | 7050 |
| Final | 423 | 1227 | 3607 | 6640 |

O ensaio mede CPU, sem apresentação gráfica. O primeiro encerramento acelerado acusou duas referências WAV. O benchmark passou a aguardar o misturador em tempo real. A repetição terminou sem avisos.

A versão 0.1.2 está em release/0.1.2. Linha, quadro e pincel usam IDs 358–360 e células 202–204. Entidades tipo 7 guardam RGB comprimido por parede e face. check_frontier testa a pintura e a restauração. Godot 4.7.2 Linux headless, 187 entradas no Criativo. O teste de nuvens foi atualizado de 192 para 320 instâncias.

Ctrl acelera o voo em movimento e ativa braçadas submersas. check_ai_audio passou em Godot 4.7.2 Linux headless.

## Integração de 13/12/2026

Desenvolvimento realizado em dev/0.1.2-ia-som-montaria. O ZIP final inclui o projeto e FINAL_GAME/Cuboterra.pck.

- A tela Jogar abre worlds. O controlador registra o salto e consome o bônus uma vez na descida. mob_feedback.gd controla a queda por tween após died. Dano, saque e remoção lógica ocorrem imediatamente.
- IDs 62–85 representam blocos de vila, 86–90 são estados internos e 91–97 representam pétalas. Carnes cruas 342–349, assadas 350–357. A carne genérica continua válida nos saves. Novas células do atlas foram geradas em tools/gen_assets.py.
- biome_layout 2 ativa regiões de 512 ou 1024 blocos nos mundos novos. A ausência da chave seleciona o layout anterior. Villages.plan usa regiões de 256 blocos, independente do clima. A malha distante inclui representações simplificadas, sem habitantes. Na área ativa, moradores são derivados da seed e do índice do lote. /vila informa a praça da região inicial.
- RegionalWeather mantém período e progresso normalizado. CherryPetals usa o índice da folha inferior por coluna feito durante a geração, raio máximo de 8 chunks, fila de até 8 atualizações por quadro, um timer de despertar e até 96 partículas em MultiMesh. Alturas prontas persistem como blocos, prazos parciais são locais.
- Godot Standard 4.7.2 Linux headless, importação limpa, lint de 55 scripts e selftest_algorithms passaram. Oito suítes nos fontes e no PCK sem falhas. check_frontier teve 40 verificações, check_village_blocks 35, check_weather 11, check_ai_audio 62, check_ecology 27, check_demo 30, check_lake 6. check_release registrou 184 entradas e 99 receitas. O teste de teto foi recalibrado para o cavalo menor. O teste das pétalas avançou o relógio e chamou a atualização por coluna. A tentativa de abrir Xorg falhou ao iniciar o servidor de vídeo. A oclusão dos astros, a qualidade gráfica e o desempenho real ainda precisam de revisão visual.

Shift + clique usa _shift_stack somente nos 36 espaços pessoais. A tecla K chama _switch_hand. A restauração de saves usa set_active_hand sem mover pilhas. A suíte check_ai_audio cobre ida, uso, volta e troca com as duas mãos ocupadas.

## Revisão de pausa e fauna

A revisão atual substitui o comportamento anterior de Esc no Criativo. check_ecology testa pausa e retomada. check_ai_audio simula cliques nas dez espécies, mede fuga do cavalo e captura PCM de reação da ovelha. O ZIP completo inclui os fontes e o PCK.


## Instruções históricas da transição da 0.1.2

> Continue o Cuboterra no repositório privado akumazou-builds/cuboterra. Use main como base e confira release/0.1.2. Leia AGENTS.md, PROJECT_STATE.md, README.md, CHANGELOG.md, KNOWN_ISSUES.md e ROADMAP.md. A base é Godot Standard 4.7.2, voxel original em português. Preserve a malha, horizonte em RAM, simulação local e comportamento por eventos. A prioridade para os vídeos é validar Windows, áudio real, estabilidade de quadro e o ciclo completo das colmeias. Não recomece o projeto nem restaure decisões antigas de pulo. Verifique cada item no Criativo antes de finalizar uma build. Registre o que foi testado e o que ficou pendente.

O Git guarda fontes e ferramentas. O ZIP da 0.1.2 inclui os fontes e FINAL_GAME/Cuboterra.pck. Consulte [jogabilidade](README.md), [mudanças](CHANGELOG.md), [pendências](KNOWN_ISSUES.md) e [plano](ROADMAP.md). O pacote foi testado em Linux. Ainda falta homologar a demonstração em Windows.

## Arquitetura

- project.godot usa GL Compatibility. scenes/main_menu.tscn inicia a sessão, scenes/game_world.tscn e scripts/core/game_world.gd coordenam jogador, mundo, entidades, tempo, UI e persistência. Autoloads Settings, SaveManager, Game e Sfx centralizam opções, saves, transições e áudio.
- scripts/core/save_manager.gd e scripts/voxel/chunk_storage.gd gravam em user://worlds/<id>/ com escrita atômica. world.json tem fallback .bak, chunks/*.chk guarda terreno e entities.json inclui baús, fornalhas, fauna e apiários. Tipo 6 guarda bloco original, nível e hóspedes com prazo em tempo de jogo. Opções em user://settings.cfg. Faça cópias antes de migrar.
- scripts/core/ids.gd mantém blocos em bytes e itens a partir de 256. block_database.gd e item_database.gd alimentam o catálogo. Estados de água e partes internas não equivalem a itens extras. Camadas 42–45 são selecionáveis. Cimento e concreto usam 57–58, colmeia, ninho e cheio 59–61, ovos 328–337 e utensílios e produtos apícolas 338–341.
- scripts/player separa movimento, interação e pilhas. scripts/systems/crafting_system.gd contém grades, combinações e fundição. scripts/ui/inventory_ui.gd reutiliza a paleta e calcula sugestões ao consultar a estante. slot_view.gd apresenta pilhas. HUD, chat e menus ficam em scripts/ui.
- tools/gen_assets.py gera atlas de 512 px com 16×16 células de 32 px e representação embutida em atlas_data.gd. Sfx usa scripts/audio. Consulte LICENSES.txt e assets/audio para gravações de 0 A.D., adaptações e som de abelha. Parte dos efeitos é sintetizada.

## Desempenho e decisões preservadas

- scripts/voxel/voxel_world.gd gerencia chunks 16×128×16 com oito seções. Distância ativa 2–16 controla física, edição, drops e criaturas. Halo adicional para vizinhos, descarte mais afastado para evitar oscilação. gen_job e mesh_job trabalham em WorkerThreadPool, resultados voltam para aplicação na thread principal. Velocidade de geração e raio ativo são independentes.
- chunk_priority.gd usa níveis 1–6, com 6 mais próximo. Uma amostra por segundo da posição mundial alimenta janela de 60 s. Tendência horizontal favorece chunks adiante, vertical influencia a ordem das seções. Não percorra todas as entidades para isso.
- distant_surface.gd usa regiões de 256 blocos com passos 4/8/16/32, cache em RAM e envio de superfícies visíveis à GPU. Sem névoa para mascarar a distância. Cache ajustável de 24 a 4096 MiB. Meta de 4 GiB para a memória monitorada pelo motor. GPU continua desenhando. Nuvens agrupadas em MultiMesh de 320 instâncias.
- A reativação evitou reler todo o volume usando índices de blocos instáveis, bordas molhadas, flores e colmeias. Retomada com orçamento de cerca de 400 µs. Filas de gravidade e água têm limites de trabalho. Física, clima, som e fornalhas ainda usam atualizações temporais. Evite novas sondagens globais.
- mob_navigation.gd usa busca A* local limitada com preferência por piso seco e seguro. mob_manager.gd, mob.gd e animal.gd separam criação, alvo e movimento. apiary.gd usa índices próximos e temporizador único por colmeia ocupada. Até três hóspedes, 12 s por visita, cinco entregas. A coleta restaura o tipo original.
- A última decisão substitui queda fixa e pulo longo. Subida nominal de 1,252 bloco em 0,30 s, queda acelerada com arrasto. Andar 3,2, correr 5 e salto correndo 5,3 blocos/s. Mão não preferida causa 70% do dano, com recarga de 1 s para espada, 1,7 para machado, 1,1 para picareta e 0,8 para pá.
- Tulameenita protege entre ferro e diamante, tem maior durabilidade que diamante e multiplicador de encantabilidade 1,30. Deborita é o topo da progressão. Cavalos adultos correm de 7 a 15 blocos/s e saltam de 1,6 a 6. Herança pela média mais 0,5 com limites. Sorteio único de anão 1/512 no nascimento, velocidade 16,5. Neve é clima, ID de bioma antigo reservado.

## Histórico da primeira etapa 0.1.2

- Áudio e IA em scripts/audio/audio_manager.gd, scripts/systems/animal.gd, mob.gd e mob_navigation.gd. Oito vozes espaciais identificadas por instância, com substituição da voz de repouso ao receber dano. tools/gen_reactions.py usa NumPy e FFmpeg para gerar nove arquivos Ogg fora do jogo. Licenças em LICENSES.txt.
- A fuga usa o mesmo limite de 100 expansões locais. A simulação, o horizonte em RAM, o atlas e a física do salto a pé continuam separados do controle da montaria.
- E abre a mochila em game_world.gd. MODE_MOUNT exibe a mesma grade pessoal e o array cargo da montaria. O tipo 5 em entities.json aceita cargo opcional com nove pilhas no formato de Inventory.pack_slot. Saves anteriores começam com alforjes vazios. Não grave mundos da 0.1.2 em versões anteriores.
- Godot Standard 4.7.2, Linux headless, diretórios de dados isolados. Importação limpa, lint de 48 scripts, selftest_algorithms.py e as cinco suítes passaram nos fontes e no PCK exportado. As quatro suítes anteriores mantiveram os resultados abaixo. A primeira tentativa do teste novo falhou ao pré-carregar mob.gd antes dos autoloads. O teste agora carrega o script após a inicialização.
- check_ai_audio.gd passou em 41 verificações em cada execução. Inclui ações simuladas diante de três blocos, reação dos dez tipos de criaturas e do zumbi, sinal PCM da ovelha no SFX (pico 0,5562), fuga lateral de vaca e cavalo, sela, A/D, teto baixo, degrau, mochila e alforjes juntos, transferência, reabertura e queda da carga com atributos. A presença do nó da sela foi verificada por código. A sessão gráfica não abriu neste ambiente. Sem validação humana, de timbre, de FPS ou de Windows.
- O ZIP completo inclui o projeto e FINAL_GAME/Cuboterra.pck.

## Testes da entrega 0.1.1

Linux, Godot 4.7.2 Standard, execução headless em dados isolados, fonte e PCK. Cada linha abaixo passou nos dois. Os scripts externos do PCK exercitam o jogo empacotado.

| Script em tools | Evidência e limites |
|---|---|
| check_release.gd | 137 entradas criativas, ícones não vazios, camadas, rocha matriz, 75 receitas estáticas, ligas e Proteção com desgaste. Não prova o uso manual de cada item. |
| check_demo.gd | 30 verificações de desvio de vaca e zumbi, reprodução e corações, quedas e concreto, tecla 2, atributos, catálogo, nuvens e carregamento de sons. |
| check_lake.gd | 6 verificações incluindo ovo de Ness, deslocamento aquático, três pulos espontâneos de coelho, margem elevada de um bloco e sinal PCM com pico próximo de 0,381. Não avalia o timbre ouvido. |
| check_ecology.gd | 26 verificações de voo, fuga e voz, combate recíproco, Criativo, Esc, gráficos, estante e apiário. Uma abelha buscou flor e entrou sozinha. A visita persistiu ao reabrir. Para cinco entregas e duas coletas foram usados prazos acelerados e chamadas diretas. |

Analisador Python em 48 scripts sem erros ou avisos após corrigir reconhecimento de sintaxe. selftest_algorithms.py passou. Inspeção gráfica parcial em Linux com renderização por software durante o desenvolvimento. Não houve sessão humana completa em Windows. Veja ROADMAP.md para testes faltantes.

### Reprodução em Bash na raiz, com dados descartáveis

```bash
set -e
export XDG_DATA_HOME="$(mktemp -d)"
godot --headless --editor --import --quit
python3 tools/lint_gd.py
python3 tools/selftest_algorithms.py
godot --headless --export-pack "Windows Desktop" FINAL_GAME/Cuboterra.pck
for suite in release demo lake ecology ai_audio weather village_blocks frontier; do
  godot --headless --script "res://tools/check_$suite.gd"
  godot --headless --main-pack FINAL_GAME/Cuboterra.pck --script "$PWD/tools/check_$suite.gd"
done
godot --headless --script res://tools/bench_activation.gd
godot --headless --fixed-fps 60 --script res://tools/bench_route.gd
```

### Medições de CPU

Comparação local sequencial com cópia anterior de revisão, seed 121126, raio 8. Uma rodada por cenário, sem medição de GPU, apresentação, FPS real ou RAM total. A cópia anterior não foi identificada como um commit específico.

| Cenário em ms | Anterior | 0.1.1 |
|---|---:|---:|
| Reativação, mediana de 22 travessias em 2.200 amostras pré-geradas | 301,061 | 0,922 |
| Reativação p95 | 304,644 | 1,195 |
| Rota com 1.200 amostras após aquecimento, mediana das callbacks | 0,329 | 0,320 |
| Rota p95 | 1,520 | 1,437 |
| Rota p99 | 204,229 | 2,809 |
| Rota máxima | 307,964 | 7,112 |

A rota desloca o jogador artificialmente com tempo fixo e reserva tempo aos workers. Não extrapolar o ganho para o jogo completo. Avisos de encerramento documentados em KNOWN_ISSUES.md.
