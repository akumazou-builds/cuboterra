# Limitações e riscos

## Montagem de geradores elétricos

- A nova eólica requer céu aberto e as 49 células frontais de giro livres, inclusive nos cantos. É permitido montar com obstáculos; a geração só para enquanto houver obstrução. Chunks ainda não simulados são considerados bloqueados até carregar.
- A hidrelétrica montável usa a corrente horizontal discreta que atravessa a faixa inferior da roda (modelo undershot), não uma simulação contínua de pressão hídrica. A geração de terreno ainda entrega água natural estática sem metadados de correnteza; lagos/rios sem fluxo ativo não geram. Conduza água corrente por uma canaleta na margem. Equipamentos de saves legados conservam o comportamento/visual anterior; novos corpos usam o modelo remodelado. A rede permanece solo.
- O efeito de água é limitado a rodas próximas/ativas; em ambos os motores acompanha a direção da corrente e permanece junto à superfície real da água, sem subir ao topo. Desativar a animação não interfere na energia. A versão Web tem detecção de corrente local e modelos compartilhados, mas não a mesma simulação física do Godot. [Evidências e pendências](REGRESSAO_0.1.5_MONTAGEM_ELETRICA.md).

## Água corrente e geração hidráulica

- O simulador é discreto, não uma simulação de pressão de fluido. Uma fonte regenerada permanece fonte até ser substituída; corrente de uma fonte única continua limitada e retoma quando o chunk volta à área ativa. Lagos de água parada não acionam a hidrelétrica.
- [Regressão e limites](REGRESSAO_0.1.5_AGUA_HIDRO.md).

## Eletricidade da 0.1.5

- A rede é de mundo solo. A simulação depende de chunks ativos. Em linha longa, sair da área pode separar grupos. No navegador há 94 vagas livres além das 34 posições da torre. Godot limita a rede a 128 módulos registrados. A mira do condutor usa o bloco de suporte inteiro.
- Ao mudar de função ou quebrar uma bateria, a carga dela é descartada. Uma lâmpada pode esperar o primeiro segundo de débito ao passar para a reserva.
- O navegador mantém os canais de balde com até 24 fontes e 768 células correntes por mundo, alcance horizontal de 7 passos e queda acumulada de 32 blocos. Na revisão hidráulica, a água natural reage a escavações locais e pode regenerar fontes, mas não simula erosão ou pressão. Toda a corrente usa o visual da água comum. A luz local concorre com tochas e cogumelos pelos seis emissores próximos.
- Os consumidores industriais, o trilho e a Pedra Filosofal permanecem específicos do Godot. WebKit emulado. Falta validar Safari em aparelho físico. [Detalhes](REGRESSAO_0.1.5_ELETRICIDADE.md).

## 0.1.5 · Fios do Farol da Sakura

A fiação aparente está na planta do farol. O alvo da ferramenta é o bloco que sustenta cada trecho. O módulo continua como item na mão. O visual especial não se estende aos módulos soltos pelo mundo. O Godot continua usando o circuito solo. A Web simula a planta do farol e simplifica a vegetação no horizonte.

## 0.1.5 · Horizonte em blocos na Web

No horizonte, a copa é simplificada. A malha de superfície usa rocha onde o chunk completo pode ter um veio. As faixas mais distantes agrupam colunas e podem mudar de detalhe na aproximação. Os contadores do WebKit emulado não medem o FPS de um iPhone.

## 0.1.5 · Farol da Sakura e pás de moinho · 31/12/2026

- O Godot usa a rede elétrica solo e o vento regional. A Web implementa os pontos de conexão da planta do farol e vento de 3 ou 5 unidades por turbina exposta. Repor um módulo no trajeto restaura a função da planta na Web. No Godot, um módulo colocado começa como condutor e pode exigir reconfiguração.
- O cone usa transparência e ilumina o terreno. A obstrução é amostrada no eixo a cada 65 ms. Objetos que tocam só a borda podem receber luz por trás de obstáculos. A simulação depende da região carregada.
- O Godot preserva chunks já gravados. Se o farol antigo estiver gravado, use um mundo de teste novo para ver a planta elétrica. Instalação de pás e rede elétrica não estão sincronizadas na LAN.
- Limite de 64 instalações próprias. As pás reservam área para girar, sem colisão física ou moagem. Um item 439 solto de uma versão antiga vale uma pá. Torres já instaladas pelo sistema anterior permanecem desmontáveis. [Testes e limites](REGRESSAO_0.1.5_FAROL.md).

## 0.1.5 · Visibilidade nas cavernas

- A busca admite caminhos extras quando duas galerias diferentes tocam o mesmo lado de uma seção. Esse cuidado pode desenhar uma sala fora da vista. Blocos e entidades continuam simulados pelas regras de distância existentes.
- A Web restringe faixas de terreno opaco. Água, vidro, plantas e a câmera dos reflexos têm tratamento separado. Um atlas personalizado desliga a nova filtragem na Web. No Godot ela é suspensa se a cobertura opaca do atlas mudar.
- O desempenho varia entre rodadas. Foram observados quadros acima de 16,67 ms. Não há garantia de 200 FPS contínuos, em especial durante carregamento, deslocamento e recarga manual. [Dados da rota](REGRESSAO_0.1.5_VISIBILIDADE.md).
- A casa corrigida na 121126 foi conferida na geração atual. O atalho não repara chunks antigos salvos no Godot.

## 0.1.5 · Moinho das Flores · 30/12/2026

- A planta corrigida vale para chunks novos. Um chunk já gravado com a parede ausente continua como o jogador o deixou. O gerador clássico tem vilas procedurais no Godot. A Web acompanha a Vila das Flores do Mundo Vivo.
- A verificação de celular foi feita no WebKit emulado. Não houve nova comparação de FPS, teste de LAN entre dois PCs ou campanha completa nesta revisão.

## Configuração e reset Web - 30/12/2026

