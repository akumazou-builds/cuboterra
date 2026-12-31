# Histórico do Cuboterra

## 0.1.5 · Montagem de geradores elétricos

- Gerador eólico e roda hidráulica passam a ser fabricáveis separadamente do módulo elétrico. O corpo ocupa um bloco e a eólica recebe três pás de moinho (mesma receita e ID 439).
- O corpo e as pás podem ser instalados mesmo com obstruções; qualquer bloco na área frontal de 7 × 7 impede giro e produção até sua remoção. A roda medieval tem diâmetro de três blocos e trabalha com corrente real e área livre.
- A roda hidráulica gira com corrente em contato, mesmo sem carga conectada. A roda montável segue o modelo histórico de correnteza: água atravessa as pás inferiores de lado a lado, a rotação acompanha a direção real e o efeito visual fica na zona de contato e saída (a pá emergente carrega um pouco de água e deixa pingar de volta, nunca até o topo). As opções existentes de ondas na água/qualidade de shader e animação de pás controlam os efeitos visuais sem alterar a geração.
- Lâmpada elétrica com receita independente. Condutores e geradores já existentes preservam seu histórico; novos corpos são registrados por função, com orientação e peças pagas salvas.
- [Regressão](REGRESSAO_0.1.5_MONTAGEM_ELETRICA.md).

## 0.1.5 · Água corrente e geração hidráulica

- Fontes do rio voltam a ocupar células vazias sustentadas por duas fontes vizinhas, inclusive em profundidade e na divisa dos chunks. Blocos sólidos colocados permanecem no lugar.
- A hidrelétrica reage à alimentação real da tomada, barragens e retomadas de água; a roda acompanha a face molhada, sem gerar com água parada.
- [Regressão e limites](REGRESSAO_0.1.5_AGUA_HIDRO.md).

## 0.1.5 · Eletricidade · 31/12/2026

- Gerador eólico, condutor, bateria, luminária e roda d'água têm modelos próprios. Os rotores respondem à produção. A bateria mostra a carga e a mira informa o balanço do circuito.
- Um lingote de cobre na mão permite abrir e religar o condutor sem desmontar a linha. O estado da chave é salvo. O farol mantém a alavanca de entrada.
- Montagem livre no navegador e no iPhone, com recarga, iluminação de proximidade e vento regional exportado do Godot. Balde de água no Criativo e balde de ferro fabricável para canais.
- [Evidências e limites](REGRESSAO_0.1.5_ELETRICIDADE.md).

## 0.1.5 · Fios do Farol da Sakura

- Dois fios de cobre, presilhas de latão e isoladores de porcelana acompanham o caminho dos 27 condutores. A parede fica intacta ao retirar o condutor. A energia continua passando pelos mesmos 34 módulos.

## 0.1.5 · Horizonte em blocos na Web

- A Web e o iPhone agora usam faces horizontais e verticais em vez de uma superfície inclinada. Água, texturas e posição das árvores usam as regras do relevo próximo. O descarte de setores funciona também no reflexo.

## 0.1.5 · Farol da Sakura e pás de moinho · 31/12/2026

- O farol passou a ter duas turbinas, duas baterias, chave de cobre, iluminação na entrada e na galeria, escada interna e uma lente motorizada. Desligar a alimentação interrompe a luz e o movimento.
- A bancada fabrica uma pá por vez. O jogador escolhe a construção e fixa cada peça na mesma lateral. A quarta inicia o giro. É possível salvar a montagem incompleta e retirar peças.
- Godot, navegador e iPhone compartilham geometria e planta. A Web recebeu a receita do módulo elétrico e o circuito da torre.

## 0.1.5 · Visibilidade nas cavernas

- A câmera usa as passagens entre seções próximas para descartar partes do terreno que não pode ver. Abrir e fechar uma passagem atualiza essas ligações. Vidro, água e folhagem não bloqueiam a busca.
- F3 exibe a contagem de seções ocultas. F3 + A solicita novas malhas sem descarregar a simulação. Na Web e no iPhone a opção também está em Vídeo.
- O contador WebGL passa a incluir cenário, reflexo e mão no total de triângulos e chamadas de desenho do quadro.

## 0.1.5 · Moinho das Flores · 30/12/2026

- O kit da bancada monta a torre da seed 121126 com 602 blocos, 17 camadas, entrada aberta, piso de pedra, janelas, bancada interna e pás em tamanho natural. Aponte para o chão onde deseja a entrada.
- O moinho das vilas humanas clássicas do Godot ganhou a mesma silhueta. Os moradores alcançam os dois pisos nas quatro orientações.
- Moinhos antigos continuam no lugar até o jogador recolher e reinstalar o kit. PC e iPhone recebem o mesmo HTML.

## 0.1.5 · Forno e Moinho · 30/12/2026

- A torta de maçã ganhou uma treliça diagonal, recheio visível e borda de massa. A tortinha silvestre tem duas camadas de frutas com folhas e brilho. O pão, o ensopado e a inclinação dos pratos foram revistos.
- A ordem das faces laterais dos objetos chanfrados foi corrigida. Os modelos das duas tortas e do ensopado também aparecem nas quedas do Godot.
- O Moinho das Flores preserva a casa vizinha e oferece uma bancada. As vilas humanas do gerador clássico têm um lote de moinho com pás móveis.
- Moinho de vento fabricável, ID 439, com torre compacta, pás móveis, base de trabalho e persistência solo. Os atalhos do Criativo da Web incluem os alimentos e o moinho.
- Bancada, fornalha e baú na Web usam as texturas de tampo e de lateral correspondentes, inclusive na geração em segundo plano.

## 0.1.5 - Configuração e reset Web - 30/12/2026

- A aba Mundo volta a mostrar os controles reais de vídeo, horizonte e shader junto aos efeitos; Vídeo e Efeitos continuam como atalhos de abas separadas.
- Resetar mundo pede confirmação explícita e reinicia somente o espaço ativo, mantendo os outros mundos e as preferências do navegador.

- A criação aparece depois dos controles gráficos no painel Mundo. A rodada de regressão passou 82 testes Node e verificações de criação, cancelamento e confirmação do reset no Edge e no WebKit emulado.

## 0.1.5 — Polimento Web e iPhone — 30/12/2026

- Vidro tem material transparente próprio, usa o alfa do atlas e revela as superfícies que ficam atrás. Faces internas entre vidros iguais são omitidas; água, gelo e colisão física permanecem separados.
- As duas tortas ganharam modelos distintos na fonte Godot, exportados para os equipamentos da Web: treliça de maçã e cobertura de frutas silvestres. Preservados os ícones existentes.
- Web recebe trigo, frutas silvestres, pão camponês, torta de maçã, tortinha silvestre e ensopado de cogumelos, receitas e valores de fome correspondentes. Pão exige a bancada; comer gasta uma unidade e não restaura vida diretamente.
- As pás do moinho da Vila das Flores foram reduzidas radialmente em 12% e têm folga verificada durante a volta completa. Horta e acesso foram incluídos no plano compartilhado. O rotor Web ganha sombreamento por face e iluminação diurna. A estrutura ainda não é fabricável.
- Combate Web usa os tempos e danos corpo a corpo dos materiais existentes do Godot, penalidade de 30% na mão secundária e recuperação independente por mão. Arco mantém 5 de dano e 0,85 s de intervalo por mão.
- A compilação conjunta mantém o sino e a Vigília dos Sete, com a celebração disponível no diário da praça.

