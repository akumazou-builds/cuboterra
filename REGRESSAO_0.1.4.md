# Cuboterra 0.1.4 · Mundo Vivo · 26/12/2026

Consulte primeiro o [suplemento da Enseada](REGRESSAO_0.1.4_ENSEADA.md) para a revisão mais recente dos controles, das trocas, dos monitores e das texturas.

**Ordem para a próxima rodada** — comece com R01, J01, M01 e M02 em cópias. Siga para D01 se o computador estiver estável. Compare D02 e D03. Termine com J02, J05, M03 e os idiomas. Interrompa a sessão diante de corrupção, encerramento inesperado ou instabilidade da máquina. Guarde o último save íntegro.

## Versões e escopo

O [roteiro semanal](chatgpt-conversation://6b2f4100-0088-83ac-8464-5f7a6e55a473) descrevia a 0.1.3.9 em `perf/0.1.3.9`, referência `dae5714dfd0860f443065635aa0515068d4a16c6` ausente do histórico local consultado. Os links do roteiro são [histórico](https://github.com/akumazou-builds/cuboterra/blob/dae5714dfd0860f443065635aa0515068d4a16c6/CHANGELOG.md) e [pendências](https://github.com/akumazou-builds/cuboterra/blob/dae5714dfd0860f443065635aa0515068d4a16c6/KNOWN_ISSUES.md). A referência pública da [main](https://github.com/akumazou-builds/cuboterra/commit/0ef837b9cfa85367f56efa06233ab0249acaae28) é a 0.1.2. A consulta de branches também encontrou dev/0.1.3.9. O GitHub consultado não oferecia a 0.1.4.

A candidata local já contém Mundo Vivo, feira, Three.js, luz da demo e detecção de Radmin. A base imediata para comparar o custo desta rota é `acde6ae4c271b54d2b699b83d0662e8755965865` de 22/12/2026. O código jogável da rota é `e217f7a157ad0daae4874e451510035937ba1e80` nas branches locais `dev/0.1.4` e `web/mundo-vivo-0.1.4`. Ver [alterações](CHANGELOG.md), [limitações](KNOWN_ISSUES.md) e [controles](README.md) nesta cópia. Para isolar o custo ou reverter o conteúdo, compare os dois commits em diretórios separados, com perfis novos. Não misture saves entre motores.

**Ambiente da rodada** — Windows, Godot Standard 4.8, Edge com WebGL 2 e Node. Perfis descartáveis e semente 121126 salvo indicação. As inspeções gráficas usaram capturas automatizadas. Na cópia de captura do Godot a captura do mouse ficou desativada. Não houve teste humano, avaliação de áudio audível ou acesso ao computador de um convidado.

## Resultados, origem e reprodução

### R01 · P0 · Entrega única e salvamento da rota

O novo diário altera a mochila e o estado do mundo. Uma divergência pode perder ou duplicar os lingotes.

1. Em mundo novo no Criativo, use Alt+C, Alt+M e Alt+L. Na web use C, M e L. Abra J após cada visita e revisite uma parada. Confira contagens 1, 2, 3 e 3. Fora da vila o resgate permanece desabilitado.
2. Volte com Alt+H ou H. Encha a mochila sem espaço para os doze lingotes, tente receber e salve. Reabra, libere espaço e receba pela janela J.
3. Reabra novamente. Exija aumento total de doze lingotes e resgate bloqueado. Registre contagens, posição, imagem do diário e cópia do slot de teste antes e depois.

**Passou** em `tools/check_lantern_trail.gd` com o pacote Windows, incluindo mochila cheia e duas reaberturas. Na web, o teste de dados cobre falta de espaço e pilha parcial. No Edge, a rota completa deu 1/3, 2/3, 3/3 e doze lingotes após recarregar, com botão desabilitado.

### M01 · P0 · Reconexão e persistência LAN

1. Anfitrião cria sala persistente de construção em perfil separado com seed 1557406479. Convidado entra por convite individual, altera dois blocos, sai e reconecta.
2. Anfitrião encerra normalmente e reabre. Convidado retorna com o mesmo perfil. Outro perfil entra com convite próprio.
3. Verificar construção e posição recuperadas, perfis independentes e quatro arquivos solo de controle intactos. Se falhar, salvar logs dos dois lados, horário, etapa, coordenadas e diferenças dos arquivos. Omitir convites e chaves.

**Local aprovado** em `check_lan_persistence.gd`, duas rodadas TLS em 127.0.0.1, cinco processos e 78 verificações. Detecção local e alternativa Windows do Radmin passaram. **Entre PCs pendente**. Repetir com ambos na mesma rede Radmin, usando o IPv4 26.x do anfitrião e um convite novo. Desconectar e reconectar o adaptador do convidado entre tentativas. A simulação local não cobre rota, firewall ou disponibilidade do outro PC.

### M02 · P0 · Publicação e integridade do original

1. Prepare cópia descartável de mundo compatível com publicação e registre os hashes dos arquivos. Faça uma alteração visível e salve.
2. Anfitrião usa /publish e confirma. Convidado verifica a alteração. Feche a sala e confira a cópia de origem e os dados privados.
3. A sala deve usar a base publicada sem expor inventário pessoal. Uma base quebrada deve impedir a abertura. Anote arquivos divergentes e etapa do erro.

**Parcial**. `check_lan_published_terrain_store.gd` passou 16/16 na camada de armazenamento. Fluxo interativo completo e outro computador pendentes. A rota é um recurso solo.

### J01 · P0 · Selo da Brasa

1. Em perfil descartável, preparar vitória de Ardelume registrada sem coletar a Brasa. Usar mochila cheia, reabrir e tentar de novo.
2. Liberar uma vaga, resgatar e reabrir. No ensaio automatizado, também simular erro de gravação.
3. Exigir um único selo, os cinco anteriores intactos e o último par válido de mochila e progresso após falha. Anexar log, inventário e manifestos da cópia.

**Passou** em `check_ardelume_reward.gd`, 34/34. A falha de escrita em world.json.tmp é injetada pelo teste. O cenário começa após a vitória e não mede o combate.

### D01 · P0 · Estabilidade durante exploração

1. Em perfil descartável, percorra por 30 minutos clareira, vila, moinho, ponte, ilha e galeria. Alterne voo e caminhada. Mantenha 16 chunks.
2. A cada cinco minutos anote memória do processo, pausas, carregamento e posição. Salve, feche e reabra.
3. Exija retomada íntegra e ausência de fechamento, queda para fora do mapa ou bloqueio persistente. Se falhar, retenha o log, a curva de memória, a última posição e a cena.

**Pendente**. A rodada gráfica foi curta por conta dos desligamentos anteriores. Uma captura de uma cena estabilizada não substitui este ensaio.

### D02 e D03 · P1 · Desempenho, altura das colunas e oclusão

1. Compare base e candidata no mesmo PC, em ordens alternadas. Use 1920 × 1080, 16 chunks, seed 121126, mesmo driver, FOV 74, horário, qualidade, VSync desligado e FPS livre. Faça grupos separados por motor e por estado dos efeitos. Use somente pontos que existem em ambas.
2. Aguarde estabilizar. Faça três rodadas por versão com 30 s de aquecimento e 90 s medidos, igualmente divididos entre clareira, mirante e vista aérea com a mesma rotação. Anote FPS mediano, 1% inferior, p95/p99 de ms por quadro, quadros acima de 50 ms, RAM e VRAM. Guarde séries e configuração. Sugestão de triagem da rodada — investigar perda mediana superior a 5% ou aumento do p99 acima de 10%. A meta de 200 FPS continua em avaliação.
3. Desça junto à costa, vire a câmera em torno dos telhados e entre na galeria. Procure chão ausente, buracos entre chunks ou blocos invisíveis. Repita com o efeito de raios desligado e ligado onde suportado. Grave posição, ângulo e captura do defeito.

**Parcial**. Em 23 amostras houve zero diferenças byte a byte em blocos, topo, solo e piso entre geradores. Capturas no Godot com RX 7600, Forward+, Vulkan, ray query e 16 chunks, e no Edge. A primeira câmera cortava as pás e o farol. A segunda revelou uma árvore na linha de visão. Reposicionamos a cerejeira e conferimos o enquadramento final no Edge. A correção de visada foi coberta também por um teste. Sem comparação de FPS nesta rodada.

### J02 e J05 · P1 · Consumo, ferraria e mercado

1. Com fome e três maçãs, interrompa o uso trocando de slot, pausando e abrindo J. A barra deve sumir e as três maçãs permanecer. Termine uma refeição. Exija duas maçãs e aumento da saciedade.
2. Na vila de produção anterior, seed 1, permita a fabricação da tesoura, compre, forneça ferro e interrompa a fornalha. Verifique custos, entrega e persistência ao reabrir.
3. Na feira do Mundo Vivo, teste os três moradores, saldo insuficiente, mochila cheia, oferta especial e reposição diária. Registre estoque e inventário antes e depois. Alterne idioma e observe as falas antes e após visitar cada ponto.

**Passaram** as verificações de consumo no pacote, a ferraria em `check_phase2.gd` e a economia em `check_market.gd`. O cenário antigo falhava na base ao buscar duas profissões ausentes na praça nova. Foi corrigida a preparação do mundo, mantendo as asserções. IA, carga da montaria e eventos de som passaram em `check_ai_audio.gd`. Localização geral 23/23 e ensaio de diálogo sem falhas. O diário foi observado em PT, EN, ES e zh_CN na web. A revisão humana de todas as falas permanece pendente.

### M03 · P1 · Transferência entre salas

1. Em duas salas de teste compatíveis, o anfitrião oferece a transferência. O convidado recusa, verifica a sessão atual e tenta novamente com novo convite.
2. O convidado confirma uma vez. Verifique destino correto, ausência de conexão automática antes da confirmação e impossibilidade de reutilizar a confirmação.
3. Guarde logs sem credenciais e a sequência de telas. Não presuma transferência de inventário entre mundos.

**Parcial**. `check_lan_transfer_consent.gd` passou no painel de consentimento local. A troca efetiva entre duas salas continua pendente.

## Execução e evidência

Os testes de Linux que exigem /tmp foram executados em cópias temporárias com o prefixo de isolamento ajustado ao diretório de QA do Windows. No ensaio LAN, PowerShell iniciou os processos equivalentes ao script shell. Os perfis de usuário, convites e logs privados ficam fora da distribuição.

- Em web, com as dependências instaladas, use `node --test tests/*.test.mjs` e `node build.mjs`. Resultado de 17/17. Confira também o HTML pelo navegador.
- Use um perfil vazio para cada teste Godot. Exemplo de chamada no projeto com o editor no PATH — `godot --headless --audio-driver Dummy --script res://tools/check_lantern_trail.gd`. Para comparar os geradores use `tools/check_living_terrain.gd`. O teste aceita um arquivo binário de referência após `--`.
- O executável exportado abriu em modo headless. No pacote, `tools/check_release.gd` validou 340 entradas do Criativo e 229 receitas estáticas. Não houve medição de FPS pelo modo headless.

**Ficha para repetir** — data, ID, versão, SHA, motor, perfil, seed, distância, equipamento, passos, esperado, observado, status, evidência e responsável. Bloquear distribuição se houver perda de progresso, duplicação reproduzível, travamento, corrupção do original ou dessincronização persistente.
