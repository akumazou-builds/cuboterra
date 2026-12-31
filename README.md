# Cuboterra 0.1.5 · O que espreita abaixo de nós?

## 0.1.5 · Montagem de geradores elétricos

Na bancada, fabrique o **Gerador eólico** (2 lingotes de cobre, 2 de ferro, 1 tábua), o **Gerador hidrelétrico** (4 tábuas, 2 lingotes de ferro, 1 de cobre) e três **Pás de moinho** (a receita existente rende uma: 3 tábuas, 1 graveto, 1 lingote de cobre). A **Lâmpada elétrica** usa 2 vidros, 1 cobre e 1 ferro, em grade 2 × 2.

- Coloque o corpo e aponte a face com encaixe para o espaço livre. Use uma pá de moinho no gerador por vez; as três entram nas posições do eixo. Pode montar mesmo com a área obstruída. Para gerar, deixe livres os 49 espaços do quadrado frontal de 7 × 7 e o céu acima. Um bloco pode ser colocado nesse quadrado; ele para o rotor, e tirar o bloco libera o giro.
- A roda hidráulica é um modelo de madeira e ferragens de 3 × 3 à frente do corpo, inspirado na roda de correnteza medieval (undershot). Instale o corpo na margem, com o eixo perpendicular à correnteza; deixe os blocos inferiores do rotor em água horizontal realmente corrente, que entra por um lado e segue pelo outro. O rotor deve estar livre de sólidos. Água parada, corrente axial e água apenas acima da roda não acionam a montagem nova. A roda gira mesmo sem consumidores conectados; a água segue sob as pás, com espuma e gotejo breve ao nível da água, sem subir até o topo. Desligar **Ondas na água** ou a qualidade que oculta efeitos desativa o efeito; a opção de animação de pás controla o giro visível, sem cortar energia. A potência hidráulica continua em 4 unidades/s; a eólica depende do vento, até 5/s.
- A fiação conserva a receita e a abertura por cobre. Os corpos novos não trocam de função para produzir equipamento grátis; o módulo de rede pode alternar condutor/bateria. Os dispositivos antigos conservam a função gravada. [Regressão](REGRESSAO_0.1.5_MONTAGEM_ELETRICA.md).

## 0.1.5 · Água corrente e geração hidráulica

Uma fonte pode se recompor quando tem duas fontes vizinhas na mesma altura e apoio sólido ou de água parada abaixo. Retire o bloco que interrompe uma piscina ou rio e espere os passos de simulação. O sólido não é apagado pela água. Com uma única fonte, a corrente tem alcance limitado e pode drenar quando sua alimentação for retirada. O gerador legado precisa de água em movimento em uma das faces; a roda de correnteza montável exige fluxo lateral inferior (veja acima). Água parada não gera energia. [Testes e limites](REGRESSAO_0.1.5_AGUA_HIDRO.md).

## 0.1.5 · Eletricidade

Na bancada, alinhe de cima para baixo **lingote de cobre, vidro e lingote de ferro** para obter dois módulos elétricos. No Criativo, procure o módulo na mochila. Monte uma fileira de quatro blocos tocando pelas faces. Mire com a mão vazia e use o botão direito ou **Usar** no celular.

| Posição | Usos após colocar | Função |
| --- | ---: | --- |
| 1 | 1 | Eólica ao ar livre, de 0 a 5 unidades/s conforme o vento |
| 2 | 0 | Condutor. Use um lingote de cobre para interromper ou religar sem gastar o lingote |
| 3 | 2 | Bateria de 12 unidades. Cada barra indica até duas unidades |
| 4 | 3 | Lâmpada de 1 unidade/s |

Com a bateria cheia, abra o condutor. Uma lâmpada isolada da geração tem 12 segundos de reserva. Trocar a função ou quebrar a bateria descarta a carga.

Para experimentar uma hidrelétrica de módulo legado, use quatro vezes em um módulo antigo (a montagem nova utiliza sua receita dedicada). Coloque água com um balde dois blocos atrás da roda, em uma canaleta com piso e laterais. A corrente que chega ao aparelho rende 4 unidades/s. Água parada junto ao aparelho rende zero. Faça um balde com três lingotes de ferro ou use o balde de água do Criativo.

Consulte [os testes e as diferenças entre motores](REGRESSAO_0.1.5_ELETRICIDADE.md).

## 0.1.5 · Fios do Farol da Sakura

Na torre da 121126, a fiação acompanha o reboco e os tijolos. Cortar o fio com a picareta preserva a parede e desliga as luzes após o corte. Com o módulo elétrico na mão, mire na parte do revestimento que ficou entre as pontas e use o botão direito ou **Usar**. Se a parede também foi removida, recoloque o bloco original antes de reparar o fio.

## 0.1.5 · Horizonte em blocos na Web

O horizonte no celular e no navegador voltou a ter degraus, texturas do terreno e árvores. A distância ativa e o horizonte de 32 a 256 chunks continuam independentes. As novas malhas vêm da mesma seed. Basta reabrir a página para ver o resultado no seu mundo.

## 0.1.5 · Farol da Sakura e pás de moinho · 31/12/2026

Na seed **121126**, visite o farol com **Alt + L** no Criativo do Godot, **L** no navegador ou **Viagens → Farol da Sakura** no celular. Entre pela porta junto às duas turbinas. Acione a alavanca de cobre à esquerda com o botão direito ou **Usar**. A luz da entrada indica se a linha está alimentada. A escada de madeira leva à lente. O feixe dá uma volta a cada 12 segundos enquanto a lâmpada superior recebe energia.

**Uma pá por receita.** Use três tábuas, um graveto e um lingote de cobre na bancada. No Godot, ponha duas tábuas lado a lado, o graveto e a terceira tábua logo abaixo, e o cobre abaixo do graveto.

1. Construa uma parede ou poste e escolha a lateral de um bloco alto. Deixe livre o disco de giro logo à frente, com seis blocos de folga para cada lado, acima e abaixo.
2. Use uma **Pá de moinho** por clique ou toque na mesma face. As primeiras três ficam paradas. A quarta completa o rotor da 121126. O apoio e a construção permanecem no lugar.
3. Para retirar uma pá, mire no eixo de mão vazia. No Godot, agache e use o botão direito. Na Web, use o botão direito ou **Usar**. Desmontar um moinho instalado pelo kit antigo devolve quatro pás no modo Sobrevivência.

[Verificações e limites do farol](REGRESSAO_0.1.5_FAROL.md)

## 0.1.5 · Visibilidade nas cavernas

Na mina, pressione **F3** para ver quantas seções próximas estão ocultas. Abra uma passagem, atravesse a galeria e volte a fechar a entrada. Cada seção cobre 16 × 16 × 16 blocos. Espaços pequenos dentro de uma mesma seção podem continuar desenhados juntos.

**F3 + A** refaz a imagem do terreno usando os blocos atuais. No celular, abra **Vídeo → Terreno → Recarregar terreno**. A malha anterior continua visível até a nova ficar pronta. Essa ação preserva o mundo e não restaura construções já quebradas.

[Comparação com a Brisa e limites do teste](REGRESSAO_0.1.5_VISIBILIDADE.md)

## 0.1.5 · Moinho das Flores · 30/12/2026

Na Vila das Flores, a casa junto ao moinho recuperou a parede e o telhado. Entre na torre grande para usar a bancada e procure trigo e frutas na horta dos fundos. Para a **torta de maçã**, use duas maçãs sobre dois trigos. Para a **tortinha silvestre**, substitua as maçãs por duas frutas silvestres.

[Conferir testes, versões e limites](REGRESSAO_0.1.5_TORRE.md)

## Polimento Web e iPhone — 30/12/2026

O vidro do Mundo Vivo agora preserva a transparência da textura, sem esconder os blocos atrás dele. As duas tortas ganharam silhuetas 3D distintas — treliça dourada na de maçã e frutas na tortinha silvestre — e o navegador passa a oferecer os alimentos correspondentes, com as receitas e valores de fome do Godot.