- O reset confirma e apaga a partida atual da origem e perfil do navegador, sem possibilidade de desfazer pela interface. Outros espaços e preferências ficam intactos. O bloqueio do autosave antigo vale apenas para o documento que confirmou o reset: feche outras abas com a mesma partida aberta antes de excluir; sessões de outros dispositivos e origens continuam independentes.
- A criação e o reset passaram em Edge e WebKit emulado com contextos descartáveis, inclusive retrato e paisagem. Safari físico, armazenamento real em iOS e comportamento de múltiplas abas abertas simultaneamente não foram validados. Ficam preservadas as limitações anteriores.

## Polimento Web e iPhone — 30/12/2026

- O lote de vidro usa transparência do atlas e ordenação por malhas do Three.js; as superfícies atrás do vidro foram verificadas em Edge headless e WebKit emulado. Sobreposições complexas de várias superfícies transparentes podem exigir avaliação visual adicional. Não é ray tracing e não substitui os reflexos planares WebGL.
- O moinho é a estrutura decorativa específica da Rota das Lanternas, não um item fabricável nem uma máquina de energia. A folga foi testada no plano compartilhado da vila; construções do jogador podem encobri-la. Chunks gravados anteriormente no Godot podem preservar a geometria antiga.
- Trigo e frutas na horta fornecem ingredientes; não se afirma equivalência de todos os estágios agrícolas, da IA, do catálogo ou do crafting do Godot. Os modelos 3D das tortas foram exportados para a Web; falta avaliação física em primeira e terceira pessoa nos dois motores.
- O novo combate aproxima os danos e os tempos das ferramentas já disponíveis na Web; a diferença nos modificadores de mão da seção histórica da Vigília foi reduzida. Permanecem a quantidade menor de metais, diferenças de combate além da recuperação/dano e lacunas de comandos e sistemas nativos.
- Os testes em navegador são automatizados, com contexto descartável. Safari físico, áudio audível, aquecimento, desempenho prolongado, campanha integral em Normal e LAN em duas máquinas seguem pendentes. Nenhum valor novo de FPS é atribuído a esta correção.

## Vigília dos Sete · 30/12/2026

- No roteiro legado da seed 1557406479 em dificuldade Normal, o piloto não venceu os sete chefes na mesma partida. A melhor tentativa parou a caminho das Fornalhas. A regressão controlada da seed 121126 passou com sete vitórias, recarga e volta à praça. Falta a partida integral por controles no Normal.
- A campanha e a festa usam os registros do mundo solo. A LAN básica foi exercitada com dois processos no mesmo PC. A campanha cooperativa, a autoridade dos chefes e os selos em duas máquinas continuam fora da validação.
- O teste do iPhone usa WebKit no Windows. As diferenças de WebGL, o controle de áudio do iOS, a autonomia, a temperatura e a memória precisam de validação em aparelho real.
- Os fogos são visuais e dependem da opção de lanternas. O sino suspenso é decorativo e a ação fica no Diário da Descida dentro da praça. Construções do jogador podem encobrir o arco de lanternas. A festa não destrói blocos nem grava estado de partículas.
- O arco aceita escudo na outra mão na Web. A configuração de mão prioritária espelha a apresentação. Os modificadores de dano e tempo da mão secundária do Godot ainda diferem. O catálogo de metais da Web permanece menor.
- O recorte por fileiras reduz o trabalho de seleção. A meta de 200 FPS sustentados com a câmera em movimento continua em aberto. [Medições e escopo](REGRESSAO_0.1.5_VIGILIA.md).

## Toque e câmera · 30/12/2026

- Testes automatizados em WebKit no Windows e Edge com emulação de toque. Ainda falta um iPhone físico. O jogo precisa de WebGL 2 e de armazenamento disponível para gravar. No Safari, use uma página servida via HTTP ou HTTPS. Uma prévia no app Arquivos pode não executar o jogo.
- Cada aparelho guarda mundos e opções na origem do site. Trocar domínio, porta, perfil ou abrir um HTML local pode dar acesso a outro armazenamento. A entrega conjunta do código não sincroniza partidas.
- A resolução interna fica estável ao girar o telefone. O enquadramento e os controles se adaptam, mas a nitidez pode mudar. Use **Salvar e reabrir** depois de ajustar resolução ou qualidade. Raio 16 e horizonte 256 podem exceder a memória de um aparelho. O limite de cache se aplica aos dados de terreno do gerador.
- O Safari gerencia monitor, janela, sincronização e saída de áudio. Tela cheia depende de suporte. Os reflexos WebGL são planares. Veja as demais [diferenças em relação ao Godot](REGRESSAO_0.1.5_TOQUE.md).

## Caminho de Volta · 29/12/2026

- A seta segue o traçado original. Túneis feitos pelo jogador e blocos colocados na passagem podem exigir um desvio manual. A distância é a do ponto intermediário.
- O retorno usa o pulo automático no teste Godot. Com a opção desligada, pule nos degraus. A Web sobe um bloco automaticamente. Os tempos de percurso variam.
- A regressão da primeira descida descrita abaixo foi corrigida no teste antigo. A rota completa passou em Pacífico. Em Normal, a primeira rodada terminou durante Dona Brota. [Veja o resultado de cada percurso](REGRESSAO_0.1.5_VOLTA.md).
- Faltam validação humana da campanha completa, LAN em dois computadores, Safari físico e medição da VRAM.

## Impulso e mineração · 29/12/2026

- Na entrega Impulso, o teste antigo `check_phase5_full_journey` parava na primeira descida da seed 1557406479, em (−157,699, 46,001, 340,5). A mesma falha ocorre em `5a7acf0`. O teste integrado dos sete chefes passa usando atalhos entre salas.
- Na Web, as ferramentas são de madeira, pedra e ferro. O inventário encanta o espaço selecionado. O Godot oferece sete materiais e as duas mãos. A Web conserva tempos simplificados para mão vazia, coleta em blocos e velocidade em terra própria. As trajetórias não são idênticas quadro a quadro.
- A animação representa o impacto. A quebra usa a dureza, a ferramenta e o nível. Blocos muito rápidos podem quebrar antes do fim do primeiro ciclo.
- As medições fixas tiveram picos acima de 16,667 ms. Não houve validação manual de LAN entre PCs, Safari ou áudio audível nesta entrega.

## Diário da Descida · 29/12/2026