## 0.1.5 · Vigília dos Sete · 30/12/2026

- Cada selo recolhido acende uma lanterna entre os telhados da Vila das Flores. Ao vencer Odran, volte e toque o sino da praça. A batida de bronze e os sete disparos de luz encerram a campanha. A exploração continua.
- A Web e o iPhone ganharam troca de mão ativa com a ferramenta, defesa independente e indicador da mão secundária. O arco funciona com o escudo equipado. Usar a chave ou um altar na mira deixa a flecha na mochila.
- No celular, os avisos de interação da mina indicam o botão de toque. A legenda identifica os salões e a praça também durante a caminhada.
- No Godot, o horizonte calcula a faixa de páginas visíveis por fileira. O raio ativo, as malhas, a resolução e o limite do horizonte permanecem iguais.
- O teste da campanha antiga reage a criaturas encontradas durante a travessia. As mudanças no piloto de teste não alteram os atributos dos inimigos.

## 0.1.5 · Toque e câmera · 30/12/2026

- O site reconhece o iPhone e o iPad. Controle analógico, mira, pulo, defesa, arco e mineração aceitam toques simultâneos. Abrir a pausa ou sair da página solta os comandos.
- O balanço em primeira pessoa acompanha a passada. Em **Pausa → Vídeo**, ajuste a intensidade de 0 a 100%. A pausa reúne também Mundo, Efeitos, Controles, Interface e Áudio.
- O navegador permite controlar o raio ativo, o horizonte, o ritmo de carregamento, o cache, as texturas, a resolução e o limite de FPS. A previsão da seed 121126 orienta a chuva e a neve nos arredores da vila e das regiões vizinhas.
- A compilação única gera o site e o arquivo de iPhone. A rotação da tela mantém a superfície de desenho para evitar a tela vazia observada no WebKit.

## 0.1.5 · Caminho de Volta · 29/12/2026

- O Diário da Descida ganhou um guia até a Vila das Flores. Funciona mesmo depois de restaurar o Jardim. A seta muda de cor, mostra a próxima curva e desaparece na chegada.
- Os dois motores usam os degraus laterais ao lado da coluna na Galeria Perdida, o atalho do sino após a vitória, a margem do Lago do Silêncio e as entradas dos salões. Também é possível voltar de um salão mais fundo a um selo pendente.
- O teste do mapa antigo recria a geração original e usa a mira dos duelos atuais. Os mapas jogáveis, a dificuldade e as regras dos chefes continuam as mesmas.

## 0.1.5 · Impulso e mineração · 29/12/2026

- Picaretas têm empunhadura própria e um golpe de ponta. A preparação levanta o cabo, o impacto segue para a frente e a ponta recua antes de voltar ao repouso. A exportação do Godot fornece as malhas e os eixos à Web.
- Corrida com salto de 7,8 blocos/s em plena velocidade, limite básico de 8,1 ao emendar, tolerância de borda e antecipação de Espaço. Altura de 1,252 bloco.
- Eficiência, Durabilidade e Fortuna ficam na ferramenta. O inventário oferece avanços com cobre e o Godot aceita os nomes em português e inglês no comando.
- A Web ganhou seis ferramentas com receitas e mineração contínua com indicador. O gerador por seed permanece igual.

## 0.1.5 · Diário da Descida · 29/12/2026

- J agora abre duas abas. A nova página mostra sete retratos, pistas, coordenadas, seis registros de selos e a restauração do pórtico.
- A bússola opcional acompanha a chave, os duelos, os pedestais e os dois altares do Jardim. Um selo esquecido tem prioridade sobre o próximo combate.
- As versões Windows e Web usam os mesmos retratos e a mesma rota. As conquistas são lidas dos registros que já existiam.
- O Godot reaproveita o cálculo de visibilidade, conserva temporariamente o detalhe nas bordas e mantém os lotes mais distantes durante giros dentro do raio escolhido.

## 0.1.5 · Horizonte e arco · 29/12/2026

- Biomas de 32 ou 64 chunks na criação solo, com a mesma aventura nos dois tamanhos. Mundos existentes preservam a geração.
- Horizonte de 32 a 256 chunks, ajustável durante a partida. A Web permite criar um mundo em um espaço vazio na pausa.
- Restauração do arco de freixo da edição do Dot, da troca de apoio e da flecha encaixada. Soltar dispara. Trocar de mão, de slot ou abrir a mochila cancela a mira. Corrigida a soltura residual em cliques consecutivos.
- O navegador recebeu as poses do Godot e o alcance, dano e intervalo do tiro. Disparos no vazio também gastam munição em Sobrevivência.

## 0.1.5 · Fase 3 · Jogador e equipamento · 28/12/2026

- Novo rosto, cabelo em camadas, barba, lenço com broche, capuz dobrado, bolsa, botas, mãos e braçadeiras.
- Sete conjuntos com viseiras abertas, joelheiras, tabardos, peitorais em relevo e ombreiras. Miniaturas 3D ao segurar cada peça.
- Novos gumes, encaixes e cabos em 21 ferramentas. Ajuste de comprimento das espadas de diamante e deborita. Blocos com arestas chanfradas, tocha, flecha, consumíveis e ovos com relevo.
- Web com duas mãos, três câmeras por F5, corpo e conjunto de ferro. A exportação inclui páginas próprias em 16, 32 e 64 px.

## 0.1.5 · Fase 3 · Horizonte e aldeia · 28/12/2026

- Alcance visual de 64 chunks selecionável na criação e nos gráficos do Windows, com opção equivalente na Web.
- Coelhos do navegador no Godot, madeira nos três eixos e Raul, o lenhador da vila.
- O balão exige carvão também no Criativo. A gôndola mostra o fogo e o carvão carregado. A recarga passou a ser manual.

## 0.1.5 · Prévia da fase 3 · 28/12/2026

- Texturas de metal, pedra, cristal, casca e tecido nos sete guardiões do subsolo. O mesmo atlas atende às opções de 64, 32 e 16 px nos dois motores.
- A investida do Brocaço atordoa o jogador. Vitral muda o alvo iluminado a cada acerto. Só Ferrúm exige atingir o peito aberto. Raízes, ressaca, sopro e ordens da coroa distinguem as outras quatro lutas.
- Sete espadas remodeladas na mão em primeira e terceira pessoa no Windows.
- Mais tempo para a entrada do convidado enquanto os chunks iniciais carregam. O teste local de dois processos passou.

## 0.1.5 · Fase 2 integrada · 28/12/2026