Na Vila das Flores, as pás do moinho têm folga da casa ao lado. Há também uma pequena horta de trigo e frutas silvestres. O moinho da Rota das Lanternas é uma estrutura decorativa compartilhada pelos dois motores; ele ainda não é um item fabricável.

O [guia Web e iPhone](web/README.md) explica os controles e o procedimento de compilação. A campanha da Vigília dos Sete permanece disponível nas duas páginas a partir do mesmo HTML. A paridade total de mecânicas com Godot ainda não está concluída.

## Vigília dos Sete · fechamento local da 0.1.5

Comece em Sobrevivência, Mundo Vivo, seed **121126**. Em **J → Diário da Descida → Seguir objetivo**, siga a bússola até a mina. No celular, abra o livro junto à mochila. O caminho está no próprio mundo. Normal e Estendido mudam o tamanho dos biomas.

Cada selo recuperado deixa uma lanterna na praça da Vila das Flores. Depois de restaurar o Jardim, siga o **Guia da vila** pela espiral e abra o diário no centro da praça. Escolha **Tocar o sino** e olhe acima dos telhados. A festa pode ser repetida sem gastar os selos. Quem já venceu Odran pode voltar diretamente à praça.

A [verificação da entrega](REGRESSAO_0.1.5_VIGILIA.md) separa a campanha, o desempenho, os limites de cada versão e os testes ainda pendentes. O [guia Web e iPhone](web/README.md) explica controles, compilação e armazenamento local.

## Toque e câmera · 0.1.5

O site e a edição iPhone agora compartilham a mesma página. No celular, arraste a paisagem para mirar e empurre o controle esquerdo até a borda para correr. Use o livro para abrir o Diário da Descida e a mochila para equipar e encantar.

Em **Pausa → Vídeo → Balanço em primeira pessoa**, escolha entre 0 e 100%. O padrão é 70%. Consulte o [guia para jogar no celular](web/README.md) e os [resultados da rodada](REGRESSAO_0.1.5_TOQUE.md).

## Caminho de Volta · 0.1.5

Na seed **121126**, saia da clareira e abra **J → Diário da Descida → Seguir objetivo**. A seta aponta para a próxima curva da espiral. Na Galeria Perdida, procure a chave do Sino Partido. Depois da vitória, o atalho dá acesso ao caminho dos salões.

Para voltar com o saque, escolha **Guia da vila** na mesma aba. A casinha acompanha o trecho atual e a distância até a próxima mudança de direção. Passe pela margem do lago, suba a espiral e siga a estrada de flores. O guia se apaga ao entrar na praça. Você pode trocar de direção no diário ou desligar a orientação a qualquer momento.

[Percursos e resultados desta entrega](REGRESSAO_0.1.5_VOLTA.md)

## Impulso e mineração · 0.1.5

- **Corrida**. Avance com W, toque em Ctrl e tome dois ou três blocos de embalo. Aperte Espaço perto da borda. Em piso nivelado dá para passar quatro blocos vazios. Mantenha Espaço e a direção para emendar saltos.
- **Mineração**. Segure o botão esquerdo. A mão puxa o cabo, uma ponta da picareta avança até a mira e o braço a retira da rocha. Veja o golpe de lado em terceira pessoa.
- **Encantar**. Equipe uma picareta, pá ou machado e abra **E → Encantar**. No Sobrevivência, cada avanço custa o nível desejado em lingotes de cobre. Do zero até V são 15. No Criativo a melhoria é gratuita. Passe o mouse no item para ver os níveis atuais.

Eficiência I–V acelera o serviço adequado em 35% por nível. Durabilidade I–III reduz o desgaste. Fortuna I–III dá à picareta 20% de chance adicional por nível de obter uma unidade a mais de carvão, diamante ou deborita. No Godot solo com comandos, use `/enchant efficiency 5`, `/enchant durabilidade 3` e `/enchant fortuna 3`.

[Como testar, medições e limites](REGRESSAO_0.1.5_IMPULSO.md)

## Diário da Descida · J

Abra **J → Diário da Descida** e escolha **Seguir objetivo**. A seta aponta primeiro para a boca da mina. Siga os arcos de madeira na espiral, procure a chave do Sino Partido e entre na arena. Mantenha espaço livre na mochila para os selos. Se sair de uma sala sem recolher um deles, o guia prioriza esse pedestal.

Clique em um dos sete retratos para ler a tática e ver as coordenadas. Examinar um guardião mantém o objetivo atual. Na superfície, a aba **Rota das Lanternas** conserva as descobertas e a recompensa. Abaixo de Y 50, a tecla J abre direto na descida. **Ocultar guia** retira a bússola da tela.

O diário usa as conquistas salvas no mundo. A bússola é opcional e começa desligada a cada entrada. Ela segue os marcos da mina original. Se você cavou um atalho ou alterou uma passagem, consulte as coordenadas do altar. A campanha do Godot é para Sobrevivência. [Relatório da descida](REGRESSAO_0.1.5_DIARIO.md).

## Biomas, horizonte e arco de freixo

Em **Criar mundo**, escolha **Normal · 32 chunks** ou **Estendido · 64 chunks** em **Tamanho dos biomas**. Use a seed **121126**. Os dois tamanhos têm vila, píer, galerias e guardiões. A região inicial vai até a borda em X = 256 ou X = 512, respectivamente, seguindo para leste a partir do centro.

O **Alcance do horizonte** vai de **32 a 256 chunks** na criação e em **Configurações → Gráficos**. Experimente mudar o alcance enquanto voa sobre a vila. A distância ativa continua controlando os blocos interativos. Mundos antigos conservam o terreno original.

Equipe o **arco de freixo** e deixe a outra mão livre para ver o apoio das duas mãos. Segure o botão direito, mire e solte para disparar. No Sobrevivência, leve flechas. O modelo e a animação vêm da edição **0.1.3.9 Arco**. [Relatório e medições](REGRESSAO_0.1.5_HORIZONTE_ARCO.md).

## Fase 3 · O viajante e a forja

Abra um mundo normal com a seed **121126**. Pressione **F5** para ver as costas, de novo para ver o rosto e mais uma vez para voltar às mãos. Equipe as peças pelo inventário com **E** e use **K** para experimentar um objeto na outra mão. O elmo abre espaço para os olhos e o peitoral muda também o acabamento das braçadeiras.

No Godot, compare o conjunto de couro, a coroa de ouro e os chifres da deborita. A Web usa os mesmos modelos para os 74 IDs disponíveis no seu catálogo, incluindo as quatro peças de ferro. Veja [as medições e os limites da fase 3](REGRESSAO_0.1.5_FASE_3.md).

## Fase 3 · Aldeia e viagens

- **Balão a gás** · Desative o voo livre. Use o balão ao ar livre com carvão na mochila. Olhe para baixo, à direita, para ver a chama e a reserva. Para carregar mais 30 segundos, equipe carvão e clique com o botão direito ou use Q na Web. Cabem até 60 segundos. Ao apagar a chama, o balão desce, mesmo no Criativo. Dá para reacender no ar.
- **Madeira** · Aponte para uma face lateral para alinhar a tora naquele eixo. Em cima ou embaixo, ela fica de pé. Quebrar a peça devolve o item de sempre.
- **Lenhador** · Procure Raul de gorro vermelho e machado perto de X 4, Z 29 durante o expediente. Leve três troncos de pinheiro para trocar por um lingote de cobre. No navegador, H leva à aldeia.
- **Coelhos** · As duas pelagens e as orelhas articuladas vêm do mesmo modelo usado no navegador.

[Resultados e diferenças entre as versões](REGRESSAO_0.1.5_64_CHUNKS.md)

## Prévia da fase 3 · Espadas e guardiões