- A bússola usa marcos da mina na configuração original. Ela não calcula caminhos em blocos editados nem sabe se o jogador cavou outro acesso. As coordenadas representam o pedestal padrão. Intervenções no piso podem deslocá-lo.
- A navegação acompanha a campanha solo. A aba usa a altura como atalho para abrir no subsolo. A seleção de guia é temporária. Na Web os combates e a gravação continuam independentes do Godot.
- Os giros a 256 chunks ainda têm travadas. Na rota de estresse a mediana ficou abaixo de 200 FPS e o maior pico passou de 250 ms. Manter páginas prontas aumentou a memória estática. A meta em movimento continua aberta.

## Horizonte e arco · 29/12/2026

- Com horizonte em 256, a primeira série no Campo ficou em 180,5 FPS. Em uma passagem anterior houve um pico de 232,683 ms. A meta de 200 FPS sustentados continua aberta.
- As bordas dos biomas seguem a grade. A paisagem distante simplifica detalhes. Alargar o horizonte pode deixar a transição entre páginas mais perceptível.
- O seletor afeta novas partidas solo. Os mundos antigos preservam o mapa e as regras especiais de LAN e arenas continuam separadas. A Web inicia o primeiro espaço no Normal, tem três espaços e só oferece criação enquanto houver vaga.
- Na Web, o arco usa a mão principal. O escudo na outra mão prioriza a defesa com o botão direito. A volta da corda, a visão em terceira pessoa e a simulação de alvos são específicas do motor. A flecha na corda é visual. O acerto continua por raio nos dois motores.

## Fase 3 · Jogador e equipamento

- A Web oferece a pele padrão e o conjunto de ferro. O editor, os outros seis conjuntos, a pintura de escudos e as animações mais complexas continuam no Godot.
- A câmera externa da Web recua em passos de 10 cm e retorna aos olhos em espaço apertado. O alvo continua calculado pelos olhos do jogador. A checagem central pode deixar uma borda da câmera atravessar uma quina.
- A auditoria automática mede o encaixe em repouso. A espada de deborita pode sair parcialmente da borda durante um golpe. O teste de prioridade verifica a mira e a visibilidade da arma.
- Há variação de FPS e picos acima de 16,667 ms. Consulte [os tempos de quadro](REGRESSAO_0.1.5_FASE_3.md). LAN física entre dois PCs e uso prolongado continuam pendentes.

## Fase 3 · Horizonte e aldeia

- O antigo modo gráfico de 64 chunks aumentava o custo gráfico e não sustenta 200 FPS em todas as vistas. O horizonte Web simplifica o relevo e a vegetação. As alterações de construção ficam visíveis com o carregamento local.
- O alcance da simulação e o volume de ray tracing continuam independentes. A orientação da madeira foi implementada para partidas solo. A verificação de teto do balão ainda considera o centro.

## Prévia da fase 3

- A remodelação dos itens começou pelas espadas equipadas no Godot. Os demais itens, as armaduras, o personagem e as espadas do jogador Web continuam com os modelos anteriores.
- A clareira chegou a 98,338 ms em um quadro. O píer com Vulkan marcou mediana de 197,1 FPS. A campanha completa, o equilíbrio e a escuta dos efeitos ainda precisam de partida humana.
- O teste de rede usou dois processos no mesmo PC. A lava continua em poças estáticas.

## 0.1.5 · Fase 2 integrada

- Os salões ficam em coordenadas fixas. Chunks já gravados podem interromper o trajeto em saves antigos. Os testes usaram mundos novos descartáveis.
- Combate e troféus são locais. A Web simplifica os golpes, os movimentos e as janelas de dano. As criaturas de ambientação de cada salão ainda têm cobertura maior no Godot.
- O RT usa o terreno opaco próximo, numa janela máxima de 9 × 9 chunks. Reflexos secundários vão até 64 blocos, com um salto. A água distante fica sem espelho no modo RT. Animais, jogador, monstros, vidro e partículas não integram o TLAS. O céu é amostrado quando o raio escapa. OpenGL e WebGL mantêm seus reflexos comuns.
- O combustível carregado no balão se perde ao recolher. A verificação de teto usa o centro.
- A meta sustentada de 200 FPS permanece aberta. [Medições](REGRESSAO_0.1.5_INTEGRADA.md).


## 0.1.5 · O que espreita abaixo de nós? · Prévia 1 · 27/12/2026

- A galeria ocupa duas colunas da mina. Colunas já gravadas no Windows conservam os blocos, portanto um mundo antigo pode mostrar só parte da estrutura. No navegador a base se regenera sob as edições. Comece o teste em um mundo novo.
- A dupla é controlada por sessão no Godot e por visita salva no HTML. A IA Web usa deslocamento simplificado, e sair da área pode remover os guardas. A edição Web não tem a simulação de esquilos.
- Picos acima de 16,667 ms persistem no Godot. A mediana do píer Vulkan foi 211,3 FPS e uma série marcou 191,5. Testes curtos não medem estabilidade em sessão longa. A sonoridade nas caixas e em fones e as partidas em dois computadores precisam de teste humano. [Detalhes](REGRESSAO_0.1.5.md).

## Brisa · 27/12/2026

- Lava em poças naturais de meio bloco, sem propagação ou balde próprio. A geração nova aparece em colunas ainda não gravadas. A simulação de fios, baldes, armaduras, esquilos e máquinas é mais completa no Windows. O HTML tem um catálogo menor. Saves e servidores são independentes.
- Balões e ovos aquáticos destinam-se ao modo solo. A física do balão verifica espaço sobre o centro do jogador. O envelope visual pode tocar blocos nas laterais.
- Validação humana de partida longa, troca de monitor, áudio e sessão com dois PCs continua pendente. Ver [regressão da Brisa](REGRESSAO_0.1.4_BRISA.md).

## Bosques e Forja · 26/12/2026

A nova geologia pode mudar o entorno de edições antigas. Os testes usaram mundos descartáveis e preservaram os IDs. O terreno foi comparado entre os motores, mas a web continua com inventário e modelos próprios. A medição curta na mina não cobre exploração prolongada nem FPS mínimo. [Escopo e resultados](REGRESSAO_0.1.4_BOSQUES.md).