- Sete chefes, seus modelos revisados, galerias e ritual no mesmo mundo. Saíram o seletor de geração e os dados internos de GPU da tela de carregamento.
- Com RT, o raio refletido busca o triângulo do terreno e o material no atlas da GPU, mesmo fora da câmera. O reflexo comum permanece disponível com RT desativado.
- Ctrl mantém a velocidade no voo até parar. O balão usa carvão, aceita recarga durante a viagem e mostra a autonomia.
- A Web reutiliza geometria, poses, sons de aviso e parâmetros de combate exportados do Godot. [Relatório](REGRESSAO_0.1.5_INTEGRADA.md).

## 0.1.5 · O que espreita abaixo de nós? · Fase 2 · 27/12/2026

- A Galeria Perdida chega à Mina do Sino Partido nos dois motores. Uma chave abre a arena do Brocaço. A vitória libera o atalho e o selo, que aguarda no pedestal mesmo se a mochila estiver cheia.
- O sino rachado acompanha a viga de sustentação. O navegador usa os modelos e sons do Godot e indica o momento de esquivar e contra-atacar.
- Alt+Y no Criativo do Windows e Y no navegador levam à chave. A geração Os Reinos Sob a Terra volta a ficar acessível na criação de mundos do Godot.
- [Regressão da Fase 2](REGRESSAO_0.1.5_FASE_2.md).

## 0.1.5 · O que espreita abaixo de nós? · Prévia 1 · 27/12/2026

- A Galeria Perdida acrescenta travessas, vigas para proteção e um veio de ouro atrás de um zumbi mineiro e de um esqueleto arqueiro. O braço erguido e o arco em posição avisam antes do dano.
- A água se aproxima da margem e fica abafada no mergulho. Peixes, tartarugas, pássaros, esquilos e o arqueiro ganharam som nos eventos de animação ou ação.
- Recarga de colunas gravadas, montagem de duelos, grupos de fauna e iluminação revisados antes da expansão. [Medições da limpeza](AUDITORIA_0.1.5.md) e [comparação com a Brisa](REGRESSAO_0.1.5.md).

## 0.1.4 · Mundo Vivo · Brisa · 27/12/2026

- O píer ganhou 28 animais além das três tartarugas do diário. Nado e salto contínuos, ovos aquáticos, filhotes visíveis de longe e famílias naturais fora da enseada.
- A água acompanha a altura dos cantos e remove plantas, fios e cabos de sinal. Reflexos de água e sombras com consultas de raio no Vulkan, filtragem de primeiro plano no modo de compatibilidade e espelho planar separado das partículas na Web.
- Bosques, arcos, caldeiras de lava, fendas e salões subterrâneos. Grama e terra mais coloridas, vento e frestas nas folhas, com controle de luz filtrada.
- Inventário criativo com limpeza confirmada, balão a gás, esquilos com busca de alimento, corrida contínua, arco articulado e texturas de equipamento. Couro substitui a armadura de carvão e deborita passa a liderar em proteção e durabilidade.

## 0.1.4 · Mundo Vivo · Bosques e Forja · 26/12/2026

- Redesenhamos ferramentas, armas, armaduras, ovos, alimentos, frascos, livros e medidores. Materiais de terreno, telhados, bancadas, animais e muitas outras peças receberam acabamentos em 64 px, com opções de 32 e 16.
- Os sete minérios têm forma, distribuição e cores próprias. As galerias terminam em bolsões de minério e dão passagem para bosques de carvalhos e fungos. Os cogumelos vermelhos iluminam os blocos próximos.
- No Godot, o Criativo ganhou atalhos ilustrados e identificação sob o ponteiro. A mão mostra melhor as ferramentas. Corrigimos a amostragem dos itens ao trocar a resolução e separamos o ícone de leite do selo do Brocaço.
- Na web, corrigimos os ícones de arco, flecha e escudo e a luz ao descer. [Verificações e limites](REGRESSAO_0.1.4_BOSQUES.md).

## 0.1.4 · Mundo Vivo · Enseada · 26/12/2026

- A enseada da ponte ganhou tartarugas observáveis, peixes e lanternas ao anoitecer. O diário e as estatísticas acompanham o progresso. Os efeitos têm chaves independentes.
- Menus de nogueira, cobre e musgo. Mochila e receitas adaptáveis. Monitor explícito, dimensões limitadas à área útil e opções comuns sem redefinir a janela.
- Atlas original com três resoluções, folhagens e flores redesenhadas, novos padrões de tronco, solo e minérios e ícones revisados. A seleção permanece depois de fechar o jogo.
- Compras por lingotes de cobre e fundição nos dois motores. Transferências com Shift, divisão e distribuição com o botão direito. A fornalha web mantém entrada, combustível e saída no mundo.
- Corrida só com direção. O Godot oferece a opção de continuar até parar. O histórico recupera o rascunho e Tab percorre as sugestões permitidas.

## 0.1.4 · Rota das Lanternas · 26/12/2026

- Novo percurso solo com moinho de pás móveis, ponte iluminada, farol, cerejeira e câmara de cristais sobre cobre. As pás param com o efeito de partículas ambientais.
- O diário registra três visitas em qualquer ordem. A praça concede uma recompensa por mundo, inclusive quando o resgate fica para outra sessão.
- Iara, Bento e Luma comentam as descobertas. As falas e o diário estão em português, inglês, espanhol e chinês simplificado.
- A geração consulta apenas as caixas que tocam o chunk atual. Ao remover o bloco mais alto, uma construção atualiza a altura da coluna. O teste da produção antiga volta a usar o gerador da vila correspondente.

A 0.1.4 ganhou uma verificação alternativa do adaptador do Radmin no Windows, tratamento de IPv4 mapeado e um aviso que diferencia ausência de endereço local de falha de conexão.

Removida a luz permanente da câmera. A demo permite ativá-la só na semente 121126. Adicionados reflexos na água, sombras Vulkan mais suaves e inventário persistente na edição Three.js.

## 0.1.4 · Vila das Flores

- Iara, Bento e Luma oferecem quinze trocas e quinze falas. O estoque volta ao amanhecer e cada comerciante libera uma oferta especial depois de duas trocas.
- Pássaros reagem à aproximação, coelhos visitam a clareira e o pólen acompanha a luz do dia. Os efeitos têm controles próprios.
- Os atalhos Alt+H no Godot e H na web levam à vila. No navegador, B percorre a mochila e o espaço 8 usa os materiais ganhos.
- O catálogo em português, inglês, espanhol e chinês simplificado passou a atender também a edição web. A troca de idioma atualiza textos visíveis do HUD e falas dos moradores no Godot.

- Segurar o botão direito ao abrir um bloco interativo preserva o material na mão. Para construir contra a face de um desses blocos, agache-se.

## 0.1.4 · Mundo Vivo no Godot

- Novos mundos solo com 768 blocos de altura, cinco níveis de mineração, ilhas, árvores, chalé e fauna leve.
- Água animada, luz quente nas galerias, recorte das folhas e sombras solares opcionais na GPU.
- Agrupamento de malhas opacas, união das faces coplanares de água e prioridade vertical de carregamento.