No Windows, equipe uma espada de ferro, de ouro e de deborita. Troque a câmera para conferir como mudam os gumes, a guarda e a ponta. As sete espadas usam o modelo novo na mão. O arco articulado de freixo mantém o encaixe original.

Os sete chefes ganharam novas silhuetas e texturas compartilhadas com a Web. Só Ferrúm bloqueia o dano até abrir o peito. Mire na luz móvel de Vitral, salte contra a ressaca do Barão e acerte Ardelume duas vezes antes que solte fogo. [Guia de todos os duelos](REGRESSAO_0.1.5_INTEGRADA.md).

## Fase 2 · Uma descida, sete chefes

Crie um mundo em **Sobrevivência** com a seed **121126**. A Galeria Perdida, o Sino Partido e a descida até o Jardim fazem parte dos chunks do próprio mundo. Aproxime-se da chave na mina e use o botão direito. Ataque o Brocaço pelos flancos. Se a broca acertar em cheio, você fica atordoado. Se ele acertar a parede, aproveite para causar mais dano. Pegue o primeiro selo atrás da grade.

Na sala do tesouro, siga para norte até Z −27, vire para oeste até X −112 e retome a descida para norte. Desafie Dona Brota, Vitral, Barão, Ferrúm e Ardelume nos altares. Cada vitória deixa um selo para recolher. No Jardim, use o altar oeste com os seis registros, depois o leste para enfrentar Odran. O ritual preserva os troféus.

- **Windows** · Em Criativo, Alt+G leva à galeria, Alt+Y à chave e Alt+P ao píer. Para combater, equipe-se e use `/gamemode survival`.
- **Navegador** · G, Y e P levam aos mesmos pontos. Mire no altar e pressione Q ou clique com o botão direito.
- **Balão** · Cada carvão sustenta 30 segundos. A primeira unidade acende o queimador. Recarregue manualmente com carvão na mão.
- **Voo** · Toque em Ctrl enquanto avança, sobe ou desce. O impulso termina quando o movimento para.

[Resultados e limites desta integração](REGRESSAO_0.1.5_INTEGRADA.md) · [Histórico da primeira luta](REGRESSAO_0.1.5_FASE_2.md)


## Prévia 1 · A Galeria Perdida

Crie um mundo **novo** na seed **121126**, no Criativo com monstros ligados e dificuldade Normal. Com **Alt+G**, siga as travessas de madeira. O mineiro está à esquerda, de capacete, e o arqueiro vigia a passagem sobre as tábuas. Equipe-se antes de usar `/gamemode survival`. Tente colocar a viga entre você e o arco enquanto o mineiro se aproxima. Atrás do ouro há mais minério.

Use **Alt+P** e escute os peixes voltando à água. Mergulhe para ouvir a margem se afastar. Os novos sons usam o volume de efeitos. Na Web, use **G** e **P**. A primeira tecla ou clique libera o áudio. **Esc** abre a opção **Sons da natureza**.

[Revisão do código](AUDITORIA_0.1.5.md) · [Testes, limites e desempenho](REGRESSAO_0.1.5.md)

## Brisa · 27/12/2026

Na seed **121126**, abra o Criativo e use **Alt+P** para ir à enseada. Use **P** no navegador. Entre as três tartarugas do diário há seis filhotes, doze carpas, quatro peixes-palhaço, quatro bettas e dois salmões. Acompanhe um deles depois do salto. Para povoar um lago, escolha o ovo no inventário e clique com o botão direito na água.

- **E** abre o inventário. No Criativo, **Limpar** pede confirmação e esvazia os espaços pessoais, incluindo o equipamento. Baús e fornalhas ficam intactos.
- **Balão a gás** é o item 438. No Godot use lã em cima e dos lados de um frasco de vidro, com uma tocha entre duas linhas na fileira inferior. A receita dá dois balões. Use ao ar livre. Cada carvão mantém o queimador aceso por 30 segundos, inclusive no Criativo. A ignição usa uma unidade da mochila. Clique com carvão para adiantar uma carga ou reacender durante a descida. Espaço acelera, Shift desce e o pouso automático começa quando falta combustível. Em Criativo, o combustível é livre.
- Bovinos adultos fornecem couro. A deborita tem a maior proteção base do conjunto, **72%**, e amplifica o efeito de Proteção em **50%**. A redução total tem teto de 98%.
- Na mina há bosques, arcos, caldeiras com lava, fendas e salões com pilares. A partir de **Alt+G**, procure a caldeira perto de **X −63, Y −98, Z −19**. A lava traz dano de contato e a água que a alcança vira pedregulho no Godot.
- Em **Efeitos**, controle folhagem, vento, luz filtrada, reflexos, gestos e fauna costeira. No Windows, a opção de ray tracing requer Vulkan e hardware com ray query. Reabra o jogo ao mudar de renderizador.

O HTML roda em WebGL com Three.js. Veja os sistemas disponíveis e os resultados da [regressão da Brisa](REGRESSAO_0.1.4_BRISA.md). Use um mundo novo para ver toda a geração.

## Bosques e Forja

Crie um mundo com seed **121126**. No Criativo, use **Alt+G**, vire à esquerda e siga para oeste perto de **Z −12**. Há fungos luminosos, árvores e ramais com minério. Na web use **G**. Na mochila do Criativo, as dez figuras no alto do catálogo filtram as categorias. Passe o ponteiro para ver o nome e o ID. [Guia e testes](REGRESSAO_0.1.4_BOSQUES.md).

## Enseada das Tartarugas

No Criativo, vá ao píer com **Alt+P**. Na web use **P**. Mire em cada uma das três tartarugas e veja o progresso em **J**. Volte ao anoitecer com **Alt+N** ou **N** na web para ver as lanternas. A enseada tem progresso próprio e preserva a recompensa da Rota das Lanternas.

- Em **Configurações → Gráficos**, selecione o monitor e escolha texturas de **16 × 16**, **32 × 32** ou **64 × 64**. A troca é imediata. O padrão é 32. Em **Efeitos**, controle peixes e tartarugas, lanternas, pás do moinho e animações de animais.
- Em movimento, toque em **Ctrl** para correr até parar. No Godot, a opção **Manter corrida até parar** vem ativada em Controles. Para correr apenas enquanto segura Ctrl, desative-a.
- **Shift + clique** transfere entre inventário e recipiente. Na fabricação, devolve o ingrediente ou retira lotes completos do resultado. Clique direito em uma pilha para pegar a metade maior. Com itens na mão, clique direito para depositar um ou arraste para distribuir um por espaço.
- Negocie com **lingotes de cobre**. Funda o minério com carvão. No Godot, também é possível usar dois minérios em coluna na grade.

[Ensaios, controles e verificações pendentes](REGRESSAO_0.1.4_ENSEADA.md)

**Rota das Lanternas** · Crie um mundo solo com a semente `121126` e pressione **J**. Visite o Moinho das Flores, atravesse a ponte até o Farol da Sakura e siga as tochas da galeria de cobre até o Jardim de Cristais. Volte à praça da Vila das Flores e abra o diário para receber 12 lingotes de ferro. O prêmio fica guardado se faltar espaço.

No Criativo, **Alt+M**, **Alt+L**, **Alt+C** e **Alt+H** levam às três paradas e à praça. Na web use **M**, **L**, **C** e **H**. [Resultados e retestes](REGRESSAO_0.1.4.md).

Na sala pelo Radmin VPN, o anfitrião informa o próprio IPv4 26.x em Criar. O visitante usa esse mesmo endereço em Entrar, com a porta e o convite individual. O jogo detecta o endereço local do visitante automaticamente.

A web usa apenas Three.js. E abre a mochila, K troca a mão e Q interage. A pausa oferece três mundos locais. A luz de apoio só aparece na seed 121126 com --demo depois de -- no Godot ou ?demo=1 no HTML.