## Enseada · 26/12/2026

Os cenários e medições estão no [relatório da Enseada](REGRESSAO_0.1.4_ENSEADA.md). O ensaio inicial passou nos três monitores após a correção. O Windows expôs um monitor na última exportação. Falta repetir a troca de densidade nos três simultaneamente, conferir DPI misto e desconexão física. O teste do monitor ausente usa uma origem salva inválida.

O pacote PNG pessoal do Godot ainda usa entrada de 512 × 512. A densidade escolhida redimensiona esse conteúdo e a arte complementar gerada pelo jogo. O editor de personagem mantém a grade de pintura de 32 px. Os materiais de cor sólida não usam o atlas. Em 64 px, a textura ocupa quatro vezes a memória de pixels da opção de 32 px.

Na web, a fundição ocorre pelo botão da receita. No Godot a fornalha avança com o tempo. A versão web mantém Shift para correr e receitas em lista. O teste LAN na mesma máquina deixa pendente uma partida Radmin entre dois PCs. A meta de 200 FPS em vista aérea segue sem aferição nesta rodada.

Para conferir a Rota das Lanternas, use um mundo novo. Chunks já gravados podem manter o terreno anterior. O diário é uma atividade solo, indisponível no Espectador e nas salas LAN. As pás e os cristais são decorativos. Para removê-los, quebre o eixo de madeira ou o bloco de cobre correspondente. [O que foi validado nesta rodada](REGRESSAO_0.1.4.md).

Um aviso sobre a ausência de IPv4 local 26.x ocorre antes da conexão ao anfitrião. A lista de endereços do Windows no computador visitante precisa conter um IPv4 26.x utilizável. A validação da sala entre dois computadores ainda está pendente.

A web usa saves locais separados do Godot e tem menos itens, receitas e comportamentos. Mudar de perfil ou apagar os dados do navegador pode remover os mundos. As notas antigas sobre estoque temporário e postos fixos descrevem a versão anterior.

## 0.1.4 · Godot

A nova feira fica na Vila das Flores junto à clareira. As aldeias do gerador anterior mantêm o comércio antigo. Os três moradores novos usam materiais já cadastrados no jogo. O navegador mantém os comerciantes junto aos postos e usa animações mais simples. O estoque e a mochila web dependem do armazenamento local do navegador.

A revisão de idiomas cobriu os nomes de itens e blocos, as falas da feira, o HUD e os fluxos dos testes de localização. Mensagens de modos especiais e diálogos fora dos fluxos exercitados ainda precisam de revisão em contexto.

Sombras solares até 40 blocos em Vulkan com suporte a RayQuery. Folhas e flores usam a malha opaca como aproximação. Reflexos e iluminação global ficam fora do efeito. A validação inclui uma RX 7600. Outros drivers, partidas longas e mudanças de driver no executável precisam de testes.

O formato da nova coluna é local. LAN e Hunger Games mantêm a topologia anterior. Não há migração automática de mundos. Parte dos índices de simulação, comandos e estruturas do gerador anterior ainda trabalha na faixa de 0 a 127. A paridade medida cobre os dados de terreno, sem garantir a mesma interface, jogabilidade ou imagem em cada quadro.

## 0.1.4 · navegador

O protótipo requer WebGL 2 e teclado com mouse. As edições ficam no armazenamento local. A importação de mundos nativos, o catálogo completo de itens, o áudio e a rede seguem pendentes. O recorte vertical das galerias e a troca de regiões ainda precisam de testes extensos em voo. Os [testes curtos no Edge](web/README.md) medem o cenário carregado. Não garantem 200 FPS em partida ou em monitores de outra frequência.

## Polimento da 0.1.3.9

A meta de 200 FPS em paisagens abertas permanece em aberto. O [diagnóstico com a fila final](DESEMPENHO_0.1.3.9.md) registrou de 6,11 a 6,34 ms de GPU por quadro nas medianas da vista aérea. A separação das bases das copas pode aumentar as chamadas de desenho ao caminhar sob as árvores. Falta medir esse cenário em uma partida prolongada.

A validação foi automatizada. Ainda faltam avaliação humana da animação e do som, teste prolongado em tela cheia e teste LAN entre máquinas. Os testes que exigem `/tmp/` usam perfis Linux por padrão. Veja a [Revisão da 0.1.3.9](REVISAO_0.1.3.9.md) para o procedimento empregado no Windows.

A [medição de FPS](DESEMPENHO_0.1.3.9.md) cobre uma GPU e dois pontos de vista. Quando um pacote muda a opacidade das texturas durante a partida, o jogo suspende a oclusão até restaurar a distribuição de opacidade anterior ou reabrir o mundo. Isso pode reduzir o desempenho temporariamente.

## Idiomas

`/fetchprofile` exige internet e depende do serviço da Mojang. Só consulta nome ou UUID público quando alguém envia o comando no solo. Não autentica perfis, não importa skins e não associa a conta à LAN.

`/publish` compartilha construções e escavações como cópia de terreno, sem inventário, criaturas, relógio, máquinas em funcionamento ou progresso. Limitado a mundos solo CBT1 compatíveis de até 256 chunks salvos e 8 MiB, sem colunas de bioma modificadas. Salas publicadas não participam de `/transfer`. LAN local validada na nuvem, não no Radmin entre dois computadores. A [troca de sala](COMANDO_TRANSFER_DESIGN.md) exige o mesmo convite já usado no destino, não permite redirecionar terceiros nem migra progresso. Não foi testada no Windows ou numa rede Radmin entre PCs. A lista de acesso vale para futuras conexões em salas persistentes com convites; versões antigas recusam abrir mundos LAN que já gravaram essas regras. O `/clone replace` não toca terreno natural nem entidades; a substituição cobre só blocos de construção simples. O chat de equipe da LAN exige clientes compatíveis. Os membros pertencem à conexão atual. O anfitrião pode delegar somente a atribuição de hóspedes comuns a equipes existentes. Não há níveis de operador Java nem delegação de moderação.