## 0.1.4 · Mundo Vivo experimental no navegador

- Adiciona um HTML offline com terreno de Y = −256 a 511, ilhas, chalé, pinheiros, carvalhos, cerejeiras, borboletas e vaga-lumes.
- A mina conecta cinco níveis, com passarelas, tochas e sete minérios. A barra permite construir e minerar durante a sessão.
- Um Worker prioriza a direção do jogador. Lotes de terreno distante, faces contínuas de água e instâncias mantêm o raio de 16 chunks.
- Inclui [testes e comparação de geometria com o Godot](web/README.md). A versão Windows continua separada.

## 0.1.3.9 · desempenho

- O movimento recente orienta a geração local e o horizonte. A câmera desempata posições quando o jogador está parado. O F3 conserva os 60 segundos de trajeto.
- A fila escolhe apenas os chunks que cabem no envio do quadro. A superfície distante começa pela seção mais alta ocupada e mantém a paisagem provisória até concluir a coluna.
- Durante o sobrevoo, o jogo evita enviar para desenho as faces inferiores do horizonte que estão de costas. Setores sem interseção com o terreno pronto dispensam o teste da máscara por pixel.
- Paredes e terreno próximos ocultam objetos fora da vista. Folhas, água, vidro, detalhes e texturas com transparência ficam fora do cálculo de barreiras.
- Pequenos movimentos de câmera reaproveitam a margem de visibilidade da fila de terreno. Novas malhas e mudanças de projeção continuam provocando atualização.
- Faces opacas e transparentes compartilham o cálculo de vértices, UVs e índices. O jogo conserva os formatos de mundo e as preferências gráficas.

## 0.1.3.9 · polimento

- As duas mãos usam a mesma curva espelhada em primeira pessoa. Passos na água respeitam a opção de movimento da câmera. Cavalos e outros animais voltam à pose de repouso no mesmo ritmo a distâncias diferentes.
- A barra de ação some ao interromper o consumo. Avisos longos quebram linha e deixam espaço para o F3. Trocar de aba encerra a captura de teclas.
- A busca do Criativo aceita IDs exatos. O catálogo chinês recebeu os glifos ausentes.
- O pedestal do selo reaparece quando o acesso volta a carregar. Os chefes compartilham a lógica de combate, terreno e progresso aplicável a cada grupo.
- [Revisão da 0.1.3.9](REVISAO_0.1.3.9.md) com escopo, testes e limites.

## 0.1.3.9 · início da fase 9

- `/publish [port]` disponibiliza uma cópia isolada do terreno atual, com construções e escavações salvas, para convidados LAN compatíveis. Sem copiar itens, criaturas ou progresso; o anfitrião mantém o save da sala.
- Ativa `/transfer` para convidados LAN em salas compatíveis, com consentimento, vínculo prévio do convite e troca apenas depois da oferta autenticada.
- Prepara o formato de terreno para o futuro `/publish` sem transmitir arquivos brutos de save ou inventário; o compartilhamento do mundo solo continua indisponível.
- Prepara reserva experimental de destino LAN e terreno de snapshot em RAM, testados sem ativar `/transfer` ou compartilhamento do mundo solo.
- Adiciona `/ban-ip` e `/pardon-ip` à moderação do anfitrião LAN por sessão, sem listar endereços nem registrá-los no chat ou no save.
- Adiciona `/jfr start|stop`: diagnóstico solo do Godot em JSON por até 20 s, sem sobrescrever `/perf`. Não gera gravações Java JFR.
- Esclarece no chat e no painel de `/publish` que a sala LAN é separada e não inclui construções, itens ou progresso do solo.
- Adiciona `/fetchprofile name|id` no chat solo para consultar dados públicos do Minecraft por HTTPS. Mostra somente nome e UUID, sem vincular a conta ao Cuboterra.

- Adiciona `/op` e `/deop` no anfitrião LAN para delegar, só durante a conexão, a atribuição de hóspedes comuns a equipes. Não delega moderação nem controle do servidor.

- Adiciona chat de equipe na LAN (`/teammsg` e `/tm`). O anfitrião organiza as equipes da sessão e as mensagens não vão para o chat geral.

- Adiciona `/reload` às rotinas nativas e `/whitelist` à LAN persistente com convites.
- Adiciona `/clone replace` para substituir blocos simples, incluindo os espaços de ar, sem tocar o terreno natural.
- Adiciona `/publish` como atalho para configurar um lobby LAN separado, sem iniciar a rede sem confirmação.

- Define um modo sugerido para começar um mundo solo novo da mesma semente, sem alterar o personagem nem copiar o progresso do mundo anterior.

- Adiciona `/return` às rotinas nativas, com resultado assinado, falha explícita e consulta tipada. Funciona com condições, placar e agendamento.

- Completa comandos com Tab no solo e na LAN respeitando o papel do jogador. Adiciona regras de dano de queda e retorno automático seguro no solo.

- Adiciona mensagens privadas na LAN TLS compatível, limite de inatividade opcional por sessão e novas condições nativas de `/execute`.

- Adiciona Queda Suave em botas, edição visual de biomas por coluna e moderação do anfitrião LAN: encerramento seguro, banimento por perfil, listagem e perdão por código.

- Acrescenta busca de biomas, regras de surgimento natural, equipes visuais no solo e `/kick` restrito ao anfitrião LAN.

- Adiciona testes isolados pelo chat, perfil das etapas do terreno, retenção experimental de até quatro chunks em RAM e retorno tipado na rotina de desnível.

- Adiciona controles de saves periódicos por sessão, confirmação de `/save-all flush`, pacote de rotinas ativável por mundo e consultas de calendário e tempo jogado.

- Acrescenta diálogos do jogo, versão do runtime, diagnóstico em `/tick query` e armazenamento de consultas reais no placar via `/execute store`. Inclui localizador de cavalo/pônei com `/waypoint` e relatório local de travadas com `/perf`.

- Adiciona três rotinas locais a `/function` e fila persistente por tempo de jogo a `/schedule`, sem scripts externos ou execução com o mundo fechado.

- Adiciona `/spectate` para acompanhar criaturas, `/advancement` com três avanços do solo e `/recipe` para marcar receitas comuns no guia sem mudar o crafting.

- Permite entrar temporariamente no Espectador por `/gamemode` sem converter o save. Acrescenta leitura de dados do jogador com `/data` e colocação do cogumelo gigante procedural no Criativo com `/place`.

- Adiciona `/spreadplayers` com destino seco e carregado, `/stopwatch` persistente por tempo de jogo e `/loot` com a tabela de baú comum da vila. O saque é entregue inteiro ou não altera a mochila.

- Adiciona `/ride` para montarias próximas com desembarque em chão livre, `/attribute` para velocidade terrestre persistente e `/tellraw` para texto literal local.

- Adiciona `/worldborder get/set/add/center`: limite quadrado persistente para andar, pular, nadar ou voar sem montaria no solo. Se a borda mudar com o jogador fora, ele pode voltar andando.