Para conhecer a **Vila das Flores**, crie um mundo no Criativo, use **Alt+H** e caminhe até um dos moradores. Mire nele e use o botão direito. Iara, Bento e Luma têm cinco ofertas cada. Você começa com dois lingotes de cobre. Duas trocas com a mesma pessoa liberam a oferta especial dela. Cada oferta volta a ter quatro unidades ao amanhecer.

Pássaros pousam, bicam o chão e levantam voo quando você se aproxima. Coelhos circulam pela clareira. Em **Configurações → Efeitos** você pode desligar pássaros e pólen. Na [edição para navegador](web/README.md), tecle **H** para visitar a vila, **Q** para negociar e **E** para abrir a mochila.

Crie um mundo em Sobrevivência, Criativo ou Espectador. A semente `121126` reproduz a clareira, o chalé, a galeria de cobre e as ilhas da [versão web](web/README.md). A construção vai de Y −255 a 511. A base em −256 é protegida.

No Criativo ou Espectador, use **Alt+R** para voltar à clareira, **Alt+I** para o mirante, **Alt+G** para a mina, **Alt+V** para a vista aérea e **Alt+N** para alternar dia e noite. No Criativo, **Alt+F** alterna o voo.

Em **Configurações → Efeitos**, ajuste folhas, água, borboletas e vaga-lumes. Para sombras e reflexos do terreno por hardware, ligue **Ray tracing na GPU · Vulkan** e **Reflexos na água** e reabra o executável. No editor, use `--rendering-method forward_plus --rendering-driver vulkan`. Se o driver falhar na inicialização, abra com `-- --no-rt` para desativar a opção. [Medições e limites](MUNDO_VIVO.md).

O terreno acompanha o caminho do jogador mesmo ao andar de costas. Ao parar, a direção da câmera ajuda a definir a ordem de carregamento. A superfície distante começa pelo topo. Perto de você, as cavernas carregam primeiro na altura dos seus pés.

O jogo usa as superfícies sólidas próximas para evitar desenhar o que fica escondido. A distância de visão, as texturas e o antisserrilhamento continuam configuráveis. Veja a [comparação de desempenho com a 0.1.2](DESEMPENHO_0.1.3.9.md).

[Revisão da 0.1.3.9](REVISAO_0.1.3.9.md) · A barra de ação identifica mineração, comida e bebida. Na busca do Criativo, digite um ID para ver apenas o item correspondente.

[Idiomas](FASE_9.md): inglês por padrão e seleção em Settings → Interface → Language. Inclui menus, F3, inventário, itens, diálogos e outros textos de mundo.

No chat solo, digite `/help`: veja [comandos, exemplos e limites](COMANDOS.md). As rotinas internas podem retornar valores reais para condições e placares, sem scripts externos. Use `/defaultgamemode` para sugerir o modo ao criar outro mundo com a mesma semente, sem copiar seu progresso. Para jogar nas construções de um mundo solo com amigos, use `/publish` e confirme a cópia de terreno pela LAN. Itens, criaturas e progresso não acompanham a cópia.

No solo, selecione **Espectador** ao criar um mundo. Pressione o botão do meio para pegar o bloco na mira: a Sobrevivência não cria itens.

## Cuboterra 0.1.3.8 · configurações e validação

Começo da [fase 8](FASE_8.md): opções de FPS, economia fora de foco e ajuste dos remos para aproximação da margem. Godot Standard 4.8.

## Cuboterra 0.1.3.7 · energia e alquimia

A fase 7 inicia em mundos solo com circuitos elétricos e a Pedra Filosofal. Consulte [FASE_7.md](FASE_7.md). A LAN/TLS da fase anterior continua disponível.

No Criativo solo, abra a categoria **Criaturas** para encontrar os sete ovos de chefes. Use com clique direito num piso seco e livre (3×3 e três blocos de altura). Um ovo troca o chefe de treino anterior, sem conceder selo, loot ou vitória da campanha.

Os [testes de estabilidade e a migração para Godot 4.8](DESEMPENHO_0.1.3.7.md) registram as correções de travadas e dos remos.

[Transporte solo](TRANSPORTE.md): barco com passageiro e carrinho de mina em trilhos planos.

A [oficina industrial experimental](OFICINA_INDUSTRIAL.md) traz máquinas, funis e duas portas nos mundos solo.

## Cuboterra 0.1.3.6 · multiplayer local experimental

No menu **Multiplayer local**, hospede uma sessão ou entre pelo
IPv4 e pela porta do anfitrião, em LAN ou numa rede privada do
Radmin VPN. O padrão é sete pessoas; a lotação total pode variar
de 2 a 24, contando o anfitrião. Acima de sete é experimental.
Com convite individual, é possível explorar e construir com tábuas.
Construções, posições e estoque ficam no computador anfitrião.
Combate, inventário completo e criaturas não são compartilhados. A base
da fase 5 está em [FASE_5.md](FASE_5.md); o passo a passo e os
testes de rede estão em [FASE_6.md](FASE_6.md).

Consulte [FASE_5.md](FASE_5.md) para a progressão prevista e os testes desta versão em desenvolvimento.

## Personalizar personagem

Abra o editor pelo menu principal ou pela pausa. Arraste o personagem para girar. Em Aparência, escolha cabelo, barba, luvas e cores. Marque Fixar nas cores que deseja preservar ao sortear ou trocar de estilo. Em Vestuário há seis peças e doze estilos. As escolhas são cosméticas.

Em Pintura, escolha uma peça de 32 × 32 e pinte com o botão esquerdo. Há lápis, borracha, balde, conta-gotas e espelhamento. Desfazer e refazer valem para a pintura. Exportar PNG grava uma cópia da textura, sem os volumes do cabelo. Importar aplica os pixels opacos sobre as cores de base. Aplicar salva um perfil local compartilhado pelos mundos. Cancelar descarta o rascunho.

Na aba Perfis, salve até 48 cópias com nomes de até 32 caracteres. Carregar abre uma cópia no rascunho. Use Aplicar para trocar o personagem. Cancelar mantém as cópias salvas, renomeadas ou excluídas na biblioteca.

## Movimento na fase 4

Com a cabeça submersa, mantenha Ctrl e avance para nadar deitado. As mãos alternam o alcance na primeira pessoa. Na terceira pessoa, o tronco gira a cada braçada e as pernas batem seis vezes por ciclo. Solte Ctrl ou saia da água para voltar à postura normal.

Em terceira pessoa, observe a respiração, a piscada, a inclinação ao correr e as braçadas submersas. O personagem vira a cabeça ao olhar para o lado na sela ou no barco. Pintar a região dos olhos preserva o desenho e desativa a piscada. Na mochila, o retrato mantém os olhos abertos. Esquilos mostram a noz durante o transporte.

## Recursos herdados da fase 3

## Voo e desempenho

O jogo deixa de enviar à placa de vídeo grupos de paredes, troncos e copas que estão inteiramente de costas para a câmera. Eles voltam a ser enviados antes de entrar no campo de visão pelo outro lado. As flores distantes continuam visíveis dos dois lados e são agrupadas por setor. A distância, a quantidade de árvores e a resolução das texturas continuam as mesmas.

O horizonte agora preenche as regiões vazias com o relevo da própria semente. A malha com mais detalhes substitui a anterior quando estiver pronta. A geração dá prioridade ao entorno e ao caminho à frente. A distância dos blocos interativos continua independente do horizonte.

Abra **F3** e jogue por cinco segundos sem pausar. Consulte a média de FPS, o p95 e o maior intervalo entre quadros. Um p95 de 8 ms significa que 95% dos intervalos medidos duraram até 8 ms. O painel também mostra a frequência informada pela tela, o VSync e as chamadas e primitivas de desenho. A medição recomeça ao fechar e abrir o painel ou ao pausar.

Para medir sem o limite da tela, use **Configurações → Gráficos → Sincronização vertical (VSync)**. Desligá-la durante o teste pode causar cortes na imagem. O padrão continua ligado. Compare a mesma câmera, semente, hora, clima, resolução e distância. Espere o horizonte estabilizar antes de medir a vista parada.

