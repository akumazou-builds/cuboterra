# Cuboterra 0.1.5 · O que espreita abaixo de nós?

## 0.1.5 · Eletricidade

Na bancada, alinhe de cima para baixo **lingote de cobre, vidro e lingote de ferro** para obter dois módulos elétricos. No Criativo, procure o módulo na mochila. Monte uma fileira de quatro blocos tocando pelas faces. Mire com a mão vazia e use o botão direito ou **Usar** no celular.

| Posição | Usos após colocar | Função |
| --- | ---: | --- |
| 1 | 1 | Eólica ao ar livre, de 0 a 5 unidades/s conforme o vento |
| 2 | 0 | Condutor. Use um lingote de cobre para interromper ou religar sem gastar o lingote |
| 3 | 2 | Bateria de 12 unidades. Cada barra indica até duas unidades |
| 4 | 3 | Lâmpada de 1 unidade/s |

Com a bateria cheia, abra o condutor. Uma lâmpada isolada da geração tem 12 segundos de reserva. Trocar a função ou quebrar a bateria descarta a carga.

Para experimentar a hidrelétrica, use quatro vezes em outro módulo. Coloque água com um balde dois blocos atrás da roda, em uma canaleta com piso e laterais. A corrente que chega ao aparelho rende 4 unidades/s. Água parada junto ao aparelho rende zero. Faça um balde com três lingotes de ferro ou use o balde de água do Criativo.

Consulte [os testes e as diferenças entre motores](../REGRESSAO_0.1.5_ELETRICIDADE.md).

### Como reproduzir

- Rode `node web/build-energy.mjs` para as peças e `node web/build-trail.mjs` para o rotor e o farol. O Godot e o Three.js leem os mesmos dados.
- O exportador `tools/export_web_weather.gd` grava clima e potência eólica da seed 121126. Os itens 372 e 373 usam a exportação de modelos de mão do Godot.
- Compile `node web/build.mjs` e execute `node --test web/tests/*.test.mjs`. Com Playwright, Edge e WebKit disponíveis, rode `node web/tools/check-energy.cjs <prefixo>`. O teste prepara um perfil temporário. Ele usa os controles do jogo para colocar o módulo, mudar de função, testar o balde e religar o circuito.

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

[Verificações e limites do farol](../REGRESSAO_0.1.5_FAROL.md)

## 0.1.5 · Visibilidade nas cavernas

Na mina, pressione **F3** para ver quantas seções próximas estão ocultas. Abra uma passagem, atravesse a galeria e volte a fechar a entrada. Cada seção cobre 16 × 16 × 16 blocos. Espaços pequenos dentro de uma mesma seção podem continuar desenhados juntos.

**F3 + A** refaz a imagem do terreno usando os blocos atuais. No celular, abra **Vídeo → Terreno → Recarregar terreno**. A malha anterior continua visível até a nova ficar pronta. Essa ação preserva o mundo e não restaura construções já quebradas.

[Comparação com a Brisa e limites do teste](../REGRESSAO_0.1.5_VISIBILIDADE.md)

## 0.1.5 · Moinho das Flores · 30/12/2026

Na Vila das Flores, a casa junto ao moinho recuperou a parede e o telhado. Entre na torre grande para usar a bancada e procure trigo e frutas na horta dos fundos. Para a **torta de maçã**, use duas maçãs sobre dois trigos. Para a **tortinha silvestre**, substitua as maçãs por duas frutas silvestres.

No Criativo, abra a mochila e use os atalhos para o moinho, o pão, as duas tortas e o ensopado. No celular, toque em **Usar** para colocar o moinho ou abrir a bancada interna. No PC use o botão direito. O atalho M visita o Moinho das Flores.

Rode `node build-trail.mjs` se mudar a planta ou o modelo do moinho. Depois de exportar as poses do Godot, execute `pnpm run build`, `pnpm test` e `node tools/check-windmill.cjs`. O teste gráfico usa Playwright, Edge, WebKit e perfis descartáveis em loopback.