Os comandos ainda não são uma camada de compatibilidade Java: seleção de entidades, execução, itens, edição e regras são subconjuntos, sem scripts externos ou componentes arbitrários. Na LAN o anfitrião tem ferramentas de moderação e encerramento; não há chat público. Banimentos por endereço aceitam apenas IPv4 explicitamente informado pelo anfitrião, valem só enquanto a sala estiver ativa e afetam todos que compartilham esse endereço. O jogo não mostra os IPs dos visitantes. As mensagens privadas usam TLS no caminho até o anfitrião; ele pode ler o texto que retransmite, e clientes antigos não recebem mensagens. O limite de inatividade ignora chat e depende apenas das atividades observáveis. Os registros de banimento valem apenas no respectivo mundo e problemas de leitura bloqueiam a abertura da sala em vez de descartar as restrições. Equipes solo só afetam a apresentação local, e busca de bioma usa amostras, não limites exatos. Builds antigas não gravam os campos opcionais de encantamento que ainda não conheciam; use uma cópia se precisar voltar de versão.


O catálogo da fase 9 cobre os menus centrais e os principais textos em jogo, incluindo itens, inventário e F3. A fonte chinesa cobre o catálogo, não todos os possíveis nomes livres. A largura das telas e a leitura dos glifos ainda precisam de verificação gráfica no Windows. Módulos que não têm equivalente no Cuboterra não aceitam comandos Minecraft; veja COMANDOS.md.

**Experiência:** não há orbes, gasto de XP nem sincronização LAN. O jogador mantém XP ao morrer, e as missões de livros não mudam.

**Comandos de montaria, atributos e mensagens:** `/ride` só controla a montaria do jogador local; `/attribute` só expõe velocidade terrestre; `/tellraw` não processa estilos, componentes ricos ou ações.

**Respawn automático:** precisa de um ponto seguro e pode aguardar carregar chunks. Se não encontrar chão adequado, a tela de morte continua disponível. Sem mudanças no Hunger Games ou na LAN.

**Espectador por comando:** só no solo comum, com retorno ao ponto seguro de entrada. Ao reabrir, o modo original volta; a câmera de `/spectate` só acompanha cinco tipos de criaturas no espectador temporário. `/data` lê somente cinco campos locais e `/place` coloca apenas o cogumelo gigante.

**Diagnóstico e diálogos:** `/tick` consulta o alvo e monitores do motor, sem mudar o ritmo nem congelar a simulação. `/dialog` só abre dois cartões nativos, sem ações clicáveis externas. `/perf` e `/jfr` não medem tempo de apresentação da GPU. `/jfr` registra intervalos no Godot, não eventos JVM; a substituição de relatório no Windows não foi validada. `/waypoint` só segue um cavalo ou pônei carregado e não persiste.

**Modo de jogo padrão:** `/defaultgamemode` só define o modo sugerido para um novo mundo criado por **Informações → Novo mundo com esta semente**. Não muda o modo atual, não copia o progresso e não se aplica a hóspedes LAN ou Hunger Games.

**Rotinas:** `/function` e `/schedule` só aceitam as seis rotinas incluídas. `/return` termina apenas a rotina interna atual; não roda como comando direto no chat e não importa funções. Não carregam scripts, pacotes ou ações externas, nem executam com o jogo fechado. `/datapack` não importa pacotes externos. `/save-off` só pausa checkpoints periódicos da sessão, nunca o salvamento ao sair ou as gravações de segurança.

**Retenção e teste:** `/forceload` não gera mundo no fundo nem aumenta a área simulada; retém só os dados de até quatro chunks já carregados, por sessão. `/debug` não mede workers ou GPU. `/test` só roda sondas originais incluídas no jogo.

**Progressão por comandos:** `/advancement` só altera os três novos avanços, sem itens ou desbloqueios de chefes. `/recipe` marca receitas comuns no guia, sem mudar os requisitos do crafting.

**Dispersão e saque:** `/spreadplayers` só move o jogador local em colunas carregadas; não há equipes, altura máxima ou carregamento forçado. `/loot` só usa a tabela doméstica comum, sem itens de missão.

**Borda do mundo:** limita o movimento do jogador sem montaria no solo. Ainda não há parede visível, duração de transição, avisos nem dano, e não impede teleporte, montarias, criaturas ou edições de terreno.

## Transporte solo

Trilhos planos em reta e curva; sem ramificações, rampa, energia ou LAN. O barco não transporta chefes, moradores nem fauna aquática/voadora.

## Validação no Windows

A revisão usa Godot Standard 4.8. Reimporte em uma pasta nova, sem copiar o cache .godot antigo. A confirmação em janela do crash relatado e de picos médios/longos no hardware Windows continua pendente. Ensaios headless medem trabalho da CPU, não FPS com renderização.

## Ovos de chefes

Apenas um chefe de treino por vez no Criativo solo. Invocar exige chão seco e três blocos livres na área 3×3. A onda de treino do Barão não cria água. As invocações não são salvas.

## Oficina industrial

As máquinas industriais não simulam em LAN. O dispensador dispara flechas e usa baldes de água; os demais itens são ejetados. Não cobre todas as ações do Minecraft. Cabeças de pistão são visuais; só os blocos transportados têm colisão. Redes carregam máquinas por baterias, não diretamente pelo fio de sinal. Não regrave um mundo com oficina num executável anterior: versões sem a oficina não reconhecem os kits 408–421, e a primeira versão da oficina não guarda as voltas parciais da manivela. Revisões anteriores a esta rodada também não preservam pedidos pendentes do guincho. Use cópias para testar versões antigas.

## 0.1.3.7 · primeiro recorte elétrico

A geração eólica usa o vento do clima regional e exige céu aberto; a hidrelétrica só reconhece água corrente em uma face. Não simula pressão ou física de fluidos além do fluxo existente. Redes simulam apenas os módulos ativos de mundos solo; o protótipo LAN da fase 6 não sincroniza energia ou alquimia. A validação visual em janela continua pendente. A Bancada de Poções acrescenta suporte e frascos à malha-base do vaso, sem animação própria. Não existe mesa de encantamento separada.

## 0.1.3.6 · multiplayer local