## Trabalho e comércio nas vilas

Experimente `/vila` na semente 1 durante o expediente, das 7h às 12h ou das 14h às 18h. Mire em um produtor acordado e use o botão direito com a mão vazia. A compra é de uma unidade. Deixe espaço na mochila e leve lingotes de cobre.

| Produtor | Condição para produzir | Preço |
|---|---|---|
| Lavrador | Chegar à plantação e colher trigo sobre terra | 1 lingote |
| Ordenhador | Alcançar uma vaca adulta em repouso, sem parede entre os dois | 2 lingotes por frasco |
| Apicultor | Chegar ao apiário e esvaziar uma colmeia cheia | 3 lingotes por frasco |
| Ferreiro | Trabalhar quatro segundos na fornalha e gastar dois lingotes de ferro | 4 lingotes por tesoura |

Na ferraria, use o botão direito durante o expediente. Com a mão vazia, compre uma tesoura pronta. Segurando ferro, entregue dois lingotes da mochila por um de cobre. Segurando equipamento gasto, restaure sua durabilidade por dois lingotes de cobre. Confirme a oferta para concluir. O conserto conserva a pintura e a proteção. Cada ferreiro começa com quatro lingotes de ferro particulares e depende de novas entregas para continuar. A retirada da fornalha interrompe a produção.

Cada produtor guarda até 32 unidades em seu estoque privado, salvo por vila e morador. A oferta mostra o produto, o preço e seu saldo de cobre. A vaca precisa de 120 segundos de jogo entre ordenhas. Beber leite recupera quatro pontos de fome e devolve o frasco. Uma vila com ordenhador pode receber uma vaca inicial quando houver espaço livre e a fauna local permitir. Se ela morrer, será preciso encontrar outra.

Atingir um humano da vila interrompe as vendas e alerta os defensores por 45 segundos de jogo a partir da última agressão. Cavaleiros perseguem na área da vila e arqueiros presentes nas torres atiram se tiverem visão do alvo. Os moradores derrotados se recuperam após 30 segundos, mantendo tudo o que guardaram. Não há saque nem crédito de abate.

## Catálogo, materiais e barcos

Abra o inventário no Criativo e selecione um dos 16 filtros, incluindo **Todos**. Busque por nome sem acentos ou por ID. A opção **Construção** também reúne madeiras, vidros, lãs, escadas, lajes, pisos e pilares. A mochila mantém a posição dos itens.

- **40 peças** em tábuas, tijolos, pedra lisa, pedregulho, telhas, madeira estrutural, reboco bege e concreto. Faça pisos com duas peças lado a lado. Na bancada, use três em linha para lajes, três na vertical para pilares e uma escada de uma, duas e três peças para degraus. Para cercas, faça duas colunas de dois materiais e ponha um graveto entre os dois blocos de cima. Junte duas lajes iguais para recuperar o bloco inteiro.
- **10 pigmentos** para lã, vidro e concreto. Flores vermelhas, amarelas, centáureas azuis, margaridas brancas e carvão dão dois pigmentos da cor correspondente. Misture vermelho e amarelo para laranja, amarelo e azul para verde, vermelho e azul para violeta, vermelho e branco para rosa ou azul e branco para azul-claro. Combine uma unidade do material com um pigmento em qualquer posição. A lã pode ser tingida de novo.
- **Madeiras** de carvalho, pinheiro, cerejeira, bétula e nogueira. Dois troncos iguais lado a lado produzem oito tábuas específicas de pinheiro, cerejeira, bétula ou nogueira. Um tronco de bétula ou nogueira também produz quatro tábuas próprias. Um tronco de pinheiro ou cerejeira sozinho mantém a receita antiga de tábuas comuns. Procure as novas árvores e flores em terreno recém-gerado.
- **Na bancada**, use tábuas da mesma espécie em duas colunas de três para portas, duas linhas de três para alçapões ou cinco em U para o barco. As ferramentas aceitam tábuas misturadas. Use o botão direito sobre a água e depois sobre o barco para embarcar.

## Novidades da fase 3

Use o botão direito com o balde de ferro para recolher uma fonte. Correntes e quedas não enchem o balde. Com o balde cheio, mire numa face livre para devolver a fonte. O balde permanece na mão ativa. Para construir um bloco de pedra, coloque uma segunda laje sobre a face superior da primeira.

O armário abre 27 espaços. A estante abre as receitas disponíveis com os ingredientes da mochila. Clique em **Conteúdo** para acessar os 27 espaços da estante. Ao fechar com a mochila cheia, a pilha retirada volta para o móvel se houver espaço compatível. O salvamento preserva a pilha durante o arraste. Quebrar um móvel aberto fecha a grade dele e libera seu conteúdo uma única vez. Procure os dois em casas recém-geradas, acima do baú e do barril.

| Fabricação na bancada | Fileira superior | Fileira central | Fileira inferior |
|---|---|---|---|
| Balde de ferro | Ferro, vazio, ferro | Vazio, ferro, vazio | Vazia |
| Armário | Três tábuas | Tábua, baú, tábua | Graveto, vazio, graveto |
| Estante | Três tábuas | Graveto, caixote, graveto | Três tábuas |

Use lingotes para a receita do balde.

## Água na 0.1.3.3

Para testar em uma cópia de mundo, abra um canal plano, coloque uma fonte e salve imediatamente. Ao reabrir a região, a água deve percorrer até sete blocos sobre piso sólido. Retire a fonte para observar o recuo. A versão publicada continua na 0.1.2.

Consulte o histórico da fase em [FASE_3.md](FASE_3.md).

Ao quebrar uma cama ocupada, o morador acorda perto da parte removida. Destruir uma colmeia libera os hóspedes com seu néctar. O esquilo sobrevive à retirada do tronco e continua andando sem toca.

## Controles herdados e mudanças da fase 3

**Combate.** Na bancada, faça o escudo com uma fileira de tábua, lingote de ferro e tábua, três tábuas na segunda fileira e uma tábua central na última. Segure R para defender com qualquer mão. Com o escudo ativo, também vale segurar o botão direito. A defesa cobre 120° à frente, reduz a velocidade e desgasta o escudo no Sobrevivência. O escudo tem 160 pontos de durabilidade. Para aplicar um brasão, clique com ele na face pintada de um quadro. A cópia não muda quando você edita o quadro depois.

**Luz e dificuldade.** Uma tocha equipada em qualquer mão ilumina a área próxima. Duas tochas usam a mesma fonte. Consulte o nível de luz no F3. Na fase 3, o nível 1 representa escuridão sob cobertura. O luar marca 2 e permite nascimento natural à noite em piso elegível. Uma tocha ou lanterna a menos de dez blocos do ponto impede o nascimento mesmo que o F3 ainda marque 2. Sob cobertura, há tentativas em pisos escuros próximos à altura do jogador também de dia. Ovos do Criativo continuam manuais. Escolha a dificuldade na criação do mundo, em Esc → Dificuldade ou use `/dificuldade complicado`. A escolha é gravada ao salvar.

| Dificuldade | Intervalo entre rodadas de nascimento | Limite natural de hostis |
|---|---:|---:|
| Pacífico | Desativado | 0 |
| Fácil | 12 s | 4 |
| Normal | 8 s | 6 |
| Complicado | 5,5 s | 7 |
| Difícil | 3,5 s | 8 |

Cada rodada tenta até três posições e acrescenta no máximo um hostil. Mudar para Pacífico interrompe os nascimentos naturais. Criaturas já presentes permanecem.

**Dormir e sentar.** Coloque uma cama olhando para a direção da cabeceira, sobre dois espaços livres e apoiados. Clique com o botão direito em uma das pontas à noite para dormir até as 7h. Camas ocupadas ou obstruídas recusam o uso. Quebre e recoloque camas antigas de uma parte. O botão direito também serve para sentar em cadeiras e bancos ou abrir a fabricação na mesa. Espaço, Shift ou novo clique direito levantam o jogador.