- Adiciona `/clone` com cópia seletiva, `/fill outline` e `/rotate`. Protege a área completa de murais contra construções por comando ou pela oficina. Adiciona três efeitos visuais locais com `/particle`.

- Adiciona experiência persistente com nível e barra, mineração e combate em Sobrevivência e os comandos `/experience` e `/xp` no solo.

- Implementa 16 nomes adicionais de comando Java em mundos solo: invocação, inventário, respawn, regras, placar/gatilhos/tags, execução condicional, títulos, barras, sons, sorteio, dano e morte. Adiciona Afiação I–V, Queda Lenta e Saturação; veja COMANDOS.md para os limites.

- Amplia inglês, português brasileiro, espanhol e chinês simplificado para F3, HUD, inventário, nomes de itens e blocos, diálogos, pintura e outras interfaces de mundo.
- Amplia o chat solo com sintaxe inspirada no Minecraft Java e ajuda/contexto localizados; preserva aliases em português e as restrições de LAN.
- Ao atravessar chunks, o terreno pula a consulta aos vizinhos para malhas limpas que permanecem no mesmo nível de detalhe.
- As teclas 1–9 do inventário passam a trocar pilhas mesmo com um slot vazio, sem equipar itens incompatíveis nem inserir na saída da fornalha.
- F, quando livre, troca as pilhas das mãos sem mudar a mão ativa. K preserva a mecânica original. Ctrl+Q reconhece o modificador do próprio evento.
- Agachar preserva o apoio ao andar junto de bordas, inclusive ao soltar a tecla de andar, sem impedir a descida de uma laje.

- Ao acordar com o corredor bloqueado, moradores usam uma saída lateral livre ou permanecem na cama até que uma saída abra.
- QA: corrige teto baixo de barco ocupado, impulsos ao nadar em água aberta e rota do ferreiro.
- Redesenha alavanca e cabos conectados no piso. O dispensador ganha estoque 3×3, disparo de flechas e manuseio de água.
- Alinha jogador e moradores à cabeceira, com o corpo apoiado no colchão e câmera sob o teto.
- Liga trilhos em rampa, facilita embarque e adiciona trilho energizado.
- Exige irrigação na rebrota do trigo e mantém cavalos selados andando na área ativa.
- Refaz as armaduras vestidas com texturas pixeladas, placas, rebites e ombreiras; não muda atributos, receitas ou ícones.
- Corrige cavalo montado na água e a passagem de laje para bloco inteiro a pé e montado.
- Adiciona Espectador na criação solo e seleção de blocos pelo botão do meio.

- Inglês por padrão e seletor persistente com espanhol, português brasileiro e chinês simplificado.
- Tradução inicial no menu principal, menus de mundos, configurações e pausa principal; itens, receitas e quests ficam para a próxima rodada.

## 0.1.3.8 · início da fase 8

- Limite de FPS e economia fora de foco no menu Gráficos.
- O barco estabiliza a guinada com os dois remos e desacelera mais cedo ao soltá-los.

## Transporte solo

- Embarque por contato no barco e vaga separada para o passageiro. Trilhos planos em reta/curva e carrinho montável, com reabertura.

## Estabilidade e Godot 4.8

- Mantém Compatibility e fixa a versão oficial 4.8 no compilador da build.
- Divide o autosave de terreno sujo em uma chave por quadro; salvar manualmente e sair continuam usando o caminho de gravação completo.
- Evita replanejar o horizonte por oscilações mínimas de altura, reduz releituras após edições e distribui os recálculos de rota dos animais.
- Corrige a flutuação do barco ocupado e vazio. A ou D rema e vira; A+D avança reto. W/S não acionam os remos.

## Polimento dos ovos e bugs de jogo

- Sete ovos de chefes seguem o recorte, o contorno e a grade de 2×2 px dos ovos existentes. Cada casca traz cores e marcas do próprio chefe.
- Não é mais possível colocar um bloco dentro de um chefe vivo; outro ovo ainda pode substituir o chefe de treino.
- Perfil de personagem usa a opção padrão de luvas se um arquivo alterado tiver um valor de tipo inválido.

## Inventário

- Rolar sobre o catálogo Criativo não adiciona itens. A roda percorre a lista; clique direito coleta uma unidade e clique esquerdo coleta uma pilha.

## Iluminação dos modelos 3D

- Configura a luz ambiente dos materiais usados pelos chefes, que ficavam pretos mesmo de dia. A noite continua mais escura; o terreno mantém o shader anterior.

## Ovos dos sete chefes

- Brocaço, Dona Brota, Vitral, Barão das Comportas, Ferrúm, Ardelume e Odran ganham ovos no Criativo solo, com ícones próprios. Os chefes de treino não dão selos nem alteram a campanha.

## Compilação local da fase 7

- O `build_windows.bat` aceita caminho entre aspas copiado do Explorer, informa a etapa que falhou e grava `FINAL_GAME/compilacao.log`. Substitui o EXE anterior só após auditar os dados incorporados. O iniciador de PCK agora aponta para o compilador quando usado com um ZIP de fontes.

## Oficina industrial · revisão da fase 7

- Funis não travam por um tipo sem vaga. O painel retira só o que cabe e avisa quando falta espaço. O guincho não reage à reativação de chunks e preserva um comando pendente de abertura ou fechamento no save.
- Melhora a leitura de entrada e saída, a carga no painel e o feedback sonoro da oficina. O dispensador não repete um pulso ao reabrir o mundo ou recarregar um chunk.
- O guincho 3×3 ganha manivela de três voltas que funciona sem bateria, preservando o motor elétrico.
- Inclui pistões, bancada automática, prensa, triturador, funil, dispensador e guincho.
- Separa alimentação de bateria dos sinais de alavanca, placa, botão, repetidor, inversor e fio de comando.
- Acrescenta montagens verificáveis de porta 2×2 e 3×3.

## 0.1.3.7 · fase 7 nos fontes

- Primeiro circuito elétrico experimental em mundos solo: módulo configurável como fio, gerador eólico, bateria, lâmpada ou gerador hidrelétrico.
- A Pedra Filosofal catalisa carvão para carregar baterias e transmutar armaduras de tulameenita.
- A tulameenita com Proteção III supera a armadura de diamante com o mesmo encantamento, sem inverter o equilíbrio sem runas.
- A receita da Pedra é liberada pelos seis selos registrados no mundo.
- A Bancada de Poções prepara cura, fôlego e resistência com fórmulas próprias.
- Clérigos, magos e bruxas oferecem missões com escolha de livros. Casas de clérigos e magos ganham três estilos cada, em mundos novos.
- Refaz escudo pintável, arco articulado e cinco barcos de mão em 3D; dá volume aos ícones planos e aproxima mobília portátil da forma colocada.
- Diferencia três especialistas e sete chefes por silhueta, detalhes voxel e 30 efeitos espaciais originais; preserva os avisos, o dano e a câmera.
- A bancada de poções tem suporte de cobre e frascos na mão e no mundo, sem mudar o bloco nem o save.