A sessão LAN/Radmin guarda e sincroniza construções com tábuas. Não sincroniza combate, criaturas, baús, crafting, relógio ou clima. O estoque de tábuas é o único inventário LAN. Só o host grava o mundo. O host precisa permanecer no mundo. A lotação configurável é um teto de conexões, não garantia de desempenho. Windows em dois PCs pelo adaptador Radmin, firewall e redes com latência real permanecem sem verificação. Use rede VPN privada só com pessoas de confiança; cada convite é individual e deve ser enviado de modo privado.

## 0.1.3.5 · limites do fechamento nos fontes

Os primeiros passes das Grutas das Raízes e Galerias Ferruginosas usam decoração sobre cavernas existentes. Ferruginosas e Catedrais de Cristal não acrescentam minérios coletáveis. Vitral e Dona Brota são opcionais e só aparecem onde o piso passa a verificação local. Vitral exige uma Catedral com patamar seco, plano e livre de 9×9 e é invocado em Sobrevivência. Ferrúm só aparece em Galerias aptas, com piso seco e aproximação caminhável. O selo fica pendente mesmo que o piso do duelo deixe de servir. Os selos físicos ainda não têm receita; seus registros de coleta liberam o ritual. Animações, sinais e som ainda precisam de validação em janela.

Não regrave mundos que já receberam o Selo da Raiz Desperta, do Prisma, da Maré, da Magnetita ou da Brasa em executáveis que não conhecem os IDs 390–394: eles podem descartar a pilha desconhecida e preservar o registro de coleta. Saves antigos continuam abrindo na revisão nova.


Os Lagos do Silêncio são habilitados pelo campo de geração que só mundos normais novos gravam. Executáveis anteriores podem gerar chunks novos sem o lago ao abrir esses mundos; evite explorá-los ou regravá-los numa versão que desconhece o campo. Mundos criados antes dos Lagos não ganham a bacia nem o Barão em chunks novos ou antigos. Uma vitória já gravada após a atualização dos Lagos continua elegível para o Selo da Maré. O Barão aparece por interação em Sobrevivência quando a bacia original e as saídas estão aptas. Drenar a bacia impede a luta. A margem tem acesso validado na semente de referência; movimentação gráfica e áudio ainda precisam de inspeção em janela.

Os Jardins de Lumélia só aparecem em salões naturais aptos de mundos
CBT1. Cogumelos e pétalas são decorativos, sem coleta, emissão, colisão
ou nova regra de spawn. O contraste nas duas câmeras ainda precisa de teste em janela.

As Fornalhas da Terra não simulam lava, emissão de luz ou chamas. O ataque de Ardelume só causa dano durante o duelo opcional e não altera o terreno. O selo de Ardelume é um troféu sem receita nesta etapa. Sua leitura nas duas câmeras ainda precisa de teste em janela.

O ritual de Odran abre no Jardim depois das seis coletas naturais. O duelo voluntário tem um altar separado e a restauração do pórtico é apenas visual. Num mundo anterior aos Lagos não se consegue obter a Maré jogando nessa mesma fase; o altar explica a limitação sem migrar o save. O ensaio independente do altar pré-semeia os registros. O ensaio integrado usa as coletas legítimas no mesmo save, mas usa quatro transferências técnicas e percorre duas ligações sem saltos de teste. Isso não comprova uma jornada inteira a pé, uma campanha completa em outra semente ou desempenho em janela.

CBT2 experimental não amplia a grade do jogo nem converte mundos normais. Os testes validam arquivos isolados no Linux; custo de I/O, resistência a desligamento e reversão por ferramenta de usuário no Windows ainda não foram medidos. Um mundo trial v4 é invisível na lista normal e não abre em versões antigas.

A mina pode ficar incompleta sob terreno raso, e uma região sem patamar seco e seguro não recebe acesso pela superfície. O confronto só fica ativo nos mundos que foram criados com brocaco_layout 1; isso preserva os mundos que já tinham as passagens abertas. As barreiras fecham os corredores previstos, sem impedir a mineração ao redor. A leitura do combate nas duas câmeras e o áudio exigem validação gráfica; a máquina de teste não abriu uma janela do Godot. A suíte phase3 em e121439 deixou dois objetos pendentes ao encerrar. Conferir custo de revalidar o destino em HD e recuperar alterações se faltar espaço em disco.

As dez falhas de comércio observadas no 4.8 não se repetiram na primeira execução headless de 36a6faa no 4.7.2 (79 PASS). Manter a comparação. Verificar avisos de encerramento em ai_audio e fauna_appearance. O teste headless de pico PCM da ovelha também falha na base 63e9cf3; não mede a escuta em janela. Alguns ensaios headless acima da cadência real também registram instâncias de reprodução WAV no encerramento; não sobram atores ou contatos do encontro. A validação gráfica e os 300 FPS no i3 continuam pendentes.

## 0.1.3.4 · pendências após o encerramento nos fontes

- Em Linux com Godot 4.8 headless, check_phase2.gd na semente 1 registrou 68 verificações positivas e 10 falhas em ferraria e comércio. A comparação com os fontes de b517b34 reproduziu os mesmos dez nomes de falha. O ferreiro estava em (74.50002, 59.001, 45.59286), com alvo (77, 59, 45). Investigar navegação e ocupação na 4.7.2 antes de mudar a IA.
- O ambiente impediu a abertura do socket do Xorg. Falta inspecionar a renderização, as poses e os controles em tela, além de medir FPS e RAM no i3. Menos nós de malha por animal não demonstram ganho de FPS.
- Há um perfil ativo e até 48 cópias locais. O nado deitado é visual e conserva a colisão vertical, inclusive junto ao fundo e às paredes. O PNG guarda pixels e não restaura escolhas de geometria. Apenas a primeira linha de oito peças de 32 px é lida.

### Animações

As verificações de pose comparam transformações. Ainda é preciso procurar interseções entre membros, ferramentas e assentos na imagem renderizada. A importação de um PNG totalmente opaco na região dos olhos desativa a piscada, pois o editor trata esses pixels como pintura.

## 0.1.3.3 · desempenho e ferraria