**Vilas.** Experimente `/vila` na semente 1. Os turnos de trabalho vão das 7h às 12h e das 14h às 18h. Um adulto por lote produtivo visita a plantação ou o apiário. A lavoura rende até seis unidades por turno e volta a crescer no próximo turno elegível depois de 120 segundos de jogo. O apicultor espera a colmeia encher. O barril junto à entrada recebe apenas o excedente de trigo e mel. Se estiver cheio ou ausente, o excedente cai no local durante a coleta. Nem toda vila tem apiário.

| Comida | Receita | Fome recuperada |
|---|---|---:|
| Pão camponês | Três trigos em linha na bancada | 5 |
| Torta de maçã | Duas maçãs acima de dois trigos | 9 |
| Tortinha silvestre | Duas frutas silvestres acima de dois trigos | 7 |
| Ensopado de cogumelos | Cogumelo vermelho, castanho e trigo em qualquer ordem | 8 |

## Itens criativos da revisão

Em E → Itens criativos, role até o fim. Use o botão direito no mundo. Ovos de zumbi (363) e esqueleto (364) exigem chão natural livre e sem teto. Use o ovo de esquilo (365) em um tronco de carvalho com espaço a leste. Coloque a Noz (366) em piso livre, dois blocos a leste do tronco para o esquilo da toca recolher. Esses itens são do Criativo, sem receita. A noz caída mantém o estado 102. Para testar dormitórios completos, visite uma vila recém-gerada.

## Como testar a fase 1

Abra a mochila com E. Mova o cursor para o personagem acompanhar a mira e arraste o retrato para inspecioná-lo. Para usar o arco, selecione a mão com o item e clique com o botão direito. No Sobrevivência, cada disparo consome uma flecha da mochila. A bancada oferece o arco e a grade aceita cascalho acima de graveto para seis flechas. Esqueletos podem deixar flechas.

Os dois maiores portes de vila, de 18 a 48 lotes, recebem dois postos de arqueiros na praça, além dos cavaleiros. A vila inicial é média. Procure esquilos em carvalhos com chão livre. Cada toca permite uma noz no chão até a coleta. O esquilo volta ao tronco, descansa e sai outra vez.

O horizonte próximo usa uma amostra por bloco. A distância de simulação continua independente. Veja o histórico em [FASE_2.md](FASE_2.md).

O terreno mantém os desenhos de 32 px de perto e filtra as texturas ao longe. Casas têm cama no térreo, sobrados têm duas no andar superior e tavernas têm uma no térreo.

## Cerejeiras e F3 na 0.1.3.1

No Criativo, procure **Pétala de cerejeira**. Clique com o botão direito no chão para colocar uma e clique na mesma pilha para acrescentar outra, até sete. Segurar o botão não repete a ação. No Sobrevivência, quebrar a pilha devolve as pétalas.

Em terreno novo do layout atual, as cerejeiras têm espaçamento mínimo de sete blocos entre troncos. Pétalas no chão aparecem individualmente até sete por bloco, sem aumentar a altura do piso. A leitura parcial do F3 soma os dados básicos de chunks, as malhas pendentes e o cache do horizonte. O horizonte já está incluído nesse subtotal.

## Vilas em teste na 0.1.3.1

Use /vila na seed 121126. Os moradores conversam em duplas pela vila e voltam para casa em grupos às 18h30, 18h45 e 19h. Dois cavaleiros a pé defendem a área simulada, inclusive à noite. No Criativo, os zumbis podem perseguir moradores enquanto ignoram o jogador.

Use o botão direito sem agachar para abrir e fechar portas, portões e alçapões. Mire na folha lateral quando a porta estiver aberta. O som de madeira usa o volume de Efeitos. Para uma porta lateral, olhe ao longo do eixo X ao posicionar a porta. Uma porta custa seis tábuas em duas colunas de três e o alçapão usa duas fileiras de três. Cada receita rende duas unidades.

As provisões variam por estabelecimento. Um recipiente saqueado continua vazio ao reabrir o mundo. Teste as novas fachadas e escadas em uma vila gerada nesta revisão.

## 0.1.3.1 em teste · mãos, inventário e movimento

Para experimentar esta revisão, extraia o projeto em uma pasta nova, importe `project.godot` na Godot Standard 4.8 e pressione F5.

- K transfere a pilha e alterna a mão. Com as duas ocupadas, troca as pilhas. Com a mão ativa vazia, seleciona a outra.
- Shift + K alterna a mão ativa mantendo cada item no lugar. Se você reconfigurou a troca de mão, use Shift com a nova tecla. A pé, Shift também agacha.
- Abra a mochila com E. A borda dourada identifica o espaço ativo. Arraste o personagem para girar a prévia de equipamento.
- Em Configurações → Gráficos, ajuste Balanço em primeira pessoa de 0 a 100%. O padrão é 70%.

## Memória e desempenho

Em Configurações → Gráficos, o cache visual aceita de 24 a 4096 MiB. A meta de memória monitorada pelo Godot é 4 GiB. A alocação cresce conforme você explora o mundo. O cache descarta regiões antigas sob pressão de memória. F3 mostra o consumo monitorado e o tamanho das superfícies distantes. Drivers, GPU e alocações externas podem elevar o total do processo.

## Pintura

Uma lã rende quatro linhas. Na bancada, cerque uma lã com oito gravetos para criar um quadro. Faça o pincel com duas linhas lado a lado e um graveto sob a primeira. Use o botão direito na lateral de um bloco sólido com o quadro e depois com o pincel. Selecione uma das doze cores e arraste com o botão esquerdo. A primeira cor cobre erros com o tom da tela. Concluir volta ao jogo. A pintura de 128 × 128 fica salva na parede. Retirar o quadro com o botão esquerdo apaga a pintura.

## Testar as novidades da 0.1.2

Em **Jogar**, escolha um mundo salvo ou selecione **Criar mundo**. Experimente a seed 121126 em escala normal e digite `/vila` para localizar a praça inicial. Em mundos novos, os biomas têm aproximadamente 32 chunks na escala normal e 64 na expandida. O contorno é irregular. Os mundos anteriores mantêm a geração antiga.

- Há pradarias floridas, pântanos, florestas de outono e campos de lavanda. O clima natural é regional, com áreas de 128 × 128 chunks e períodos de dois ciclos completos. Atravessar uma fronteira pode mudar o clima antes do fim do período.
- Perto das cerejeiras, uma pétala se deposita em terreno livre a cada 120 segundos de jogo ativo. A sétima encerra a contagem. O limite é o menor entre oito chunks e a distância de simulação. O tempo longe da árvore não se acumula.
- Nas vilas, aproxime-se dos moradores durante o dia para ver cumprimentos. Use o botão direito para abrir portas, portões, alçapões, barris e caixotes. Procure trigo nas plantações e consulte a estante de receitas.
- No Criativo, segure Shift no chão ao usar um ovo de animal para criar um filhote. Para Ness, mire na água. Cavalos jovens são pôneis. Alimente dois adultos próximos com maçãs ou frutas silvestres, usando maçãs para cavalos. Os filhotes crescem em 120 segundos de jogo, exceto o pônei anão.
- Há carnes de ovelha, vaca, boi, cavalo, coelho, veado, abelha e Ness. Cada uma tem sua versão assada na fornalha.
- Acerte o alvo na descida de um salto para causar 1,5 vez o dano. Só o primeiro acerto da descida ganha o bônus. Cair de uma borda, nadar, voar ou cavalgar não ativa o crítico.

Jogo voxel offline de exploração, sobrevivência e construção em Godot. Para retomar o desenvolvimento, leia [PROJECT_STATE](PROJECT_STATE.md), [AGENTS](AGENTS.md), [mudanças](CHANGELOG.md), [limitações](KNOWN_ISSUES.md) e [próximos passos](ROADMAP.md).