## Configuração e reset de mundo

Abra Pausa > Mundo. Distância e shaders e Efeitos visuais levam aos controles nesta mesma aba; Vídeo e Efeitos ainda estão disponíveis separadamente. O botão Resetar mundo exige confirmação e elimina apenas o progresso do espaço ativo; os outros mundos e as configurações de vídeo e toque permanecem. Use um espaço descartável para testes.

Feche outras abas que estejam com a mesma partida aberta antes do reset, pois elas mantêm uma sessão própria e poderiam voltar a gravar o progresso antigo. A confirmação inicia novamente o mesmo espaço com a mesma dimensão do bioma; não apaga outras partidas nem as opções. A criação de outro mundo fica abaixo dos controles gráficos e efeitos no painel Mundo.

Para verificar a entrega, rode `pnpm test` e, após compilar, `node tools/check-world-reset.cjs` com Playwright, Edge e WebKit disponíveis. Nesta rodada, 82/82 testes Node e a verificação de criação, cancelamento, reset confirmado e recarga nos dois navegadores passaram. Os outros espaços e as preferências continuaram byte a byte iguais; as orientações retrato e paisagem foram testadas em emulação. A versão de iPhone não foi testada em aparelho físico.

SHA-256 das duas páginas idênticas desta build: `C1803A4DC312BE51EC69D7DD655EFB552E7AC927F15933BA25CA233BC9386F4F`.