## 0.1.3.6 · LAN experimental

- Torna a lotação de uma sessão LAN configurável: 2 a 24 jogadores totais, sete por padrão. Acima de sete é experimental.
- Permite escolher a interface da sessão e usar o IPv4 literal do Radmin VPN em rede privada.
- Acrescenta mundo LAN persistente separado dos saves solo: tábuas, estoque e posições ficam sob responsabilidade do anfitrião.
- Sessões jogáveis usam TLS e convites individuais. O jogo não distribui endereços entre convidados.

## 0.1.3.5 · encerrada nos fontes, sem release

- Reforça os tetos soltos sobre rampas naturais novas da Mina, sem alterar água, traçado ou arquivos já gravados.
- Consolida o fechamento da fase 5 nos fontes e o gate curto no Linux; mantém a validação gráfica e a exportação separadas.
- Corrige eventos remanescentes ao trocar de região no mesmo instante da derrota. O novo combate não perde seu ator selecionável e a vitória fica na região de origem.
- Integra a saída da Mina pelo atalho e a galeria natural até as Grutas das Raízes à campanha testada, deixando quatro cortes técnicos.
- Retira um corte do teste dos sete chefes: Ferruginosas → Fornalhas é percorrido a pé no mesmo save.
- Revalida Odran no Normal em uma cópia do checkpoint legítimo, sem alterar IA, combate ou formato.
- Adiciona verificações da ligação seca Ferruginosas → Fornalhas pelos controles, sem mudar a geração.
- Revalida a jornada e os polimentos juntos em v3/CBT1; corrige uma declaração duplicada na fixture da Dona Brota, sem tocar produção. Acrescenta a checagem manual para janela.
- Brocaço: o visor mostra a preparação em segmentos e o atordoamento em traço partido, sem mudar a investida, as poses ou a mira na broca.
- Dona Brota: contorno fixo e raízes desenhadas no aviso, separados da erupção 3D. Pausa e saída limpam o efeito sem alterar o golpe.
- Barão das Comportas: trilhos fixos, setas animadas no aviso e crista de espuma após o sinal real. Pausa e saída do duelo preservam o estado da bacia e o combate original.
- Ardelume: leque com contorno permanente e cinzas no aviso; crista distinta durante o sopro. Pausa e retirada limpam ou pausam o efeito sem mudar o golpe.
- Ferrúm reutiliza até três ordens das placas no mesmo duelo, com apenas uma malha desenhada por vez. O cache fica no encontro e não é gravado no save.
- Ferrúm: contorno duplo na próxima placa, indicação curta de impacto e hachuras nas placas que já dispararam. A marca só avança com um impacto confirmado; sem alterar arena, dano ou timing.
- Vitral: contorno fixo e setas em movimento durante o aviso; barras e losango no impacto. O efeito respeita pausa e cancelamento, sem mudar área, tempo ou dano.
- Jardins de Lumélia em salões naturais aptos, depois das outras variantes. Vegetação com formas voxel, bateladas por chunk e apoio fixo. Sem mudar iluminação, colisão, terreno, saves ou trial CBT2.
- Adiciona a regressão dos sete chefes em um único save normal: seis coletas naturais, ritual, vitória e pórtico após reabrir. O primeiro ensaio encurtava seis ligações entre regiões; não alterava o jogo.
- Odran pode ser desafiado em um segundo altar após o ritual. Sua coroa avança com uma abertura segura que alterna abaixo de meia vida, sempre no próximo aviso. A vitória restaura visualmente o pórtico e persiste no save, sem mudar blocos.
- Jardim Petrificado e ritual de Odran: altar verifica os seis registros de coleta e abre uma vez por mundo sem consumir troféus.
- Adiciona o Selo da Brasa (ID 394), uma coleta natural por mundo em Fornalhas onde Ardelume já foi vencido.
- Ardelume nas Fornalhas aptas: duelo voluntário, leque anunciado, arco em avanço, guarda exposta e vitória por região; sem lava, item ou alteração de terreno.
- Primeiro visual das Fornalhas da Terra: chaminés de rocha e detalhes em âmbar sobre piso natural, sem lava, emissor de luz, colisão, itens novos ou mudança de save.
- Adiciona o Selo da Magnetita (ID 393), coleta única por mundo em Galerias onde Ferrúm já foi derrotado.
- Ferrúm nas Galerias Ferruginosas aptas: três marcas numeradas, impactos em ordem, guarda exposta e vitória persistente, sem novo item.
- Adiciona o Selo da Maré (ID 392), de coleta natural única nos Lagos onde Barão já foi vencido.
- Barão das Comportas nos Lagos aptos: duelo voluntário, faixa e crista sincronizadas e vitória por região. Sem selo físico ou alterações na água.
- Lagos do Silêncio em novos mundos normais: bacia pequena de água real, acesso seco e juncos de margem. Sem migração de mundos existentes ou alteração do trial CBT2.
- Adiciona o Selo do Prisma (ID 391), uma coleta natural por mundo em uma Catedral onde Vitral já foi vencido. Reutiliza o protocolo de coleta da Dona Brota.
- Adiciona Selo da Raiz Desperta (ID 390), coletável uma vez por mundo em uma Gruta vencida da Dona Brota. O selo aguarda na Gruta se a mochila estiver cheia.
- Descarta cliques de ataque e uso pendentes ao pausar, em vez de aplicá-los ao voltar.
- Vitral nas Catedrais com piso apto: pedestal voluntário, duas faixas visuais no piso (sem iluminação dinâmica), guarda que só abre após a refração e vitória persistente. Sem novo item.
- Primeiro visual das Catedrais de Cristal: agulhas opacas em salões raros e altos, sem luz adicional, minério novo ou alterações no terreno salvo.
- Primeiro visual das Galerias Ferruginosas: crostas secas em paredes naturais, sem mudar minério, colisão ou saves.
- Dona Brota nas Grutas com arena apta: desafio por interação, erupção anunciada, janela de vulnerabilidade e vitória por região, sem novo item.
- Primeiro visual das Grutas das Raízes em salões naturais secos: raízes e musgo locais, sem colisão ou mudança nos blocos e saves.
- CBT2 integrado de forma experimental apenas em mundos de teste isolados: leitura dos dois formatos e gravação de chunks modificados. CBT1 continua padrão; sem migração automática ou IDs amplos no jogo.
- Mina com rampa caminhável quando a geração encontra uma boca seca, somente em mundos novos com layout 2 e metadados v3. Sem migração de chunks.
- Brocaço gira gradualmente para carregar, antecipa a investida com agachamento, reage ao dano e desacelera a broca ao cair.
- Grade e pedestais da mina, interação com linha de visão, sinais sonoros posicionais e alcance de combate até a borda da arena. Portões passam a reutilizar a malha quando chunks entram e saem.
- Proteção do último backup legível contra falhas de gravação. Metadados de versão futura não recorrem ao backup antigo.
- Brocaço em mundos novos: a chave abre a arena, a investida pode ser esquivada e o atordoamento abre uma janela de dano. A vitória abre o atalho e mantém o Selo do Sino Partido disponível se a mochila estiver cheia.
- Salões e galerias ligados por região em mundos novos, primeira Mina do Sino Partido e proteção de arquivos de chunk. O codec CBT2 está em avaliação.