## Jogar

O ZIP de código-fonte não contém um PCK pronto. Para compilar no Windows, extraia todo o ZIP em uma pasta nova, instale a Godot Standard 4.8 e os templates 4.8 da mesma edição e execute `build_windows.bat` na raiz. Cole o caminho do executável da Godot quando solicitado. O jogo será gerado em `FINAL_GAME/Cuboterra.exe`. O renderer permanece em Compatibility (OpenGL). Se falhar, a janela informa a etapa e os detalhes ficam em `FINAL_GAME/compilacao.log`. `Jogar_com_Godot.bat` é só para rodar um pacote `.pck` existente; ele não compila.

Faça backup de %APPDATA%\Cuboterra\worlds antes de experimentar mundos antigos. Terreno já salvo pode não conter recursos novos.

## Controles padrão

| Ação | Tecla ou gesto |
|---|---|
| Andar, correr, agachar | WASD, tocar em Ctrl com direção, Shift |
| Pular, nadar, sair pela margem de um bloco | Espaço, mantendo avanço na água |
| Voar no Criativo, descer | Espaço duas vezes, Shift |
| Acelerar o voo | Segurar Ctrl durante o movimento |
| Fazer braçadas submerso | Segurar Ctrl e avançar com a cabeça debaixo d’água |
| Quebrar ou atacar, usar ou colocar | Botão esquerdo, direito |
| Abrir ou fechar inventário, alternar mão | E, K |
| Alternar a mão sem mover itens | Shift + K |
| Trocar as duas pilhas sem mudar a mão ativa | F, quando livre no seu mapa de teclas |
| Abrir bancada, baú ou fornalha | Botão direito, sem agachar |
| Equipar sela e montar | Botão direito com sela, depois botão direito novamente |
| Cavalgar | WASD em relação à câmera, A/D para os lados, Espaço para saltar, Shift para desmontar |
| Barra rápida e troca sob o cursor | Roda ou 1–9 |
| Soltar unidade ou pilha | Q ou Ctrl+Q |
| Câmera, diagnóstico, menu | F5 ou V, F3, Esc |
| Chat, comandos, enviar e fechar | T, /, Enter |
| Barco | A ou D para remar e virar, A + D para avançar, Shift para sair |

A pé, E abre seu inventário mesmo de frente para uma bancada, baú ou fornalha. Tab deixou de abrir o inventário. Montado a cavalo ou em pônei anão, E mostra sua mochila e os nove espaços de carga do animal lado a lado. Clique ou arraste para transferir pilhas. Feche com E antes de desmontar. A montaria sobe degraus de um bloco quando há espaço livre. Ao morrer, o animal deixa cair a sela e a carga.

Faça uma cópia dos mundos antes de testar. A versão 0.1.1 não conhece a carga da montaria e pode descartá-la ao salvar.

K leva a pilha da mão ativa para a outra. Se ambas estiverem ocupadas, as pilhas trocam de lugar. Se a mão ativa estiver vazia, K ativa a outra sem mover itens. F troca o slot selecionado e a mão secundária mesmo com um slot vazio, sem mudar a mão ativa. Se F já estiver atribuído nas configurações, a ação configurada tem prioridade. Q solta uma unidade e Ctrl+Q solta a pilha ativa.

Agachado em terra, o personagem pode avançar um pouco sobre a borda sem perder o apoio. A proteção também vale se você soltar a tecla de andar mantendo o agachamento; não bloqueia salto nem natação.

Com o inventário aberto, passe o mouse sobre um slot e pressione 1–9 para trocar sua pilha com a da barra rápida. A troca funciona com um slot vazio e respeita as restrições de armadura e fornalha. A roda apenas rola a lista do Criativo; não pega itens.

Shift + clique esquerdo move pilhas entre a barra rápida (1 a 9) e a mochila. Primeiro completa pilhas compatíveis. O que não couber fica na origem.

## Idiomas e comandos

Inglês é o idioma padrão em um perfil novo. Português brasileiro, espanhol
e chinês simplificado continuam disponíveis nas configurações. A escolha
de idioma não traduz nomes de mundos, skins ou texto digitado pelo jogador.

Veja [COMANDOS.md](COMANDOS.md) para comandos solo, exemplos e limites de
compatibilidade. Dentro do jogo, `/help` mostra os comandos disponíveis e Tab completa o nome sem ativá-lo. Use `/tick query` para os contadores do motor, `/perf start` para diagnosticar travadas ou `/dialog show @s cuboterra:field_guide` para o guia de campo. `/time query day` informa o dia salvo; `/save-all flush` confirma a gravação local. Use `/debug start` e `/debug stop` para ver o tempo das etapas principais do terreno. `/locate biome` procura biomas sem carregar o mapa. No modo LAN, apenas o anfitrião tem acesso à moderação e a `/stop`; use `/msg` em clientes compatíveis para falar com um destinatário.

## O que explorar

- Sobrevivência tem fome, vida, afogamento, queda, combate e reaparecimento. No Criativo há voo, quebra de rocha matriz e catálogo automático. Esc pausa o mundo também no Criativo. Hostis ignoram o jogador nesse modo. Hunger Games começa com estrutura, baú e livro. A morte transforma o jogador em espectador e libera comandos antes bloqueados.
- A seed define planícies, florestas comuns e densas, deserto, savana, montanhas, bosques de fungos e cerejeiras. Escolha escala normal ou expandida ao criar. Há rios, praias, lagos, cavernas, cogumelos gigantes, flores e mato alto de duas partes.
- Dia e noite, nuvens, tochas, chuva leve ou forte, tempestades e neve temporária. A neve acumula quatro alturas com seleção e colisão próprias. Um raio no chão nevado pode criar um guardião pacífico que enfrenta hostis. Use /ajuda, /clima, /hora, /raio, /modo, /dar, /pos, /tp e /salvar.
- Fontes alimentam correntes com níveis e alcance lateral de sete blocos. Areia, cascalho e cimento em pó caem. Uma areia e um cascalho dão dois pós. Água endurece o pó em concreto. Há tijolos, pedra lisa, vidro e madeira para construção.
- Nove espaços rápidos, 27 de mochila, segunda mão e armadura. Arraste e divida pilhas, disponha ingredientes em 2×2 ou na bancada 3×3. Clique na estante para consultar receitas disponíveis. Baú armazena itens e fornalha processa insumos com combustível.
- Minere carvão, ferro, ouro, cobre, platina, diamante e deborita. Dois minérios iguais na vertical produzem cobre ou platina em lingote. Combine os lingotes de cobre, platina e ferro para tulameenita. Deborita com lingote de platina produz o lingote de deborita. Ferramentas, espadas e armaduras têm atributos e desgaste. Carvão com lingote de ouro cria a runa de Proteção, combinável com armadura até IV.
- Ovelhas, vacas, bois, cavalos, pôneis, coelhos, veados, abelhas e Ness têm comportamentos próprios. Há ovos de invocação. Mire na água para usar o de Ness. Sua aparição natural rara depende de oito horas no mundo. Dê maçãs a dois cavalos adultos próximos para cruzar. Use sela nos adultos ou no pônei anão.
- Abelhas visitam flores e entram no ninho ou colmeia. Cinco entregas de néctar enchem o bloco. Use um frasco para obter mel ou tesoura para três favos. Beber mel na sobrevivência recupera seis pontos de fome e devolve o vidro. Três vidros em V dão três frascos. Duas barras de ferro na diagonal dão tesoura. Na bancada, coloque três favos entre duas fileiras de tábuas para fabricar a colmeia.
- Para ajustar os gráficos, abra Esc → Configurações → Gráficos. Ajuste distância ativa, velocidade de geração, efeitos, atlas PNG de 512×512, áudio, controles e preferência de mão. Use assets/textures/atlas.png como modelo. Em Áudio, confira a saída com Testar som.