- Os lotes do horizonte usam a posição da câmera no pedido de geração. Quando o jogador cruza uma região, o jogo volta a enviar o lote inteiro se alguma das orientações puder aparecer. Isso pode aumentar as chamadas em relação à vista inicial. Conferir os dois sentidos ao reutilizar regiões do cache.
- A geometria caiu 29%, mas o tempo mediano por quadro no llvmpipe aumentou 32,5% e 30,4% nas execuções separadas e caiu 25,6% na cena compartilhada. Repetir em hardware real antes de concluir sobre FPS.

- A meta de 300 FPS no i3 segue sem validação. A taxa de atualização e a sincronização vertical podem limitar a apresentação. O renderizador por software do Linux não representa a GPU integrada. O driver virtual recusou o controle do VSync.
- Durante um voo extremo pode haver relevo temporário e aparecerem árvores, construções ou detalhes depois. A cobertura por páginas não garante visibilidade de todos os pixels, blocos interativos nem ausência de mudanças perceptíveis. Medir também mudanças bruscas de altitude e direção.
- Há custo adicional de RAM para antecipar a rota e chamadas extras ao separar os setores. Operações individuais de envio, navegação e salvamento síncrono ainda podem gerar picos. Não foi identificado loop infinito na revisão das filas e dos laços.
- Se o jogador retirar uma pilha e a produção da vila ocupar todo o espaço disponível no móvel durante o arraste, o excedente ainda cai no mundo ao fechar com a mochila cheia. Havendo um espaço compatível no móvel, a pilha volta para ele.
- A ferraria requer um adulto disponível e uma fornalha acessível. Conferir preços e equilíbrio dos quatro lingotes iniciais em várias sementes. No teste de turno em tempo real, uma colmeia foi preparada cheia para garantir matéria-prima.
- Permanecem para análise, sem exclusão, os métodos sem chamadas estáticas encontradas em GDScript `get_daylight`, `is_night` e `is_area_ready`. A imagem `assets/textures/atlas.png` e a carga incorporada em `scripts/voxel/atlas_data.gd` contêm os mesmos 240.182 bytes do PNG. Uma é a fonte editável e a outra é usada em execução. Não houve ganho de FPS demonstrado para a exclusão de nenhum desses itens.

## 0.1.3.3 · ampliação

- Testar em tela os filtros e o foco de teclado, o contraste dos pigmentos, a transparência dos vidros, os remos nas duas câmeras e pacotes de textura personalizados. O atlas gerado em RAM tem 512 × 1024 pixels. O PNG de entrada continua em 512 × 512.
- Observar turnos inteiros em tempo real com vacas em movimento e várias famílias usando a mesma porta. Em uma execução anterior ao ajuste da soleira, três moradores se bloquearam na entrada. Os testes automatizados aceleram o expediente por passos e concluem os temporizadores de serviço diretamente.
- A ordenha depende de um adulto disponível, espaço para a vaca e caminho livre. O ordenhador busca animais ativos num raio de 24 blocos. O alerta da guarda é local e temporário, sem histórico de reputação no save.
- Há apenas dois IDs de bloco livres no byte atual, 254 e 255. Planejar a próxima ampliação antes de criar novos estados persistentes. Evitar abrir mundos atualizados numa versão mais antiga.

## 0.1.3.3 · revisão humana pendente

Verificar a leitura dos ícones dos baldes e a troca entre receitas e conteúdo da estante em diferentes resoluções. Os móveis são cubos de faces laterais iguais, sem animação de portas. Casas já gravadas não recebem móveis retroativamente. A união das lajes produz pedra comum. Conferir transições no voo, turnos completos, áudio, FPS e RAM do processo no Windows.

## 0.1.3.3 · primeiro incremento

- Confirmar visualmente a saída da cama, do ninho e da toca em locais apertados. Sem saídas disponíveis, as abelhas podem compartilhar a célula liberada. Esquilos que perderam o tronco não constroem uma nova toca.
- A verificação de cobertura usa a altura opaca da coluna. O jogo pode considerar uma área coberta pelo jogador como caverna se houver piso natural e espaço livre. A iluminação de tochas continua radial, sem oclusão por paredes.
- Na semente 121126 houve congestionamento de dois a três moradores na mesma porta. Repetir turnos reais em vilas maiores após o escalonamento por moradia.
- Uma execução de lake apontou duas instâncias ObjectDB ao encerrar. A repetição com saída detalhada terminou sem o aviso. Conferir áudio e encerramento no Windows.

## Pendências transferidas da fase 2 para a fase 3

- Linux headless não comprova a aparência das poses e da iluminação, a leitura dos ícones, o som audível nem o FPS no Windows. O Xorg local não abriu os sockets. Conferir os dois lados do escudo, a mão do arqueiro em repouso e na mira, o recuo dos moradores e o enquadramento ao dormir.
- A luz local usa distância radial, sem sombras por parede. Os postes e barris são gerados em terreno novo. Chunks antigos preservam construções existentes. Uma cama antiga incompleta precisa ser recolocada. Ruas sem iluminação podem exigir lanternas.
- Os testes de trabalho usaram uma colmeia levada ao nível 5 e prazo de trabalho adiantado. O ciclo natural de abelhas é coberto separadamente. Confirmar um turno completo em tempo real. Rotas muito congestionadas, entradas bloqueadas e vilas grandes em declive ainda exigem observação.
- O teste da vila iluminada cobre a semente 1. A luz só impede nascimento natural no ponto avaliado. Monstros vindos de fora ainda podem entrar.
- O ensaio de CPU não mede VRAM, consumo total do processo nem transições visuais no voo. Conferir savana, lavanda, rios e vilas atravessando fronteiras em ambos os sentidos.

## Revisão pós-jogatina

A geração não reescreve chunks já salvos. Quartos antigos podem não ter as camas necessárias. Caminhos completamente bloqueados ou camas removidas impedem o sono. O teste de noite cobre a vila inicial da seed 121126. Faltam trajetos longos em vilas grandes. A página de lavanda da seed 1 em (0,0) passou de 9,1 MB para 14,2 MB e depois 12,3 MB com instâncias. A comparação externa em OpenGL foi parcial, antes da troca para instâncias. Ainda falta a conferência visual em movimento e a validação dos scripts com executável exportado.