- Início da fase subterrânea. Menu e verificação de versão de check_lake atualizados juntos.

## 0.1.3.4 · encerrada nos fontes

- Nado horizontal com recuperação lateral, cotovelos e joelhos articulados, alcance alternado das mãos e transição de postura.
- Biblioteca local com até 48 perfis, cópias, renomeação e exclusão confirmada.

- Editor com prévia giratória, cores fixáveis, estilos, pintura por peça e PNG. O perfil acompanha as duas câmeras, as mãos e a mochila.
- Pelagens, crinas e marcas herdáveis. Agrupamento das caixas por articulação com cache limitado a 384 malhas.
- Cores de guarda por vila, íris individuais, aljava, bolsa mercantil, avental de ordenha e proteção de apicultor.

- Jogador com piscadas, respiração, corrida, agachamento, aterrissagem, nado e alinhamento à sela e ao banco do barco.
- Fauna com movimentos de cabeça, orelhas e cauda, flutuação de abelhas e transporte visível da noz. Detalhes de repouso têm frequência limitada por distância.

## 0.1.3.3 · renderização na vila

- O horizonte mantém as faces verticais em dois lotes por setor. A câmera pode dispensar um lote por inteiro e reativá-lo ao cruzar a região, inclusive depois de um teletransporte.
- Flores distantes usam quatro triângulos por planta, visíveis dos dois lados. Os grupos fora da câmera e os inteiramente cobertos por chunks locais podem ser descartados.
- A segunda faixa de árvores usa setores de 128 blocos para reduzir as chamadas. A faixa mais próxima mantém os setores de 64 blocos.
- Montagem de índices por lote, cores compartilhadas pelos workers e reaproveitamento de modelos de árvores nos setores maiores. O envio verifica o tempo entre os lotes de cada setor e a atualização da máscara considera os limites das malhas.
- Armários, estantes e outros recipientes preservam a pilha em trânsito ao salvar com a mochila cheia e espaço para devolução. A grade fecha quando o recipiente aberto é quebrado.
- Teste gráfico reproduzível na semente 1557406479 e verificações de faces, flores e reativação da máscara.

## 0.1.3.3 · ferraria, voo e diagnóstico

- Ferreiros com martelo animado, expediente, estoque privado, fabricação e venda de tesouras, recebimento de ferro e consertos com confirmação. Os serviços preservam os atributos das peças e o estoque continua protegido.
- Geração próxima e visível com prioridade no pool de threads. O horizonte antecipa a direção do voo, cobre lacunas, mantém uma reserva para giros e troca cada região completa. O detalhe final segue os mesmos níveis de distância.
- Setores de 64 × 64, paredes coplanares unidas, reutilização de modelos de árvores e descarte de setores inteiramente cobertos pelos chunks locais. Cópias verticais limitadas às seções solicitadas e suas bordas.
- Menos recálculos de prioridade e postura das criaturas. A fila de geração descarta pedidos de regiões que saíram da memória.
- F3 com tempos de quadro, frequência, VSync e estatísticas de desenho. Testes de voo normal, voo rápido, retorno e renderização em cena fixa.

## 0.1.3.3 · ampliação de construção e vilas

- 297 itens no Criativo e 210 receitas estáticas. Filtros de catálogo, busca por nome ou ID e livro de receitas com tábuas misturadas.
- Lajes, escadas orientáveis, pilares, cercas e pisos em oito materiais. Dez pigmentos, lã tingível, concreto e vidro coloridos.
- Bétula, nogueira, centáurea e margarida. Portas, alçapões e barcos de quatro espécies adicionais. Remos animados e direção persistente.
- Novas falas, ordenha, colheita, coleta de mel, estoques individuais, compra por cobre e defesa da vila contra agressões do jogador. Ajuste da passagem compartilhada na volta às camas.

## 0.1.3.3 · conclusão nos fontes

- Transporte de fontes com balde de ferro e união de duas lajes em pedra.
- Armário e estante com 27 espaços individuais, acesso a receitas pela estante e integração em casas novas.
- 196 espaços no Criativo e 112 receitas. Auditoria de gravação e leitura das pilhas, retirada de conteúdo e reabertura dos móveis.

## 0.1.3.3 · primeiro incremento

- Luz de 1 a 9, nascimento em cavernas escuras e sob luar, proteção por emissores locais e cinco dificuldades no menu de pausa. O bloqueio do Hunger Games permanece até a morte.
- Moradores da mesma casa escalonam a partida. Quebrar a cama acorda o ocupante no local. Abelhas saem por posições distintas quando possível. Esquilos sem toca permanecem no mundo.
- Fontes com saída livre retomam o fluxo mesmo ao salvar antes da primeira atualização. O formato dos chunks e os IDs da água permanecem iguais.
- Nova suíte de água e verificação independente dos IDs 23 e 34–41. A suíte de montarias aguarda a restauração da sela e da carga por até 180 quadros de física.

## 0.1.3.2 · fase 2 encerrada nos fontes

- Cama manual com dois blocos, sono até as 7h, mesas de fabricação e assentos. Moradores usam a aproximação da escada, fecham as portas após a passagem e começam a voltar às 18h30.
- Colisão local entre jogador, humanos e hostis, reação visual ao dano, fuga a 5,2 blocos/s e retorno a 3,25. Arco dos arqueiros com pivô próprio no punho.
- Lavradores e apicultores com lotes, coleta e barris de produção. Falas e conversas contextuais. Os dez ovos antigos seguem a estética dos três novos.
- Comidas 367–370 e escudo 371. Defesa frontal, brasão RGB8 copiado do quadro, desgaste, animação e transporte entre pilhas. Esqueletos têm recarga de 2,25 s e recuo menor no alvo que zumbis.
- Luz portátil no material do terreno, postes de rua e dificuldade Complicado. Dificuldade antiga 3 migra para Difícil 4. O novo campo difficulty_v2 distingue os formatos.
- 192 itens no Criativo e 109 receitas estáticas. Nove suítes de fontes. Sem pacote de publicação.

## Correções após testes da 0.1.3.1

- Noz e três ovos na paleta, com ícones próprios e auditoria independente de registros e slots.
- Rotas até portas, camas de duas células com estados internos 103–106, quartos mobiliados, sono visível, despertar e volta após fuga. Novas casas em lotes livres quando faltam vagas.
- Cavaleiros retomam perseguição e buscam alcance adjacente. Esqueleto com arco preso à mão e deslocamento na recarga.
- Horizonte próximo reutiliza plantas, pisos e prédios da vila. Flores em MultiMesh, perspectiva atmosférica e ajuste de propriedade das faces na borda.

