# Verificações da build

## 0.1.5 · Montagem de geradores elétricos

- Validar as quatro orientações, a área de 7 × 7 da eólica, três pás, bloqueio/desbloqueio, retorno de itens pagos e persistência: check_energy_assembly.gd, check_energy_parts_interaction.gd, check_energy_models.gd, check_energy_sources.gd e check_energy_world.gd.
- Validar corrente/rotação em roda isolada, bloqueio e retorno do fluxo, opções de ondas/qualidade do shader e animação mecânica independentes (`check_hydro_water_visual.gd`, testes Web de splash).
- Na Web, testar receitas/catálogo, geometria e fontes com toda a suíte Node; compilar HTML PC/iPhone iguais. Verificar fiação/lâmpada, farol, água e saves anteriores.
- [Resultados](REGRESSAO_0.1.5_MONTAGEM_ELETRICA.md).

## 0.1.5 · Água corrente e geração hidráulica

- Executar tools/check_water_hydro_regression.gd, tools/check_water_rivers.gd, tools/check_silent_lake_water.gd, tools/check_energy_sources.gd e tools/check_energy_grid.gd em perfil temporário.
- Na Web, executar node --test tests/*.test.mjs dentro de web e recompilar os HTML PC e iPhone; conferir igualdade de arquivos. Validar barragem, duas fontes, água parada, divisão de chunk e recarga antes de publicar.
- [Resultados](REGRESSAO_0.1.5_AGUA_HIDRO.md).

## Eletricidade da 0.1.5

- Conferir na exportação os JSON de energia e do farol, a leitura do medidor e a aparência das cinco funções.
- Executar `check_energy_grid.gd`, `check_energy_sources.gd`, `check_energy_world.gd`, `check_circuit_visual.gd`, `check_weather.gd` e `check_windmills.gd` em perfis temporários. Exercitar a receita, o vento coberto, a água parada, a reserva, o corte com lingote, a recarga e a quebra entre chunks.
- Na Web, conferir os dois HTML, a validação de saves, a água recolhida e a chave com `check-energy.cjs`. Repetir `check-windmill.cjs` com `--farol` e `--fios` e verificar o toque em ambas as orientações.
- [Resultados](REGRESSAO_0.1.5_ELETRICIDADE.md).

## 0.1.5 · Fios do Farol da Sakura

- [x] Verificar o corte da coluna, a parede após o corte e a reconexão no Godot, Edge e WebKit. Conferir o movimento na enseada com horizonte de 32 e 256 chunks. [Relatório](REGRESSAO_0.1.5_FIOS.md).
- [ ] Conferir em iPhone físico e LAN entre máquinas.

## 0.1.5 · Horizonte em blocos na Web

- [x] Comparar com a paisagem da Brisa, testar biomas 32 e 64, extremos do horizonte, movimento pela borda, perfil descartável com toque, rotação do celular, recarga, inventário e F3 + A. [Medições](REGRESSAO_0.1.5_RELEVO.md).
- [ ] Medir o Safari no aparelho físico.

## 0.1.5 · Farol da Sakura e pás de moinho · 31/12/2026

- [x] Gerar a planta e o ícone, conferir o ID 439, receita unitária e montagem nas quatro orientações. Testar recarga com três, ativação com quatro, recusa da quinta e devolução.
- [x] Abrir o circuito, observar a parada, salvar, recarregar e religar. Interromper o condutor superior e repor o módulo. Conferir as baterias e fontes.
- [x] Importar, exportar e iniciar o Windows sem janela. Repetir os testes do farol, moinho e Brisa sobre o pacote exportado. Conferir criação, inventário, combate, fauna, receitas e recarga em perfis temporários.
- [x] Conferir as capturas em OpenGL, Vulkan, Edge e WebKit. Medir a rota curta e documentar as travadas.
- [x] Executar os 90 testes Node, testar mouse, toque e rotação. Conferir o mesmo HTML nos dois pacotes publicados, versão 8.
- [ ] Testar em um iPhone físico e em LAN entre dois PCs. [Relatório e limitações](REGRESSAO_0.1.5_FAROL.md).

## 0.1.5 · Visibilidade nas cavernas

- [x] Sala fechada, túnel de um bloco, vidro, água, folhas, remoção e reposição de parede. Conferir que o material da parede continua visível.
- [x] Teclas F3 + A, colisão enquanto a malha é refeita e proteção contra repetição.
- [x] Rota 121126 com perfil temporário, sem foco e com tempo máximo. Conferir OpenGL, Vulkan com ray query e WebGL separadamente.
- [x] Comparar quads e materiais da Web, recarregar pelo toque, verificar o painel em duas orientações e conferir o HTML dos dois sites.
- [ ] Safari físico, LAN entre PCs e sessões longas de desempenho. [Relatório](REGRESSAO_0.1.5_VISIBILIDADE.md).

## 0.1.5 · Moinho das Flores · 30/12/2026

- [x] Comparar os 602 blocos com a seed 121126 e verificar as quatro orientações, o espaço das pás e a casa vizinha.
- [x] Verificar a passagem dos moradores pelo segundo piso em quatro fachadas e dois estilos.
- [x] Fabricar, bloquear sem consumir, colocar, salvar, reabrir, desmontar por uma peça lateral e reabrir no pacote Windows.
- [x] Conferir as capturas OpenGL, o toque no WebKit emulado, o teclado no Edge e os dois pacotes publicados.
- [ ] Repetir em Safari físico, fazer medições de desempenho e testar LAN entre PCs. [Relatório](REGRESSAO_0.1.5_TORRE.md).

## 0.1.5 · Forno e Moinho · 30/12/2026

- [x] Conferir o atlas, os 348 itens, as 231 receitas e a geometria das quatro posições de mão.
- [x] Verificar a volta das pás, os blocos da casa, a horta no Mundo Vivo e a bancada da vila clássica.
- [x] Fabricar e colocar em perfil de Sobrevivência, testar bloqueio, salvar, reabrir, quebrar e reabrir de novo.
- [x] Executar o Windows exportado sem janela e exercitar seu pacote com Brisa e moinho. Conferir as capturas em OpenGL.
- [x] Conferir Edge e WebKit emulado, Criativo, rotação do aparelho, toque, colocação, recarga e igualdade dos HTMLs.
- [ ] Safari físico e LAN entre máquinas. [Resultados](REGRESSAO_0.1.5_MOINHO.md).

## 0.1.5 - Configuração e reset Web - 30/12/2026

- [x] Conferir controles autênticos de distância ativa, horizonte, shader, gráfico e efeitos no painel Mundo antes da criação e nas abas individuais, sem duplicar os IDs nem alterar o funcionamento.
- [x] Executar a suíte Node: 82/82 passaram.
- [x] Executar `check-world-reset.cjs` no Edge e WebKit emulado: criação, cancelamento, reset confirmado, recarga e preservação byte a byte dos outros mundos e preferências; retrato e paisagem.
- [x] Conferir páginas idênticas: SHA-256 `C1803A4DC312BE51EC69D7DD655EFB552E7AC927F15933BA25CA233BC9386F4F`.
- [ ] Verificar Safari físico. Fechar abas concorrentes da mesma partida antes do reset; a sincronização entre documentos ativos não foi validada.

## 0.1.5 — Polimento Web e iPhone — 30/12/2026

- [x] Testar faces adjacentes do vidro, lote transparente e transporte da nova malha; medir contraste de superfícies atrás do vidro com contexto descartável em Edge headless e WebKit emulado.
- [x] Conferir a geometria completa do giro do moinho, a horta, o acesso e os registros de trigo e frutos. Verificar os modelos de tortas que vieram do Godot, receitas e fome em testes automatizados.
- [x] Conferir dano e recuperação por mão, com arco inalterado. Executar a suíte Node: 77/77 passaram.
- [x] Compilar as duas páginas e conferir que os bytes são iguais — SHA-256 `B5AB58B8FF5EFF48F25AB64E05412297ADDC409DC2058E2A896012A48E97E41C`.
- [x] Verificar no Edge e no WebKit emulado o botão real do sino, festa, escudo, flecha de 12 para 11, troca de mão, recarga sem replay e prioridade da chave sem gastar flecha.
- [x] Rodar `check-phone.cjs`: WebKit emulado passou toque, inventário, guia, salvamento/recarga, retrato e paisagem, sem erros de página.
- [ ] Testar Safari físico, áudio, aquecimento e uso prolongado; não confundir essas etapas com os resultados acima.
- [ ] Validar fisicamente os modelos e versões nativas. Um moinho fabricável continua fora desta correção.

## 0.1.5 · Vigília dos Sete · 30/12/2026

- [x] Conferir o caminho de ida e volta, os seis selos, o pórtico, a volta depois da recarga e o sino. Confirmar que o botão exige a praça e que a repetição não altera a coleção.
- [x] Conferir a equivalência do recorte de horizonte em 49.440 posições, os 347 itens do Criativo e as 230 receitas estáticas.
- [x] Testar as duas páginas com teclado e toque. Conferir arco com escudo, mão ativa, chave, inventário, carga, rotação e igualdade dos arquivos.
- [x] Exportar Windows, iniciar o executável em perfil descartável e verificar o pacote com Brisa, Impulso, Rota das Lanternas, caminho da galeria e horizonte.
- [x] Rodar anfitrião e visitante separados em 127.0.0.1 e comparar os arquivos de controle antes e depois.
- [ ] Validar sessão em dois PCs, jogo prolongado, Safari físico e escuta em caixas e fones.

[Resultados e limitações da rodada](REGRESSAO_0.1.5_VIGILIA.md)

## 0.1.5 · Toque e câmera · 30/12/2026

- Para toda mudança no site, compilar as duas páginas com o mesmo comando e comparar os hashes de web/dist/index.html e web/dist/iphone.html. Com Playwright e WebKit disponíveis, executar também `pnpm run test:phone` em web. Seguir as [instruções da Web](web/README.md).
- Conferir os controles de computador e de toque, inclusive giro de tela, corrida, salto, cancelamento de gesto, defesa, mochila, diário, salvar e recarregar. Registrar o aparelho real ou o perfil de emulação e o raio de cada medição.
- Se mudar o clima regional ou a seed, gerar novamente web/src/forecast.json com tools/export_web_weather.gd e verificar as transições.
- [Rodada local concluída](REGRESSAO_0.1.5_TOQUE.md) com 59 testes Node, WebKit, Edge e três verificações headless no Godot. Safari físico e LAN em dois PCs pendentes.

## 0.1.5 · Caminho de Volta · 29/12/2026

- [x] Seguir a seta em Sobrevivência da clareira até a chave e voltar à praça. Verificar o desligamento automático e a ausência de selos novos.
- [x] Reabrir o Jardim restaurado, voltar a pé pelo atalho e conferir os seis selos.
- [x] Percorrer a espiral e a margem do lago na Web com biomas de 32 e 64 chunks. Testar a volta a pedestais pendentes.
- [x] Conferir troca, desligamento, salvamento e recarga no Edge, com perfil temporário.
- [x] Separar o mapa antigo no teste da seed 1557406479 e repetir a entrada física na mina.
- [x] Repetir Brisa, Impulso e a rota da galeria no pacote exportado, além de iniciar o executável.
- [x] Medir as vistas de referência em OpenGL, Vulkan com ray query e Edge.
- [x] Vencer os sete guardiões, registrar seis selos e reabrir o pórtico no teste do gerador antigo em Pacífico.
- [ ] Repetir a campanha antiga completa em Normal com os encontros aleatórios.
- [ ] Fazer uma travessia humana completa em dois computadores.

[Registro da entrega](REGRESSAO_0.1.5_VOLTA.md)

## 0.1.5 · Impulso e mineração · 29/12/2026

- [x] Verificar em mundos descartáveis caminhada, corrida com Ctrl, quatro blocos vazios, saída tardia, antecipação e sequência.
- [x] Medir as duas pontas em sete materiais nas duas mãos e câmeras. Capturar o golpe pela mira e de perfil.
- [x] Comprar melhorias, rejeitar nível inválido, medir quebra, soltar, recolher e reabrir a partida com a mesma ferramenta.
- [x] Reexportar o catálogo Web, executar a suíte do Node, abrir o HTML no Edge, encantar e minerar.
- [x] Conferir os sete confrontos com atalhos, inventário, IA, fauna, salvamento, leitura e as vistas de desempenho.
- [ ] Revalidar a descida do roteiro legado na seed 1557406479, LAN física e Safari.
- [Relatório](REGRESSAO_0.1.5_IMPULSO.md)

## 0.1.5 · Diário da Descida · 29/12/2026

- [x] Conferir as duas abas, os sete retratos, os dois sentidos do botão de guia e a recompensa da superfície sem duplicação.
- [x] Testar os sete encontros no mesmo mundo descartável, mochila cheia, recarga do selo pendente, pedestais, seis selos, ritual, vitória e recarga do pórtico.
- [x] Testar os marcos da espiral nos dois tamanhos de bioma e o diário do Edge com uma recompensa pendente.
- [x] Instrumentar o horizonte antes e depois da mudança e conferir animação, inventário, IA, fauna, salvamento e recarga.
- [ ] Conferir travessia humana, escuta, memória total da GPU e multiplayer em dois computadores.

[Relatório da descida](REGRESSAO_0.1.5_DIARIO.md).

## 0.1.5 · Horizonte e arco · 29/12/2026

- [x] Conferir a criação em 32 e 64, o alcance em 32, 137 e 256, as bordas e 18 hashes compartilhados de colunas completas.
- [x] Testar o arco nas duas mãos, cancelamento, munição, dano, bloqueio por parede e retorno ao repouso.
- [x] Validar inventário, fauna, balão, criação, salvamento e recarga em perfis descartáveis. Validar a criação Web em espaço livre e a persistência de 64 e 256.
- [x] Exportar Windows e Web. Iniciar o executável em modo headless e testar o pacote. Conferir capturas reais e separar OpenGL, Vulkan RT e Edge.
- [ ] Validar travessia em movimento com 200 FPS sustentados, LAN em dois PCs e sessão humana longa.

[Relatório e medições](REGRESSAO_0.1.5_HORIZONTE_ARCO.md).

## 0.1.5 · Fase 3 · Jogador e equipamento

- [x] Auditar ambas as mãos, as três câmeras, os 347 IDs do criativo e os 28 materiais de armadura.
- [x] Verificar perfil, pintura, nado, arco, escudo, espada, inventário, fauna e recarga em diretórios descartáveis.
- [x] Regenerar o catálogo Web, checar índices e poses e conferir no Edge as duas mãos, o conjunto de ferro, F5 e a recarga.
- [x] Medir a rota de 16 chunks com o mesmo FOV e distinguir OpenGL, Vulkan RT e navegador.
- [ ] Validar a partida em LAN entre dois computadores e os picos em travessias longas.

## 0.1.5 · Horizonte e aldeia

- [x] Alternar o horizonte, reabrir configurações, conferir duas câmeras e medir com 16 chunks ativos.
- [x] Verificar consumo no Criativo, reserva, chama, pouso, coelhos, quatro comerciantes e peças orientadas.
- [x] Validar a exportação com os dois modelos compartilhados e as 78 verificações da Brisa. Executar 39 testes Web.
- [ ] Medir percurso longo em movimento, escutar os efeitos e testar LAN entre dois PCs. [Relatório](REGRESSAO_0.1.5_64_CHUNKS.md).

## 0.1.5 · Fase 2 integrada · 28/12/2026

- [x] Parear 64 amostras completas de terreno. Atravessar as seis alas sem voo e testar os sete encontros e o ritual em um único mundo.
- [x] Verificar inventário, ovos, animais, ciclo do balão, voo e recarga do pórtico. Executar os 37 testes da Web.
- [x] Medir raios que atingem materiais fora da câmera no Vulkan da RX 7600. Manter o shader de auditoria fora da distribuição.
- [x] Conferir capturas das três densidades na Web, Brocaço, ferro, ouro, deborita e arco no Godot. Testar porta, selo e recarga com o pacote do executável.
- [x] Conectar host e convidado em dois processos no mesmo PC. Verificar os oito arquivos de controle.
- [ ] Conferir escuta, exploração prolongada e LAN entre dois PCs. [Evidências da build](REGRESSAO_0.1.5_INTEGRADA.md).


## 0.1.5 · O que espreita abaixo de nós? · Prévia 1 · 27/12/2026

- [x] Conferir 24 amostras de terreno nos dois motores, 347 entradas, 230 receitas e as 366 células do atlas em 64, 32 e 16 px.
- [x] Exercitar mundos temporários, inventário, combate, ovos, fauna, áudio por evento, gravação e recarga. Testar HTML independente e pacote Windows.
- [x] Medir a rota da Brisa em OpenGL, Vulkan com ray query e Edge. Registrar memória, P95 e picos. Testar dois processos em 127.0.0.1.
- [ ] Validar som em caixas e fones, jogo prolongado e LAN em dois PCs. [Evidências](REGRESSAO_0.1.5.md).

## Brisa · 27/12/2026

- [x] Recriar o atlas e verificar as reduções de 64 para 32 e 16, as 347 entradas e o contrato de IDs.
- [x] Exercitar uso dos ovos, persistência, nado, filhotes, voo e pouso, proteção, roupa, corrente, fios e esquilos em perfis de teste.
- [x] Conferir o gerador com 23 amostras pareadas, o HTML em Edge e o pacote Windows com Godot 4.8.
- [x] Medir as três vistas OpenGL com 16 chunks e conferir a consulta de raios Vulkan na RX 7600.
- [ ] Retestar a captura original do jogador no mesmo save, uma sessão longa, monitores e dois PCs. Ver [regressão da Brisa](REGRESSAO_0.1.4_BRISA.md).

## Bosques e Forja · 26/12/2026

- [x] Gerar o atlas, verificar as reduções e conferir os 340 slots em galeria, com teste da busca do leite e da categoria de ovos.
- [x] Verificar pacote Windows e HTML independente. Comparar 23 amostras do mundo, a luz e os formatos das ferramentas.
- [ ] Repetir [rota prolongada e multiplayer](REGRESSAO_0.1.4_BOSQUES.md) em dois PCs.

## Enseada · 26/12/2026

- [x] Executar `check_input_014.gd`, `check_texture_sizes.gd`, `check_release.gd`, `check_market.gd` e `check_lantern_trail.gd` no pacote Windows em perfis descartáveis.
- [x] Conferir monitor, arraste manual, tela cheia, resolução e opções comuns. Trocar 16, 32 e 64 px e confirmar restauração.
- [x] Abrir a compilação independente do Edge. Dividir uma pilha, arrastar, transferir, fundir, reabrir baú e fornalha e conferir três observações.
- [x] Repetir a LAN local com reinício e convidado novo.
- [ ] Repetir a troca de texturas com os três monitores ativos ao mesmo tempo na build final. Testar DPI misto, Radmin em dois PCs e desempenho prolongado conforme o [roteiro](REGRESSAO_0.1.4_ENSEADA.md).

## Rota das Lanternas · 26/12/2026

- [x] Revisar [cenários e resultados](REGRESSAO_0.1.4.md) com mundos temporários. Comparar 23 amostras do gerador nos dois motores.
- [x] Executar `tools/check_lantern_trail.gd` com o pacote Windows. Verificar diário, cancelamento de consumo e persistência da recompensa após duas reaberturas.
- [x] Abrir o HTML independente no Edge, percorrer as três paradas, resgatar, recarregar e conferir os quatro idiomas.
- [ ] Testar Radmin entre PCs e executar a comparação prolongada com 16 chunks.

O teste tools/check_radmin_detection.gd com -- --require-adapter passou no Windows com um adaptador 26.x ativo. Para um computador sem Radmin, omita o argumento. A verificação não entra em uma sala.

Verificado no Edge o inventário de 41 espaços, a troca da tocha e a recarga da mina. No Windows, a luz portátil foi conferida com mão vazia, minério e tocha. Faltam testes longos de combate e de trajetória na feira.

## 0.1.4 · Godot

- [x] Abrir o executável exportado em perfil descartável com `--headless`. Conferir a planta e as ofertas no pacote com `tools/check_market.gd`, além das 340 entradas do Criativo e 229 receitas em `tools/check_release.gd`.
- [x] Conferir estoque, saldo, mochila cheia, desbloqueio, reposição e serialização dos dados dos três moradores.
- [x] Executar `tools/check_ai_audio.gd` com o cobre na mão. Conferir acesso a bancada, baú e fornalha, mira, golpe, mochila com alforjes e sinal PCM no barramento SFX. A escuta humana segue pendente.
- [x] Exercitar a troca de idioma na interface e na partida e negociar duas vezes com a Iara em espanhol.

- [x] Comparar o gerador com o da web na seed 121126, raio 16.
- [x] Verificar edição, colisão, gravação e leitura nos limites e nas emendas verticais.
- [x] Abrir um mundo normal, conferir os quatro locais e a noite, medir em OpenGL e em Vulkan com e sem sombras por raios. [Resultados](MUNDO_VIVO.md).
- [ ] Testar uma sessão humana prolongada com áudio e o ciclo de retomada após trocar de driver.

## 0.1.4 · protótipo web

- [x] Executar os 23 testes de terreno, malhas, comércio, exploração e inventário e gerar o HTML com os recursos locais.
- [x] Abrir o HTML offline no Edge, mudar para espanhol, visitar a vila, comprar duas vezes, conferir o saldo e selecionar o material com B.
- [x] Testar em arquivo local e por HTTP no Edge com perfil descartável, verificar controles e inspecionar as capturas.
- [x] Conferir geometria e contagens por quadro no [teste comparativo](web/README.md). Medir o mundo novo separadamente.
- [ ] Validar com um jogador, experimentar outros navegadores e medir uma rota longa com geração em movimento.
- [ ] Para distribuição web, usar só o HTML gerado do jogo, preservando créditos. Excluir as cópias de diagnóstico e perfis de teste.

## Vista aérea e prioridade do terreno

- [x] Conferir a fila em caminhada de costas, parada, voo, subida, descida e teletransporte.
- [x] Comparar a seleção com o campo de visão completo ao girar, mudar o FOV e receber edições.
- [x] Conferir os dois formatos de mundo, a transição entre malhas e a cobertura do horizonte.
- [x] Comparar a imagem em dois ângulos na rodada curta de `863e02f`, a 16 chunks.
- [x] Medir CPU e GPU na cena aérea dos fontes de `402d889`, incluindo o contador 3D do processo no Windows.
- [x] Compilar 630 scripts, exportar o Windows x64, verificar os 340 itens do Criativo e as 229 receitas estáticas no pacote e iniciar o executável por 30 quadros sem janela.
- [ ] Medir a versão final em voo, em giro e ao caminhar sob as copas em partida prolongada.

## Polimento da 0.1.3.9

- [x] Importar no Godot 4.8 e compilar os 630 scripts de jogo e ferramentas.
- [x] Validar a paleta, os IDs, as receitas e a carga dos alforjes. Conferir os avisos de ataque e a retomada dos duelos.
- [x] Exportar o executável x64, auditar os dados incorporados e iniciar sem janela por 30 quadros.
- [ ] Conferir em partida as duas mãos, as câmeras, a leitura do HUD em quatro idiomas e a mochila com alforjes ao pressionar E.
- [x] Medir FPS com renderização real, câmera parada e em giro, na [comparação com a 0.1.2](DESEMPENHO_0.1.3.9.md).
- [ ] Ouvir o áudio, medir fluidez em uma partida longa em tela cheia e testar uma sala entre dois computadores.

[Revisão da 0.1.3.9](REVISAO_0.1.3.9.md) com os resultados detalhados.

## Comandos solo

- [x] Recarregar o catálogo interno sem executar rotinas ou cancelar agendamentos.
- [x] Consultar perfil público da Mojang em Godot por HTTPS e conferir limites, cancelamento e bloqueio da consulta na LAN e em rotinas.
- [x] Exercitar `/clone replace` com blocos simples, ar, proteção e reversão.
- [x] Abrir e cancelar `/publish` sem iniciar o servidor. Após confirmar, verificar terreno salvo, reabertura da sala e isolamento do save solo e do convidado com `tools/check_current_publish.sh`.
- [x] Gravar uma linha do tempo do Godot com `/jfr`, verificar a pausa, o limite de 20 s e a separação do relatório `/perf` em perfil descartável.
- [ ] Confirmar o salvamento do relatório mais recente de `/jfr` no Windows.

- [x] Verificar cópia seletiva, contornos, interrupções, proteção de murais e reabertura dos blocos clonados.

- [x] Conferir XP no chat, extração válida, combate, HUD e reabertura depois da morte.

- [x] Rodar testes de chat, efeitos, encantamentos, invocação, placar, regras, inventário e renascimento em perfis descartáveis.
- [ ] Repetir HUD de títulos, placar e barras no Windows.


## Mira e Espectador

- [x] Validar o clique do meio e o giro da roda separadamente no motor.
- [x] Criar, atravessar parede e reabrir mundo Espectador sem interações.
- [ ] Repetir com mouse e teclado reais em janela no Windows.

## Idiomas

- [x] Conferir quatro idiomas, inglês inicial, fallback, textos formatados e reabertura do perfil.
- [x] Verificar a cobertura de glifos do catálogo chinês e inclusão no pacote exportado.
- [ ] Conferir os menus em janela no Windows nas escalas suportadas e com nomes longos.
- [ ] Cobrir inventário, receitas, HUD e diálogos antes de fechar a fase 9.

## Transporte solo

- [x] Testar trilho em curva, passagem de chunk, carrinho montado, embarque no barco por contato e reabertura.
- [ ] Conferir a posição dos passageiros e os trilhos em janela no Windows.

## Revisão de estabilidade

- [x] Comparar 12.000 edições com o cálculo completo das alturas.
- [x] Validar a cota de rotas e a estabilidade do raio do horizonte.
- [x] Verificar em cena flutuação, remos A/D, A+D, ausência de movimento por W/S e desmontagem.
- [ ] Repetir o teste gráfico e os tempos de quadro no Windows de referência.

## Compilação local no Windows

- Extraia os fontes e use Godot Standard 4.8 stable com os templates 4.8.
- Execute `build_windows.bat` na raiz. A auditoria dos fontes precede a exportação e a auditoria do EXE temporário.
- Se falhar, confira a etapa na janela e `FINAL_GAME/compilacao.log`. O EXE anterior só é substituído depois de passar as duas auditorias.

## Inventário

- [x] Enviar eventos reais de roda sobre a paleta e a mochila na cena de jogo. Conferir que só cliques esquerdo e direito coletam itens da paleta.

## Ovos de chefes

- [x] Auditar sete ícones, IDs 422–428 e 337 entradas no Criativo.
- [x] Exercitar invocação por clique, fases e derrota sem alterar o progresso.
- [x] Verificar os materiais dos sete chefes com luz ambiente de dia, à noite e sob tempestade.
- [ ] Conferir os ovos e avisos dos chefes em janela no Windows.

## Oficina industrial

- [x] Conferir 337 slots criativos e 226 receitas da bancada.
- [x] Conferir linha baú → funil → bancada → funil → baú, saída cheia e pulso atrasado.
- [x] Testar porta 2×2 com quatro aderentes em mundo voxel, sinal e carga reais.
- [x] Testar guincho 3×3, passagem com colisão do jogador, bloqueio seguro e save CBT1 reaberto.
- [x] Conferir pulso único do dispensador ao reabrir saves e reativar chunks.
- [x] Conferir foco e leitura de estado, receita e carga no painel; validar os seis efeitos da oficina em PCM e no cache.
- [x] Conferir estoque misto em baú cheio, retirada parcial na mochila e guincho durante a saída e o retorno do chunk da alavanca.
- [ ] Validar controles, aparência e som da oficina em janela do Windows.

## 0.1.3.7 · energia e alquimia

- [x] Verificar catálogo, receita e estados de luz do módulo.
- [x] Partir e remontar circuito, atravessar fronteira de chunk e preservar carga após salvar.
- [x] Conferir carvão e carga antes/depois da Pedra Filosofal.
- [x] Implementar e testar geração eólica e hidrelétrica ligadas a vento e água.
- [x] Verificar poções, transmutação e aplicação dos livros obtidos por missão.
- [x] Conferir modelos, UV e escala dos 316 itens do Criativo em cada mão e três câmeras no rig.
- [x] Exercitar vozes e efeitos dos chefes no pool espacial, com exclusão fora do raio.
- [ ] Conferir casas, luz, áudio audível e acabamento dos itens e chefes na janela Windows.

## 0.1.3.6 · multiplayer local

- [x] Verificar lista de acesso com dois processos TLS, reconexão, salvamento e permissões do anfitrião.
- [x] Validar `/transfer` pelo chat com dois hosts e um convidado, recusa sem desconexão e entrada na cena do destino.
- [ ] Repetir a troca entre dois PCs na rede Radmin.
- [x] Confirmar banimento por endereço, retorno após perdão, descarte ao fechar a sala e ausência do endereço no chat e na moderação em disco.
- [x] Rodar anfitrião e três hóspedes TLS: equipe certa, isolamento da rival, saída, reconexão e mensagens privadas preservadas.
- [x] Conceder e revogar operador de equipes em TLS: ações limitadas, reconexão sem permissão e chat v2 preservado.

- [x] Rodar sete processos juntos na mesma sessão e observar o movimento de cada avatar.
- [x] Confirmar saída seletiva e hashes dos saves normais em todos os perfis.
- [x] Reabrir mundo com tábuas, estoques e posições preservados só no host.
- [x] Recusar certificado divergente e convite já vinculado a outro perfil.
- [ ] Validar em dois Windows numa rede privada do Radmin VPN, com escuta no IPv4 do adaptador.
- [ ] Medir desempenho acima de sete e em rede real antes de divulgar capacidade sustentada.

## 0.1.3.5 · encerrada nos fontes, validação em janela pendente

- [x] Executar as 26 suítes nos fontes em e121439, inclusive o Criativo com 297 entradas e 210 receitas.

- [x] Exercitar chave, combate, atalho, selo com mochila cheia e reabertura em mundo descartável (Godot 4.7.2 headless com entradas reais do jogo).
- [x] Conferir clique no pedestal com linha de visão, descarga da mina e falhas de disco simuladas em saves descartáveis.
- [x] Conferir os 303 itens do Criativo, 210 receitas e round-trip das pilhas; IDs 390–394 aparecem uma vez cada e não são blocos.
- [x] Percorrer a rampa nos dois sentidos sem salto automático; conferir pose de derrota, mira na broca e metadados v1/v2/v3.
- [x] Testar as Grutas das Raízes pelo controle normal, reabertura imóvel, apoio quebrado e bytes de terreno preservados.
- [x] Conferir preparação, investida, atordoamento e pausa do visor de Brocaço; comparar poses e raios da broca com a base.
- [ ] Conferir leitura do visor de Brocaço em janela, na distância de combate real.
- [x] Testar invocação opcional da Dona Brota, esquiva, vitória em Sobrevivência e persistência ao voltar pelo menu.
- [x] Conferir que o círculo da Dona Brota não segue o jogador, que o aviso e a erupção pausam, e que sair durante ambos cancela sem sobras.
- [x] Verificar selos da Dona Brota, do Vitral, do Barão, do Ferrúm e do Ardelume com mochila cheia, save reaberto, vitória legada, falhas de gravação e coleta natural única por mundo.
- [x] Percorrer as Galerias Ferruginosas, minerar/repor um apoio e conferir reentrada, água, persistência e exclusão da arena da Dona Brota.
- [x] Forçar troca de região no instante de derrota e conferir ownership do ator, limpeza visual e registro da vitória original.
- [x] Percorrer superfície, dois chefes e Ferruginosas num único mundo, com três reaberturas, selo único e vitórias persistentes (4.7.2 headless; Sobrevivência/Pacífico).
- [x] Percorrer a Catedral a pé, testar remoção do teto sem realocação, preservar os inteiros de luz e abrir o save descartável na revisão anterior.
- [x] Invocar Vitral por clique, tomar dano na faixa, esquivar em diagonal, atacar na guarda aberta e reabrir o mesmo mundo.
- [x] Conferir cruz fixa, progressão visual, pausa e cancelamento do Vitral. Comparar a projeção das duas câmeras sem inferir aparência gráfica.
- [ ] Conferir contraste e movimento dessa cruz em janela na primeira e terceira pessoas.
- [x] Pausar entre clique e tick, sair da Catedral, conferir reparo local do piso e liberar o corpo no fim da animação.
- [x] Conferir água dos Lagos atravessando chunks, saída seca pós-gravidade, nado com Ctrl, reabertura e bytes intactos de layouts legados/trial.
- [x] Invocar e vencer Barão pelas entradas normais, conferir dano por crista, escudo, esquiva, saída e vitória após reabrir sem mudar a água.
- [x] Conferir setas dentro da faixa fixa e crista distinta, pausa e retomada da onda, saída e nado lateral. Verificar a projeção sem inferir render.
- [ ] Conferir a nova faixa na água em janela.
- [x] Nos controles normais, conferir os três impactos de Ferrúm, esquiva, guarda, retirada e reabertura sem alterar a arena.
- [x] Conferir ordem da próxima placa, impacto curto, pausa e descarte do aviso de Ferrúm. Verificar o piso seguro nas duas câmeras por geometria.
- [x] Alternar ordens de Ferrúm, conferir reuso e duas passagens pelo mesmo centro; liberar cache ao descarregar encontro e verificar o save.
- [x] Entrar e sair das Fornalhas a pé, editar e repor apoio sem migração da chaminé, reabrir sem duplicação e preservar terreno e luz.
- [x] Percorrer Ferruginosas → Fornalhas pelos controles com streaming normal; validar a troca de arena, posição e ausência de troféus indevidos.
- [x] Invocar Ardelume, esquivar pelo flanco, suspender e retomar o duelo, vencer e reabrir preservando terreno e luz.
- [x] Comparar o leque inteiro com a crista dentro dos mesmos raios e ângulo; validar pausa, saída, dano e flanco pelos controles e projeção das câmeras.
- [ ] Conferir o contraste do leque e da crista de Ardelume em janela.
- [x] Testar o ritual do Jardim com 0, 5 e 6 registros, mundos pré-Lagos, item físico sem registro, clique reentrante e reabertura sem consumo.
- [x] Desafiar Odran no altar separado, testar coroa e troca de abertura, escudo, vitória única e pórtico após reabrir.
- [x] Executar sete duelos e seis coletas legítimas no mesmo save novo em Sobrevivência/Pacífico, incluindo persistência e pórtico. Nenhum registro pré-carregado; quatro deslocamentos técnicos, com Mina → Grutas das Raízes e Ferruginosas → Fornalhas a pé após os respectivos selos.
- [x] Terminar Odran no Normal em uma cópia do checkpoint real de seis selos e rito, com hostis ativos, e reabrir o pórtico.
- [ ] Completar uma campanha Normal desde a superfície, com os quatro cortes técnicos declarados. Na margem do Barão, testar guarda e resposta a hostis de longe com equipamento fabricável; não desabilitar a IA ou mudar a dificuldade.
- [x] Verificar sítios aptos de outra semente sem inferir campanha completa.
- [ ] Verificar em jogo as quatro ligações omitidas pelo teste e uma campanha completa em outra semente.
- [x] Executar o gate Linux de fontes (`python tools/check_phase5_source_gate.py --godot /caminho/para/godot`).
- [ ] Conferir o combate em janela.
- [x] Percorrer Lumélia pelos controles, conferir lotes, vizinhos e apoio fixo, e reabrir com os mesmos bytes de terreno em v3/CBT1. O trial CBT2 permanece sem o tema.
- [ ] Jogar em janela, da superfície à mina; verificar sinal visual e áudio da investida, as duas câmeras e a leitura do pedestal.
- [x] Reproduzir a base com as 19 suítes e conferir a versão do menu.
- [x] Rodar trial CBT2 misto, reabertura, malhas equivalentes, falha de gravação e restauração com hashes em cópias descartáveis.
- [ ] Antes de habilitar CBT2 para jogadores, validar custos de leitura/gravação, falhas e restauro no Windows, incluindo HD mecânico e desligamento abrupto. Não migrar saves reais durante o experimento.
- [x] Repetir a jornada e a matriz de regressão nos fontes após os polimentos dos avisos. Testes headless não fecham os itens de janela.
- [ ] Medir RAM do processo e quadros no equipamento de referência.

### Passada manual da fase 5 no i3

- [ ] Abrir os fontes da revisão a conferir no Godot Standard 4.7.2
  em um perfil descartável. Anotar resolução, renderer, VSync e
  limites de render/simulação; manter os mesmos nas passadas.
- [ ] Alternar primeira e terceira pessoas. Ver o visor de Brocaço,
  o círculo de Dona Brota, a cruz de Vitral, os trilhos de Barão,
  as três placas de Ferrúm, o leque de Ardelume e o vão de Odran.
  Nos Jardins de Lumélia, avaliar contraste com e sem tocha.
- [ ] Pausar e retomar um aviso e uma frente em movimento. Sair a pé
  de dois duelos durante o efeito. Conferir que nenhum aviso fica
  preso e que o pórtico restaurado deixa passagem após reabrir.
- [ ] Medir 60–90 segundos parado e em movimento na mesma cena,
  sem gravador e com a mesma configuração. Anotar p95/p99 do tempo
  de quadro e pico de memória do processo; o horizonte no HUD não é
  o total de RAM. Escutar os efeitos em uma passada separada.

## 0.1.3.4 · encerramento nos fontes

- [x] Rodar check_skins.gd, check_livery.gd, check_fauna_appearance.gd, check_ai_audio.gd, check_phase3.gd e check_release.gd em dados descartáveis no Linux headless 4.8.
- [x] Comparar falhas de check_phase2.gd com b517b34.
- [ ] Retestar ferraria e comércio no Godot Standard 4.7.2.
- [ ] Revisar PNG, editor, mãos, capacete, armadura, mochila, sela, filhotes, moradores e animações em tela. Abrir cópias de mundos antigos e verificar persistência.
- [ ] Medir a vila e os voos conforme ROADMAP.md antes de aceitar desempenho. Aguardar autorização explícita para fechar, exportar ou publicar.

- [x] Repetir fauna, moradores e fase 2 após integrar o crawl e os perfis. As dez falhas herdadas continuam documentadas.
- [x] Encerrar a fase 4 nos fontes da branch de desenvolvimento por solicitação do responsável. Manter a publicação pendente.

### Movimento

- [x] check_swim.gd com Ctrl em água, 241 amostras do ciclo, entrada e saída e retrato. check_skin_library.gd com persistência das cópias e cancelamento.
- [ ] Observar o crawl na 4.7.2 em primeira e terceira pessoa com armaduras, escudo e ferramentas. Conferir transições perto do fundo e das margens.

- [x] Rodar check_player_motion.gd e check_fauna_motion.gd em dados descartáveis. Conferir as duas câmeras, olhos personalizados, retrato, nado, assentos, cadência a 24 blocos e locomoção a 40 blocos.
- [ ] Inspecionar em tela o contato com a sela, braços nos remos, inclinações, pernas e equipamentos durante as transições. Comparar o tempo de quadro com a mesma fauna.

## 0.1.3.3 · revisão de desempenho

- [x] Repetir a vista da vila com dados descartáveis e diretório de mundos vazio. Em uma sessão gráfica no Linux, usar `XDG_DATA_HOME=$(mktemp -d) godot --audio-driver Dummy --script tools/bench_render.gd -- --village --capture --verify-sides`. O teste informa o caminho da captura e compara a vista com e sem os lotes de costas. Anotar mediana, p95, chamadas, primitivas e regiões.
- [x] Validar armário, estante, carga de barril durante o arraste, mochila cheia e escudo com brasão após salvar, reabrir e quebrar o móvel.
- [x] Acompanhar duas vilas em dias curtos, conferir compras e acompanhar abertura e fechamento de portas no retorno noturno da vila maior.
- [ ] Repetir no notebook olhando a vila dos dois lados. Verificar o reaparecimento de copas, flores e paredes atrás do jogador, com a câmera à frente e atrás do personagem.
- [x] Repetir o contrato de itens, as malhas locais em 24 combinações e as paredes nos cinco espaçamentos. Comparar setores, copas, cores, UV, índices e oclusão nas bordas.
- [x] Conferir a prioridade nas threads, as filas após 40 teletransportes, cobertura parcial da máscara e retomada dos detalhes na parada.
- [x] Testar conserto, cancelamento, integridade do brasão, troca de ferro e quebra da fornalha. Acompanhar o turno da tarde sem antecipar os temporizadores na semente 1.
- [x] Medir cobertura e detalhe separadamente em voo reto e com inversão de direção. Rodar a comparação de CPU e a vista gráfica por software.
- [ ] Conferir artefatos nas transições com ambas as câmeras, todos os estilos e pacotes de textura. Medir os intervalos reais no i3 com GPU integrada, incluindo o salvamento automático e a volta de uma vila.
- [ ] Validar Windows e áudio audível. Manter o fechamento, a exportação e qualquer remoção pendentes de autorização.

## 0.1.3.3 · fontes

- [x] Importação, lint, algoritmos e doze suítes. Catálogo com 297 IDs e slots, ícones, nomes, pilhas e 210 receitas estáticas.
- [x] `check_expansion.gd` com busca, categorias, retingimento, ferramentas, livro de receitas, quatro sentidos de escadas, portas, alçapões e remadas.
- [x] `check_phase2.gd` com produção, descanso da vaca, compra dos três produtos, falta de cobre, estoque individual após reabertura, alerta, ação dos dois tipos de guarda e ausência de saque.
- [ ] Acompanhar produção sem adiantar temporizadores. Testar preços, caminhos obstruídos, lotação de barris e embarque nos dois modos de câmera.
- [x] Coleta e reposição da fonte, recusa de corrente, união de lajes, móveis de vila, receitas da estante, conteúdo pintado após reabertura e queda única.
- [x] Mundo 0.1.3.2 reaberto duas vezes com gravação intermediária. Rota de CPU nas duas versões.
- [ ] Inspeção visual e manual do catálogo, desempenho, som e estabilidade no Windows. Exportação apenas mediante solicitação.

## 0.1.3.3 · primeiro incremento

- [x] Repetir as nove suítes originais, `check_phase3.gd` e `check_spawn.gd` em dados descartáveis, sem tempo fixo. Revisar falhas intermitentes em portas e dormitórios.
- [ ] Testar visualmente queda, correnteza, margens e reabertura em terreno editado. Comparar custo de leitura de chunks com rios na rota de referência.
- [ ] Auditar o uso de todos os itens no fechamento da subversão. Aguardar autorização para exportar.

## 0.1.3.2 · encerramento nos fontes

- [x] Documentar a continuidade da fase 3 sem exportar ou publicar.

- [x] Godot Standard 4.7.2 Linux headless, importação, lint e algoritmos. Nove suítes em dados descartáveis, sem tempo fixo.
- [x] check_release com 192 entradas e 192 slots, 109 receitas, nomes, duplicatas, estados internos, ícones, 65.536 alturas, 5.398 colunas com água e 875 troncos sem divergência.
- [x] demo 31, lake 6, ecology 27, ai_audio 76, weather 11, village_blocks 97, frontier 117 e phase2 41 verificações. Incluir phase2 nas próximas rodadas de fontes e pacote.
- [x] Testar dano frontal e traseiro, obstáculos, brasão após troca, descarte, coleta e reabertura, refeições, assentos, lavoura, mel, luz e dificuldade. A rodada da semente 1 encontrou 3.057 pisos elegíveis e zero no nível 1 com a vila carregada.
- [ ] Conferir no Windows a vila em tempo real, duração da fuga, mão do arqueiro, poses de defesa e sono, colisões em multidões, tochas e inventário em diferentes FOVs. Ouvir o áudio e medir tempos de quadro e RAM em voo.
- [ ] Aguardar pedido de build antes de exportar ou testar o pacote.

## Obrigatório em cada build

- [x] Nos fontes, cruzar o contrato independente de IDs com registros, nomes, ícones, pilhas e slots. Exercitar noz e ovos. Testar a ausência de um registro em cópia descartável.
- [ ] Atualizar o contrato em tools/check_release.gd com cada novo item público. Impedir duplicatas e exposição de estados internos.
- [ ] Exigir saída bem-sucedida de check_release nos fontes e no pacote incorporado. Repetir as nove suítes no PCK extraído do artefato final, conferir logs, testar o uso dos novos itens e registrar contagens antes da entrega.

## Fase 1 · fontes

- [x] Linux headless 4.7.2, importação, lint de 58 scripts e algoritmos.
- [x] check_frontier 113, check_village_blocks 91, check_ai_audio 76, check_ecology 27, check_demo 31, check_weather 11 e check_lake 6 verificações.
- [x] check_release com 187 entradas, 104 receitas, 65.536 alturas incluindo 5.398 colunas de água e 875 troncos na região (-2,2) da seed 121126.
- [ ] Repetir voo pela savana com rios, mudança de direção e fronteira de região. Gravar tempo de quadro, fila da GPU, RAM e distância ativa. Conferir os dois postos, o arco, a saída da toca e a reação das criaturas ao anoitecer em tela.

- [x] Conferir isolamento dos materiais nos mipmaps, rejeição dos telhados, defesa na rua e camas nas oito combinações de fachada e estilo.
- [ ] Medir FPS e observar grama, copas e água em movimento no Windows.

## Bosques e memória

- [x] Testar item único, conversão de pilha antiga, oitavo clique sem consumo, devolução e perda do suporte.
- [ ] Conferir em tela a seleção de pétalas nas duas mãos.
- [x] Exercitar leitura estática zero, espaçamento entre candidatos e sete estados de pétalas sem colisão.
- [ ] Observar a distribuição em tela, as bordas com chunks antigos e a leitura do F3 na versão de distribuição.
- [ ] Na sessão gráfica, conferir acompanhamento do cursor pela prévia e ausência de atualizações em repouso.

## Vilas · 0.1.3.1

- [x] Testar destinos sociais, retorno por grupo, fuga, dano e intervenção dos dois cavaleiros no Criativo.
- [x] Conferir entrada nos 15 tipos de lote em quatro orientações e dois estilos, incluindo subida dos lances.
- [x] Acionar portas, portão e alçapão, verificar colisão e seleção de áudio, retirar provisões e reabrir o mundo.
- [ ] Validar em tela a vila completa em relevo, combate, proporção das armaduras e áudio audível.

## 0.1.3.1 · rodada de testes

- [x] Simular K e Shift + K, testar troca com duas pilhas, mão vazia, durabilidade, alforjes e troca de câmera.
- [x] Conferir rotação, reutilização e suspensão da prévia por código e o controle de balanço zerado.
- [x] Abrir mundo da 0.1.2, salvar, reabrir e conferir mãos e atributos.
- [ ] Conferir em tela a prévia com armadura, bloco e ferramenta, inclusive no Criativo e com receitas abertas.
- [ ] Andar, correr, pular e pousar em FOV 50, 75 e 110 com balanço 0, 70 e 100%. Conferir mira e conforto e medir o tempo de quadro em Windows.

## Histórico e verificações de entrega

- [ ] Conferir linha, quadro e pincel, pintura nas quatro faces laterais e persistência após reabrir o mundo.

- [ ] Conferir Ctrl em voo parado e em movimento, na superfície e totalmente submerso, nas duas câmeras.

- [x] Oito suítes de fontes aprovadas em dados temporários na 0.1.2.
- [ ] Verificar seleção de mundos, crítico, morte única, cortes de carne, filhotes, vilas, clima regional, horizonte e teto de sete pétalas.
- [x] Fechamento e ZIP da 0.1.2 autorizados.

- [ ] Em Criativo, verificar pausa e retomada, Configurações → Gráficos e reação sonora ao clique esquerdo em animais.


- [ ] Conferir versão do projeto, menu, documentação e licenças.
- [ ] Conferir cada ID novo no Criativo, inclusive ícone, pilha, mãos, descarte, obtenção, fabricação e uso. Conferir estados internos excluídos.
- [ ] Rodar importação limpa, lint, algoritmos e nove suítes conforme PROJECT_STATE.md. Repetir as suítes no PCK exportado.
- [ ] Conferir E, Tab, botão direito, transferência e recuperação da carga, subida de degraus e reações de dano em áudio espacial.
- [ ] Abrir mundos novos e cópias de antigos, salvar, reabrir e conferir inventário, entidades, configurações e colmeias.
- [ ] Testar interface, câmeras, iluminação, som e controles em Windows. Comparar tempos de quadro, memória e pausas na mesma rota.
- [ ] Conferir ZIP extraído, links, créditos, hashes e revisão das branches. Marcar lacunas explicitamente no relatório.