## Limites da fase 1

A comparação automatizada cobre uma região natural sem vila. O horizonte representa a seed. Copas, entradas de cavernas, interiores, modificações do jogador e construções ainda podem diferir na troca. O custo das páginas próximas cresceu. É necessário repetir o voo do vídeo no Windows para avaliar os saltos visuais e o FPS.

Os postos exigem geração nova do trecho da praça. O disparo aplica o resultado imediatamente e o rastro é visual. Esquilos são fauna local temporária. A noz no chão é salva, a viagem do esquilo e o tempo restante na toca não são. A voz do esquilo reutiliza a do coelho.

O horizonte continua simplificado. Camas de casas antigas recebem a nova aparência. Móveis adicionais só aparecem em trechos gerados agora. A cama ainda é um móvel decorativo.

## Memória e geração

Mundos anteriores podem ter várias pilhas de pétalas em espaços distintos. A conversão preserva cada espaço e sua quantidade, sem reorganizar o inventário.

A RAM parcial exclui o custo de outros objetos, áudio, memória do driver e GPU. Falta confrontar a leitura da versão de distribuição com o processo no Windows. A densidade nova vale para a geração do layout atual. Árvores de chunks gravados continuam no mundo. A borda entre trechos gerados em versões distintas pode ter copas incompletas.

## Limites da revisão de vilas

Os chunks já gravados preservam construções e edições antigas. Recipientes com inventário registrado preservam o conteúdo, inclusive vazio. O formato antigo não distinguia recipientes sem registro colocados sobre a posição exata de um recipiente previsto no lote. A vida dos habitantes e o tempo de recuperação são reiniciados ao descarregar a vila. Os testes de acesso usam colisão em lotes planos. Ainda falta verificar encostas reais, aparência dos cavaleiros e som em dispositivo físico.

### Revisão visual pendente na 0.1.3.1

Verificar no bosque da captura a passagem entre a malha completa e a simplificada, aproximando e afastando a câmera. Conferir quadros nas quatro orientações antes e depois de reabrir o mundo, durante o dia e à noite. O material mantém brilho constante.

## 0.1.3.1 em teste

A sessão Xorg falhou na criação dos sockets de exibição. Falta avaliar o retrato renderizado, a rotação pelo mouse, a legibilidade dos itens, o balanço e o FPS no Windows. A combinação Shift + K compartilha Shift com agachar, descer em voo e desmontar. Testar a troca a pé. A interface desta etapa continua em português brasileiro.

A meta de 4 GiB orienta o descarte do cache em RAM. O processo pode excedê-la, especialmente com muitas entidades, recursos do driver ou realocações transitórias. A revisão não atingiu 4 GiB em execução. A validação gráfica, a escuta e o FPS no Windows ficam pendentes.

O desenho pertence à face da parede. Retirar o quadro ou perder o suporte apaga a arte. Falta conferir o ateliê e a densidade das nuvens em sessão gráfica.

Pendente a revisão visual das braçadas nas duas câmeras.

## Revisão de 13/12

- Ainda falta observar a Lua sobre montanhas, as partículas, o modelo menor do cavalo, os habitantes e os móveis em uma sessão gráfica. O teste automático de morte mede rotação, duração e remoção.
- Moradores têm identidades determinísticas e rotinas iniciais. Eles somem ao chegar em casa para descansar. Comércio, economia, produção agrícola autônoma e simulação completa de interiores ainda não estão implementados. As pás dos moinhos são estáticas. Móveis, placas e vasos são decorativos. As escadas mantêm orientação fixa.
- A geração pode produzir terraços abruptos. A vila inicial só existe no novo layout. As silhuetas no horizonte representam o plano original e podem divergir de construções editadas.
- Os testes não substituem percursos longos com muitas vilas, escuta humana nem a conferência manual de cada novo item. Não salve mundos desta revisão em builds anteriores.

A reação ao golpe do jogador usa o canal SFX sem atenuação pela câmera. Conferir a escuta no Windows com os volumes Geral e Efeitos ativos.


## 0.1.2

- Faltam escuta em dispositivo real e revisão da sela e do inventário nas câmeras do jogo. A tentativa de abrir a sessão gráfica local falhou ao iniciar o servidor de vídeo.
- Validar o pônei anão montado, escadas irregulares, tetos diagonais e trocas de região com alforjes cheios. Abrir e salvar na 0.1.1 pode apagar a carga. Use cópias.
- Os testes automáticos não cobrem o uso manual de todo o catálogo nem a conversão de uma coleção de mundos antigos.

## Histórico da 0.1.1

## Observado

- O microteste bench_activation.gd terminou com aviso de duas instâncias ObjectDB nas duas bases. A rota anterior também avisou. A rota final e as quatro suítes finais em tempo real terminaram sem esse aviso. Reproduzir com --verbose e identificar objetos antes de atribuir vazamento ao jogo. Uma execução acelerada anterior também alertou sobre áudio na saída.
- O ambiente não tinha templates de exportação Windows. O pacote entregue depende da Godot. Ainda não há EXE validado.

## Limites do comportamento

- Busca terrestre local e limitada. Cercos, passagens estreitas, animais grandes, empurrões e montaria podem escapar das garantias dos trajetos simples.
- Colmeias têm coleta e visitas. Fumaça, agressão na coleta e desgaste da tesoura não fazem parte desta entrega.
- Chunks antigos não recebem automaticamente a nova geração. Atlas personalizados antigos podem não ter as novas células. Prefira o padrão ao diagnosticar.
- A distância visual não simula entidades. O teto de memória é uma meta e depende da cena, driver, cache e configurações.

## Riscos ainda sem reprodução conclusiva

Verificar áudio em dispositivo físico, variações de sombra, travadas longas durante gravação, persistência antiga e eventos raros. Os relatos históricos de ausência de som, imobilidade e água têm cobertura parcial em cenários controlados. Consulte [testes](PROJECT_STATE.md) antes de concluir que desapareceram em todas as situações.