## Fase 1 concluída nos fontes · 0.1.3.1

- O retrato acompanha o cursor e conserva o arraste. Arco e flechas têm receitas, modelos e uso em combate. Esqueletos podem surgir à noite. Vilas grandes ganham dois arqueiros.
- Esquilos recolhem uma noz por toca. O terreno conserva a noz ao salvar.
- Horizonte com colunas de um bloco na faixa próxima e regras compartilhadas de vegetação. A exibição do chunk aguarda a primeira malha e mantém a cobertura durante reenvios.

## Texturas e casas · 0.1.3.1

- Filtragem por distância, escala de um bloco no horizonte e savana menos saturada. Nascimento em solo natural, defesa contra alvos acessíveis e camas com estrado e travesseiro.

## Bosques e diagnóstico na 0.1.3.1

- Um item de pétala para todas as quantidades. Cada clique acrescenta uma até sete e a quebra no Sobrevivência devolve o total.
- Redução de densidade e espaçamento de cerejeiras. Os sete estados antigos agora desenham pétalas separadas no chão.
- F3 usa contadores de memória dos dados do mundo quando a medição estática do motor é insuficiente.

## Vilas e interações · 0.1.3.1 em teste

- Encontros em duplas, até seis destinos sociais na praça e retorno escalonado. Zumbis perseguem moradores. Civis fogem e dois cavaleiros humanos de armadura defendem a vila.
- Escadas apoiadas com vão no piso superior, fachadas com pilares, provisões nos recipientes gerados e preservação do saque.
- Portas nos dois eixos, abertura pelas duas metades, mira de perto em alçapões e sons distintos de abertura e fechamento.

### Correções em teste na 0.1.3.1

- Recuperado o solo sob as copas de cerejeira na malha simplificada. Corrigidas as texturas de troncos e folhas na área local e no horizonte.
- Quadros novos e salvos exibem as cores da pintura e da madeira independentemente da iluminação da cena.

## 0.1.3.1 · desenvolvimento

- Shift + K alterna a mão ativa sem transferir itens. Poses de blocos, ferramentas e itens planos espelhadas e animação de equipar nas duas mãos.
- Mochila com retrato 3D giratório, equipamento e seleção ativa. O cursor acompanha eventos do mouse. A prévia usa uma cena isolada e renderiza sob demanda.
- Balanço ajustável, passada suavizada e amortecimento visual ao pousar. Atualização de poses limitada à câmera ativa.

## Fechamento da 0.1.2 · 13 de dezembro de 2026

- Meta de 4 GiB para memória monitorada pelo motor. Fila do horizonte prioriza regiões pendentes e reutiliza superfícies em RAM.
- Câmera e mira reutilizam os resultados enquanto posição, direção e terreno permanecem iguais. Itens e fornalhas respondem à ativação e desativação de chunks. O salvamento escreve os chunks alterados e reaproveita a imagem comprimida de cada quadro.
- Revisão de divisões inteiras, limites de IDs e desligamento do áudio.

## Pintura e céu da 0.1.2

Quadros de 128 × 128 com 12 pigmentos, linha e pincel. O céu passou de 48 para 80 grupos de nuvens. Regiões climáticas de 128 × 128 chunks duram dois ciclos.

A aceleração do voo responde ao Ctrl durante o deslocamento. Ctrl com a cabeça submersa ativa braçadas nas duas câmeras.

## 0.1.2 · 13 de dezembro de 2026

- Menu Jogar reúne seleção e criação de mundos. Golpe crítico na descida, reação vermelha e queda animada ao morrer.
- Cavalo com dorso de cerca de 1,7 bloco, filhotes por ovo com Shift, reprodução de Ness e oito cortes de carne com preparo na fornalha.
- Primeira implementação de vilas medievais com cinco faixas populacionais, caminhos, construções regionais, moradores e horários. Adicionados 24 blocos, 24 receitas e o comando /vila.
- Novos mundos com quatro biomas adicionais e escalas ampliadas. Clima regional persistente. Cerejeiras com pétalas animadas e sete camadas de solo. Sol e Lua no shader do céu.

Shift + clique esquerdo transfere pilhas entre mochila e barra rápida. K agora transfere o item ao alternar de mão, com troca de pilhas quando ambas estão ocupadas.

### Correção de pausa e fauna · 0.1.2

Esc pausa também no Criativo. Gráficos fica em Configurações. Cliques rápidos são guardados até a física. Golpes do jogador acionam a voz diretamente no SFX. A mira considera cabeça e garupa dos equinos. Fuga curta de reserva se a rota falhar.


## 0.1.2 · 12 de dezembro de 2026

- Nove efeitos curtos de reação. O pônei usa a voz do cavalo com altura diferente. O zumbi usa áudio espacial e o golpe fatal dispara apenas a morte. Oito emissores dão preferência às reações.
- Fuga terrestre considera deslocamento lateral diante de obstáculos e reduz velocidade nas curvas. Zumbis mudam de direção ao encontrar uma borda durante o passeio.
- E abre o inventário pessoal e inclui os alforjes quando montado. Tab perdeu o atalho. Bancada, baú e fornalha abrem com o botão direito. Shift desmonta.
- Sela visível, movimento lateral, subida automática de um bloco com verificação de altura e nove espaços persistentes por montaria. Grafia do item corrigida para Sela, ID 325 mantido.
- Nova suíte de integração em tools/check_ai_audio.gd. Consulte PROJECT_STATE.md para cobertura e limitações.

## 0.1.1 · 12 de dezembro de 2026

Registro consolidado da sessão. O [guia](README.md) descreve os recursos acumulados. A [matriz de testes](PROJECT_STATE.md) delimita o que foi exercitado.

### Mundo e desempenho

- A reativação de chunks passou a usar índices esparsos preparados na geração, com retomada distribuída. A medição isolou picos na travessia entre chunks.
- Nuvens instanciadas, céu em gradiente, ajustes de sombreamento, texturas de 32 px, animações de ferramentas e modelos de animais.
- Areia, cascalho, cimento sujeito à gravidade, concreto por contato com água, pedra lisa e tijolos.

### Jogabilidade

- Rotas terrestres penalizam bordas e evitam água e vãos. Reação ao dano com fuga e voz, pelagens, corações de reprodução, voo de abelha, saltos de coelho e nado de Ness. Ajuste da saída da água.
- Gravações de animais e efeitos adaptados para hostis, com créditos. Combate entre zumbi e guardião no Criativo.
- Ninhos, colmeias, visitas persistentes, frasco, mel, favos e tesoura. Catálogo integrado aos registros.
- Troca numérica de pilhas preservando atributos, paleta reutilizada, estante de receitas e gráficos reunidos no Esc. Simulação mantida no Criativo.
- Novas verificações de catálogo, ambiente, fauna e desempenho. Correções no analisador local para enums, sinais, métodos herdados e cabeçalhos multilinha.

As notas antigas em CORRECOES.txt descrevem o histórico de carregamento. Não há atribuição de versões anteriores sem evidência.