Publicação v4 confirmada nos dois endereços públicos, [PC](https://cuboterra-015-pc.blackauk8192.chatgpt.site) e [iPhone](https://cuboterra-015-iphone.blackauk8192.chatgpt.site), sem login. Não houve push ao repositório GitHub.

## Polimento Web e iPhone — 30/12/2026

As janelas de vidro agora revelam as construções e o terreno por trás delas, com transparência do atlas. As duas tortas têm modelos originais distintos exportados do Godot. Trigo e frutas silvestres podem ser coletados na horta da Vila das Flores. Pão exige a bancada; a torta de maçã, a tortinha silvestre e o ensopado aparecem nas receitas da mochila. Comer restaura a saciedade sem curar os pontos de vida diretamente; no Criativo e com fome cheia não consome o item.

As pás do moinho da Rota das Lanternas não devem atravessar a casa ao girar no plano novo. O moinho ainda não é fabricável. A opção de moinho continua controlando a animação. No combate corpo a corpo, a mão secundária causa 70% do dano e tem intervalo de acordo com a ferramenta; cada mão possui recuperação independente. O arco mantém 5 de dano e 0,85 s.

A suíte Node desta rodada passou 77 dos 77 testes. O teste `node tools/check-glass.cjs`, com Playwright, Edge e WebKit disponíveis, usa uma origem e contextos descartáveis e verifica o contraste de uma parede atrás do vidro em duas configurações. O teste da Vigília passou nos dois navegadores, incluindo o botão real do sino, festa, escudo, um disparo, recarga da mão ativa e prioridade da chave. A rodada adicional de `check-phone.cjs` passou toque, inventário, guia, salvamento/recarga, retrato e paisagem em WebKit emulado, sem erros de página. O Safari físico não é considerado validado por estes resultados.

Ambas as páginas compiladas têm bytes idênticos. SHA-256 desta build: `B5AB58B8FF5EFF48F25AB64E05412297ADDC409DC2058E2A896012A48E97E41C`. WebGL não implementa o caminho Vulkan; nem todas as mecânicas e o catálogo do Godot estão presentes.

## Vigília dos Sete

O livro abre o **Diário da Descida**. Na volta à Vila das Flores, o nome da praça acompanha o jogador a pé. Recupere os seis selos nos pedestais, restaure o Jardim e toque o sino pelo diário no centro da praça. A opção de lanternas controla as fagulhas.

**No computador**, segure o botão direito com o arco equipado e solte para disparar. Com escudo, mantenha **X** para defender. **K** alterna a mão ativa. Escolher um número na barra volta à principal. A chave da mina, os selos e os altares na mira têm prioridade sobre a arma.

**No celular**, segure **Usar** com o arco ou **Defesa** para o escudo. Para mover a ferramenta para a outra mão, abra a mochila e toque em **Alternar mão ativa**. A seta junto ao nome mostra o lado secundário. O espaço destacado em verde guarda a outra pilha. Trocar a mão conserva o desgaste e os encantamentos.

**Testes**. Com Playwright, Microsoft Edge e WebKit instalados, execute `pnpm run test:vigil` no diretório web para conferir o sino e a chave em perfis descartáveis. O teste prepara os registros da campanha concluída e verifica os controles, o disparo, a persistência e uma visita ao pedestal. Também execute o teste de telefone descrito abaixo, que começa com o perfil vazio.

## iPhone e site · Toque e câmera

No diretório web, execute `pnpm install --frozen-lockfile` na primeira instalação e `pnpm run build` para atualizar **dist/index.html** e **dist/iphone.html** juntos. Os dois arquivos são idênticos e cada um contém a aplicação completa. No Safari, abra a página servida por HTTP ou HTTPS. Para reencontrar as partidas use o mesmo aparelho, navegador e origem. Não há sincronização de mundos entre dispositivos.

O jogo detecta tela de toque e dispositivos iOS. Para testar, use o parâmetro de URL ?touch=1 para toque ou ?touch=0 para computador. O perfil de toque começa com 6 chunks de raio ativo. Ajuste em **Pausa → Vídeo**. O tamanho de cada bioma continua na criação do mundo.

- Arraste o controle esquerdo para andar. Encoste na borda para correr. Arraste a paisagem com o outro dedo para olhar. Use **Pular** para saltar ou subir no voo.
- Segure **Atacar** para minerar. Com o arco na mão segure **Usar** e solte para disparar. Com escudo na outra mão aparece **Defesa**.
- No canto superior direito ficam diário, mochila e pausa. Em **Pausa → Mundo**, use os atalhos de viagem para a enseada e para a mina.
- Em **Pausa → Vídeo**, altere o balanço, FOV, texturas, raio e horizonte. Ao mudar a resolução ou a qualidade no telefone, use **Salvar e reabrir**. Em **Controles**, ajuste o toque, a inversão, o salto automático e a corrida.
- A opção de música usa um arquivo local escolhido para a sessão. A saída de áudio depende do aparelho.

### Verificação da entrega conjunta

Rode `pnpm test`. Com o pacote Playwright e seu navegador WebKit disponíveis no ambiente de testes, execute `pnpm run test:phone`. O teste recompila os arquivos, compara seus bytes, abre uma porta temporária somente em 127.0.0.1 e usa um perfil descartável. Para salvar capturas após compilar, execute node tools/check-phone.cjs seguido de um prefixo de caminho para as imagens. O jogo distribuído não carrega Playwright.

A tabela de previsão em src/forecast.json é gerada na raiz pelo Godot 4.8 com --headless --script res://tools/export_web_weather.gd. Consulte [a comparação com a versão Windows](../REGRESSAO_0.1.5_TOQUE.md).

## Caminho de Volta

Abra **J → Diário da Descida**. **Seguir objetivo** leva à chave, ao confronto ou ao selo pendente. **Guia da vila** usa a mesma sequência de salões no sentido da superfície. A casinha marca a volta e a mensagem de chegada confirma que você entrou na praça. Pressione **G** para visitar a Galeria Perdida e testar a subida.

O navegador lê os pontos de passagem compartilhados de `assets/living/descent.json`. O teste `tests/descent.test.mjs` percorre o terreno gerado para a seed 121126 com os controles da Web, inclusive nos biomas de 64 chunks.

## Mineração e impulso

Selecione uma ferramenta na barra e abra **E**. A linha **Encantar** mostra os próximos níveis e o custo em lingotes de cobre. O Criativo dispensa a cobrança. Passe o cursor sobre a ferramenta para consultar seus níveis. Também há receitas de machado e pá de madeira, pedra e ferro.

Segure o botão esquerdo para minerar. A barra sob a mira acompanha o bloco. Soltar, abrir um menu e trocar de espaço interrompem o progresso. O Criativo ainda quebra de imediato. Fortuna considera apenas carvão, diamante e deborita originais do mapa, com picareta de ferro para os dois últimos. No navegador, os blocos de minério ainda são itens colocáveis.

Com W e um toque em Ctrl, salte antes da borda para passar um vão plano de quatro blocos. A versão Web preserva suas velocidades terrestres próprias. Veja [a comparação com o Godot](../REGRESSAO_0.1.5_IMPULSO.md).

## Diário da Descida

A tecla **J** alterna o diário. Clique na aba **Diário da Descida**, examine as sete criaturas e use **Seguir objetivo**. A seta usa a câmera da partida. A distância aponta para a próxima curva ou para o pedestal. Abaixo de Y 50 o diário já abre nessa página. O botão de guia acompanha o próximo objetivo da campanha e não altera a partida gravada.

Os retratos vêm dos modelos do jogo, com a textura de 64 px. Para regenerar as imagens após alterar os modelos, rode `node tools/descent-portraits.cjs` dentro de `web` com Playwright e Edge instalados. O HTML final funciona com os recursos já incluídos. [Regressão](../REGRESSAO_0.1.5_DIARIO.md).

## Biomas e horizonte

O primeiro mundo abre em **Normal · 32 chunks**. Na pausa, escolha **Estendido · 64 chunks** em **Mundos salvos** e clique em **Criar mundo**. A criação usa um dos três espaços livres e aparece enquanto houver vaga. A opção de alcance na pausa vai de 32 a 256 chunks. Pressione **V** para a vista aérea.

Com o arco na mão principal e a outra mão vazia, segure o botão direito e solte para disparar. O escudo na outra mão tem prioridade para defender. O exportador traz do Godot os dois modelos de câmera, as 16 poses e a flecha. O Edge usa essas poses e uma volta simplificada ao repouso. [Testes](../REGRESSAO_0.1.5_HORIZONTE_ARCO.md).

## Mãos, armadura e câmera

Use **K** para transferir o item, **E** para equipar ferro e **F5** para alternar entre primeira pessoa, costas e frente. O corpo usa a aparência padrão do Godot. O motor Web preserva seu próprio catálogo e seu sistema de combate.

A exportação de `src/equipment.json` vem das malhas do Godot 4.8. O arquivo já acompanha os fontes. Para atualizar as malhas, execute na raiz do projeto em um perfil descartável. Os comandos abaixo usam os executáveis Godot e Node disponíveis no PATH.

```powershell
$ids = node --input-type=module -e "import './web/src/inventory.js';import {names} from './web/src/blocks.js';console.log(Object.keys(names).join(','))"
godot --headless --audio-driver Dummy --script res://tools/export_web_gear.gd -- $ids
node --test web/tests/equipment.test.mjs
node web/build.mjs
```

Cada vértice exportado ocupa 12 bytes. A posição usa três inteiros com sinal de 16 bits em décimos de milímetro. As duas coordenadas UV usam inteiros de 16 bits, seguidas da intensidade e um byte reservado. Os índices usam 16 bits. As páginas de equipamentos preservam os espaços de cor e os recortes dos itens fora do atlas compacto do terreno. O ID 8 do navegador representa o carvão carregado pelo jogador e recebe o modelo de carvão do Godot.

H leva à vila de Raul, o lenhador. Nos troncos, a face de apoio orienta a madeira. [Medições](../REGRESSAO_0.1.5_64_CHUNKS.md).

**Y** leva à chave da mina. Use Q nos altares. Após o primeiro selo, siga para norte, oeste e norte até o Jardim. A campanha compartilha os chunks da vila. [Rota e controles](../README.md).


Os sete guardiões usam as texturas da edição Windows. Vitral indica a faceta com uma luz móvel. Ferrúm só recebe dano no núcleo depois do terceiro impacto. A remodelação das espadas equipadas começou no Godot. [Resultados e diferenças](../REGRESSAO_0.1.5_INTEGRADA.md).

**G** leva à mina. Siga para oeste perto de Z −12 para encontrar os bosques de fungos e carvalhos. O atlas-base usa a mesma arte em 64, 32 e 16 px do aplicativo Windows. A mochila do navegador mantém seu próprio catálogo. [Testes da edição Bosques e Forja](../REGRESSAO_0.1.4_BOSQUES.md).

O balão na Web rende duas unidades com três folhas, um vidro, dois gravetos e uma tocha. A receita aproveita os materiais do catálogo Web. Leve carvão na mochila, selecione o balão e pressione Q ao ar livre. A ignição usa um carvão inclusive no Criativo. Use Q com carvão na mão para carregar mais 30 segundos. O queimador aceita até 60 segundos e apaga ao esvaziar.

**P** leva ao píer. Observe as três tartarugas, pressione **J** para acompanhar o diário e **N** para ver a enseada à noite. Em **Esc → Opções**, selecione 16, 32 ou 64 px. O navegador guarda a escolha.

Com o baú aberto, use Shift + clique para transferir nos dois sentidos. Na fornalha, envie minério e carvão, clique na receita e retire a saída. Shift + clique na receita processa lotes completos e tenta transferir o resultado. Se os três espaços estiverem vazios, a receita pode consumir os ingredientes da mochila diretamente. Esvazie o recipiente para quebrá-lo. [Resultados da rodada](../REGRESSAO_0.1.4_ENSEADA.md).

E abre o inventário. K troca o item da mão esquerda. Q negocia. Clique em uma pilha e no destino para movê-la. O botão direito pega a metade maior da pilha ou deposita uma unidade. Arraste com ele para distribuir. A pausa permite salvar em três mundos locais. Use ?demo=1 para habilitar a luz de apoio na seed 121126. Use **J** para consultar a Rota das Lanternas e receber o prêmio na praça.

A versão experimental usa Three.js r180 e WebGL 2. O arquivo `dist/index.html` contém jogo, texturas, biblioteca e gerador. No computador, pode ser aberto localmente sem conexão. No celular, use o site. O aplicativo do Godot e os mundos do jogador continuam separados.

O mundo tem 768 blocos de altura, de Y = −256 até 511. A clareira liga o chalé à entrada da mina. A descida em espiral atravessa cinco níveis de galerias com vigas, passarelas e veios de sete minérios. No mirante há uma costa com enseadas e ilhas. As árvores têm galhos, copas distintas e pétalas de cerejeira. De dia aparecem borboletas perto das flores. À noite, vaga-lumes.

## Vila das Flores

Use **H** e ande até um morador. Mire nele e use **Q** ou o botão direito. Cada pessoa oferece cinco trocas, com quatro unidades de cada por dia. Você começa com dois lingotes de cobre. A segunda troca com a mesma pessoa libera a oferta especial. A primeira luz do dia repõe o estoque.

As ofertas, a planta da vila e as falas vêm de `assets/living` no repositório. A pausa permite escolher português, inglês, espanhol ou chinês simplificado e ajustar os efeitos de animais e pólen. Os moradores da web permanecem nos pontos de venda. A mochila, o progresso e as trocas ficam no slot do navegador.

## Como jogar

| Controle | Ação |
| --- | --- |
| Clique na cena | Capturar o mouse |
| WASD, mouse ou setas | Andar e olhar |
| Espaço e Shift | Pular e correr, ou subir e descer em voo |
| F | Alternar voo |
| Botão esquerdo | Minerar ou atacar |
| H, depois Q ou botão direito perto de um morador | Visitar a vila e abrir as ofertas |
| E ou B, K | Abrir a mochila, trocar de mão |
| M, L, C, H | Ir para o moinho, o farol, o jardim e a vila |
| J | Abrir ou fechar o diário |
| 1–9 ou roda, depois botão direito ou Q | Selecionar uma ferramenta ou bloco e construir |
| R, I, G, V | Ir para clareira, mirante, mina ou vista aérea |
| N | Alternar dia e noite |
| Esc, F3 | Pausa e opções, dados de desempenho |

As opções de recorte de folhas, insetos e pétalas, ondas e vento ficam no navegador se o armazenamento local estiver disponível. Os mundos incluem blocos editados, mochila, posição, feira e descobertas. O combate e as receitas têm escopo menor que no Godot. Ainda faltam fauna completa, áudio, rede e leitura dos saves nativos. A navegação por toque e uma partida longa precisam de validação.

## O que a comparação mostrou

**Manter o Godot como base do jogo completo e desenvolver a edição web em paralelo.** Nos testes com a mesma geometria não houve vantagem consistente para o Three.js. No novo mundo, agrupar superfícies e reduzir o trabalho por quadro trouxe um resultado promissor para o navegador. A mesma técnica merece um teste na versão nativa.

### Mesma cena nos dois motores

Windows, RX 7600, Godot 4.8 Compatibility OpenGL e Edge 159.0.4402.72 com ANGLE Direct3D 11. GPU real, Godot em janela fora da tela e Edge sem janela em perfil temporário, usando Playwright 1.62.1. As duas capturas usam 1920 × 1080, MSAA 4× e a seed 121126 da revisão `1cd1192`. A câmera fica em (8,5 / 95,62 / 8,5), inclinação −0,19 rad, FOV vertical 109°. São 16 chunks de raio, 365 regiões do horizonte carregadas e estilo Bonito.

O Godot criou a cena. Um único recorte conservador reuniu as superfícies do terreno necessárias aos ângulos do teste. O navegador reutilizou as posições, índices, cores, atlas com mipmaps, máscara, instâncias de flores e os cálculos dos shaders do Godot. O índice foi invertido para a convenção de faces do WebGL. A fase da água foi fixada. Os dois lados desenharam **1.264 chamadas e 1.177.126 triângulos em todos os quadros**. A diferença absoluta média da captura fixa foi de 0,83 no vermelho, 0,75 no verde e 0,62 no azul, em uma escala de 0 a 255.

O teste mede o desenho do terreno. Ambos usam fundo liso, sem interface, entidades, simulação, geração ou atualização de chunks durante a medição. O comparador não reproduz uma partida completa. A câmera percorre os mesmos ângulos por quadro, em 144 quadros fixos e outros 144 em giro de ±0,12 radiano após aquecimento.

| Execução | FPS fixo | p50 / p95 do quadro em ms | FPS em giro | p50 / p95 do quadro em ms |
| --- | ---: | ---: | ---: | ---: |
| Godot sem limite | 133,2 | 7,26 / 10,09 | 128,9 | 7,44 / 11,25 |
| Edge sem limite solicitado | 106,1 | 9,20 / 13,10 | 118,3 | 8,20 / 11,30 |
| Edge padrão | 124,1 | 7,80 / 10,30 | 133,2 | 7,30 / 9,90 |

Os drivers e a apresentação dos quadros diferem. O Edge padrão chegou a superar a execução com os limites desligados. Uma rodada breve por configuração não permite distinguir com confiança variações de carga, driver e agendamento. O arquivo `dist/comparar.html` incorpora os dados da cena e permite repetir a parte web. Seu SHA-256 interno verifica a geometria antes da execução.

### Mundo Vivo jogável · medição histórica

O gerador web usa a mesma semente numérica, com outro algoritmo, outras montanhas e cavernas. O FOV é de 74° e o horizonte é formado pelos próprios 16 chunks, sem as 365 regiões externas do Godot. **Não dividir os FPS abaixo pelos FPS da tabela anterior para calcular ganho de motor.**

Mesma placa, 1080p, MSAA 4×, 797 colunas completas de dados no raio circular de 16 chunks, opções visuais ligadas. Cada ponto recebeu 40 quadros para aquecer e 120 para medir. As câmeras ficaram paradas, inclusive na posição aérea. A simulação e as animações ficaram ativas.

| Vista | Chamadas antes → depois | FPS antes do agrupamento | FPS sem limite, duas rodadas | p95 da segunda em ms | FPS com o Edge padrão |
| --- | ---: | ---: | ---: | ---: | ---: |
| Clareira | 585 → 247 | 254,7 | 449,6 e 459,8 | 3,7 | 144,0 |
| Mirante | 605 → 253 | 176,3 | 348,7 e 349,1 | 4,6 | 144,0 |
| Vista aérea | 632 → 252 | 181,1 | 323,6 e 337,2 | 4,0 | 143,8 |

A versão final ficou pronta em aproximadamente 3,1 a 3,5 s no servidor local, com os 797 chunks. O teste sem limite usa parâmetros de diagnóstico apenas na sessão descartável. A taxa de [requestAnimationFrame](https://developer.mozilla.org/en-US/docs/Web/API/Window/requestAnimationFrame) costuma acompanhar a atualização da tela. Os números são intervalos entre quadros do aplicativo, sem medir o que chegou fisicamente ao monitor. Faltam medições sustentadas em movimento, com outras placas e em navegadores diferentes.

## Como o terreno cabe no orçamento

- Um Worker gera os dados e constrói as malhas em segundo plano. A fila dá prioridade à vizinhança imediata e à direção de movimento. Os dados verticais usam índices relativos ao limite inferior.
- A superfície inclui a base das colunas vizinhas. Perto do jogador há uma faixa adicional de cavernas que acompanha a altitude. Cada vértice usa oito bytes e os índices são compartilhados.
- Chunks distantes formam lotes 2 × 2. Uma variante do shader evita o descarte de folhas além do alcance do recorte. Retângulos de água no mesmo nível compartilham faces, com ondas em coordenadas mundiais.
- As sombras das copas ficam na malha. Até seis tochas próximas contribuem por vértice. Borboletas, pétalas e vaga-lumes usam instâncias locais. O raio de carregamento permanece em 16.

## Reproduzir

Use Node 24 e pnpm com o repositório completo. O atlas original de Cuboterra vem de `../scripts/voxel/atlas_data.gd`. O HTML gerado incorpora a licença MIT do Three.js. Execute dentro de `web`.

```powershell
pnpm install --frozen-lockfile
node --test tests/*.test.mjs
node build.mjs
```

A automação opcional requer Playwright disponível para o Node e Microsoft Edge instalado. Para repetir a comparação nativa, primeiro importe o projeto com Godot Standard 4.8 no Windows. O script usa uma cópia descartável dentro de `web/dist`, redireciona os perfis locais e impede a captura do mouse do sistema. Ajuste o caminho do executável.

```powershell
./bench/native.ps1 -Godot "C:/Godot/Godot_v4.8-stable_win64.exe"
node build.mjs --bench
node bench/measure.cjs --uncapped
node bench/measure.cjs
node bench/playtest.cjs
node bench/live.cjs
node bench/live.cjs --normal
node bench/check.cjs
```

Os 23 testes de dados e inventário validam geração, limites, caminho até Y = −225, minérios, acesso ao abrigo, ilhas, copas, água, lotes e trocas. O teste automatizado no Edge cobre as quatro vistas, dia e noite, voo, movimento, mouse capturado, quebra e colocação de bloco, pausa, efeitos, F3 e redimensionamento. A verificação da vila incluiu a troca para espanhol, duas compras com a Luma e a abertura da mochila com B. As capturas foram inspecionadas. Ainda falta avaliação humana da experiência.

Para distribuir apenas o jogo, copie `dist/index.html`. Não publique a pasta de testes, os perfis temporários ou a cena bruta.