Consulte [créditos](LICENSES.txt) e os avisos em assets/audio antes de distribuir gravações e pacotes. Veja o [checklist](CHECKLIST_DE_BUILD.md) antes de cada build.

## Armazenamento na fase 5

Mundos criados no jogo continuam usando CBT1. A integração experimental
CBT2 só é usada em mundos descartáveis de testes, fora da tela de mundos
salvos; não existe conversão automática nem mudança de saves antigos.

## Arquivo da fase 5 anterior à 0.1.5

As coordenadas e regras abaixo descrevem a versão antiga. Na 0.1.5, use a rota integrada no começo deste guia.

Crie um mundo novo para explorar a rede de salões. Nos mundos anteriores,
a geração permanece igual. Em um mundo de teste, use o modo espectador
para localizar uma entrada interna da Mina do Sino Partido. Coordenadas XYZ
das passagens verificadas automaticamente na escala normal.

| Semente | X | Y | Z |
|---|---:|---:|---:|
| 1557406479 | -191 | 18 | 340 |
| 121126 | -984 | 11 | 310 |
| 1 | -808 | 11 | 423 |

Mundos novos podem ter acesso seco pela superfície. Na semente
1557406479, escala normal, procure o patamar (-158, 46, 340) e a boca
(-159, 46, 340); a rampa leva à entrada subterrânea. Nem toda mina
recebe rampa. Mundos criados após a integração do Brocaço ativam a
Mina do Sino Partido. Na galeria lateral, mire na chave ou no piso sob a placa e use o
botão direito. Entre na arena pelo portão aberto. Os segmentos do
visor do Brocaço enchem antes da investida. Desvie e ataque quando
o visor partido indicar o atordoamento. Ao vencer, o atalho abre e o selo fica
no pedestal da sala do tesouro. Mire no selo ou no piso sob a placa e use o botão
direito para coletá-lo. Se a mochila estiver cheia, o selo continua
disponível mesmo depois de fechar e reabrir o jogo.

Na mesma semente, a rede subterrânea também tem uma Gruta das Raízes.
O piso do salão fica perto de (-212, 14, 442), na região (-2,3). As
raízes e o musgo aparecem só perto do salão; não são blocos coletáveis. Na
Gruta apta da mesma semente, use o botão direito no pedestal
(-212, 15, 446) para desafiar Dona Brota. O círculo do aviso fica
travado no chão, com folhas que se movem apenas dentro da borda.
Saia do círculo antes das raízes brotarem e ataque quando
as pétalas se abrem. Depois da vitória,
volte ao pedestal para coletar o **Selo da Raiz Desperta** com o botão
direito. A recompensa natural é única por mundo. Com a mochila
cheia, abra um espaço e volte: a recompensa fica pendente mesmo
ao reabrir. Grutas já vencidas também oferecem o selo. Guarde-o: outra
vitória não repõe uma cópia descartada.

As Galerias Ferruginosas também aparecem em salões secos aptos. Na
mesma semente, use como referência a galeria perto de (-195, 10, 568)
na região (-2,4). As crostas ocres são decoração da face natural,
não novos minérios coletáveis. Em Sobrevivência, o altar de Ferrúm
permite um duelo opcional. Um contorno duplo indica o próximo círculo;
marcas internas indicam o impacto e hachuras mostram os círculos já
disparados. O jogo reaproveita as três ordens das marcas durante o duelo.
Saia dos círculos e ataque quando a guarda abrir. Ferrúm não depende
da opção dos Lagos em mundos de layout 2, e sua vitória fica salva.
Use o botão direito no pedestal de recompensa para coletar o **Selo
da Magnetita**. Quem já venceu Ferrúm também pode coletar. A coleta
natural é única por mundo e espera se a mochila estiver cheia.

Nessa semente há também uma Catedral de Cristal alta na região
(-4,3), com piso perto de (-430, 9, 425). As agulhas facetadas no
teto são decoração. Na mesma Catedral, entre no piso plano e use o
botão direito no pedestal em (-420.5, 10, 423.5) para desafiar Vitral
em Sobrevivência. Quando a cruz aparecer inteira no chão, esquive
para um dos cantos. As setas internas correm para o centro durante
o aviso. No impacto, a cruz mostra barras e um losango; ataque só
depois que a guarda abrir. A vitória é salva por
região. Volte ao pedestal e use o botão direito para pegar o **Selo do
Prisma**. É uma coleta natural por mundo e também funciona em uma
Catedral já vencida. Com a mochila cheia, o selo aguarda na Catedral.

Os **Lagos do Silêncio** aparecem apenas em mundos novos de Sobrevivência
ou Criativo. Na semente 1557406479, região (6,-1), a primeira bacia
testada fica perto de (824, 8, -46), com margem seca em (823, 8, -42).
A água tem dois blocos de profundidade e usa o nado normal. As pedras
e juncos são decoração. Em Sobrevivência, use o botão direito no altar
da margem para desafiar o **Barão das Comportas**. Os trilhos fixos
mostram a largura da faixa; as setas indicam o rumo da onda. Nade
para um dos lados antes da crista de espuma e ataque quando a
comporta abrir. A vitória é salva
por lago. Volte à margem e use o botão direito no pedestal para
coletar o **Selo da Maré**. Quem já venceu o Barão também pode
coletar. Mundos criados antes da atualização dos Lagos não têm
o encontro, nem em chunks ainda não explorados. A
coleta natural é única por mundo; com a mochila cheia, o selo
continua pendente mesmo ao reabrir.

As **Fornalhas da Terra** são salões secos com chaminés de rocha
e detalhes quentes presos ao chão natural. Nesta etapa são somente
decoração e não criam lava ou calor que cause dano. Em Sobrevivência,
utilizar o botão direito no altar seco permite enfrentar **Ardelume**.
O leque fixo avisa onde o sopro pode passar. Saia por um dos flancos:
só a crista que avança dentro do leque causa dano. Ataque quando a
guarda abrir. A vitória é regional. O botão direito no pedestal da
Fornalha vencida coleta o **Selo da Brasa**. A coleta é única por mundo,
inclusive para vitórias anteriores. Se a mochila estiver cheia, o selo
aguarda mesmo após fechar e abrir.
Na semente 1557406479, o salão de referência fica na região
(-1,4), com centro próximo de (-86, 19, 560) e chegada oeste
pela galeria em (-103, 16, 560).

Os **Jardins de Lumélia** ocupam um salão seco já existente, com
cogumelos em damasco, pétalas claras e folhas turquesa recortadas.
Na semente 1557406479 ficam na região (−4, 2), perto de X≈−467,
Y≈9, Z≈319; a galeria oeste tem acesso caminhável. A ambientação não
gera novos blocos, itens, luz de jogo ou colisão e não aparece no
trial CBT2.

No **Jardim Petrificado**, o altar de Odran mostra o progresso dos
seis selos. O clique direito abre o ritual uma vez por mundo quando
todas as coletas foram registradas. Não é necessário carregar os
selos nem consumi-los. Na semente 1557406479, o altar fica em
(42, 15, 202), acessível pela galeria a oeste. Depois do ritual, siga
a leste e interaja com o segundo altar para desafiar Odran. A coroa
avança em anel com uma abertura segura; abaixo da metade da vida a
abertura alterna de lado no aviso seguinte. A vitória restaura o
pórtico visual do salão e permanece após reabrir o mundo.

Um playtest automatizado validou as sete vitórias e seis coletas no
mesmo save novo em Sobrevivência/Pacífico. Usou a semente 1557406479,
equipamento inicial de teste e quatro deslocamentos técnicos entre regiões.
Mina → Grutas das Raízes e Ferruginosas → Fornalhas foram percorridos a pé
após os respectivos selos; os acessos locais, duelos, coletas e ritual
usaram os controles do jogo.

Os mundos existentes conservam seu layout e suas passagens; as novas
rampas não são inseridas neles. Não há migração de arquivos de terreno. Os selos são troféus e registram o acesso ao ritual de Odran.
