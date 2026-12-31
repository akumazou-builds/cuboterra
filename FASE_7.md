# Fase 7 · energia e alquimia (0.1.3.7)

## Atualização da 0.1.5

Veja o [guia de montagem](README.md) e os [testes](REGRESSAO_0.1.5_ELETRICIDADE.md). Os módulos também funcionam na Web e no iPhone. O lingote de cobre na mão opera o contato de um condutor em solo. O indicador vermelho sinaliza o corte. As seis faixas da bateria mostram a carga. Na mira aparecem produção, demanda e reserva. O circuito do farol mantém a chave própria.

## Primeiro recorte

Circuito em mundo solo. Fabrique um **Módulo elétrico** na bancada;
uma coluna com lingote de cobre, vidro e lingote de ferro rende
dois módulos, que também aparecem no Criativo. Conecte módulos por uma
face, não apenas pela quina. Mire e use o botão direito com a mão
ativa vazia para alternar **fio → eólico → bateria → luminária → hidrelétrico → fio**. Agachar e clicar com o botão direito também
configura o módulo.

O eólico fornece de 0 a 5 unidades por segundo, conforme o vento
regional, e para se o céu acima ficar coberto. O hidrelétrico
fornece 4 unidades/s com água corrente adjacente; fonte parada
não funciona. Uma lâmpada gasta 1 unidade por segundo. A bateria guarda até 12 unidades:
a rede dá prioridade ao consumo e armazena o excedente. Sem
geração disponível, a bateria alimenta a lâmpada até acabar.
O módulo ligado usa a emissão de luz dos voxels. Remover um fio
separa a rede; mudar o tipo de uma bateria ou quebrá-la descarta
sua carga. Reabrir o mundo não dá carga grátis.

**Pedra Filosofal:** é um catalisador reutilizável. Na bancada,
use um lingote de deborita no centro, vidro à esquerda e à direita
e ouro em cima e embaixo. Para carregar,
segure a pedra e clique com o botão direito numa bateria ativa
tendo carvão no inventário. No modo Sobrevivência, usa uma unidade
de carvão para acrescentar até 6 de carga, sem passar de 12.
Nenhum carvão é gasto em uma bateria cheia ou num alvo inválido.

Os IDs dos dois estados do módulo ocupam os últimos dois bytes
livres da grade CBT1. O módulo 254 é o item; 255 é só o estado
aceso. A Pedra Filosofal é um item com ID separado. Tipo dos
módulos e carga ficam no registro de entidades da rede, sem
converter chunks ou trocar o esquema dos mundos antigos.
A simulação trabalha com chunks ativos. A rede é remontada por
eventos de bloco e de chunk; não se procura módulo em todos os
voxels a cada quadro. Um circuito sem atividade não fica rodando.

## Escopo seguinte

- Modelos e sinalização próprios para cada função. A Pedra
  Filosofal é o primeiro experimento com alquimia, não um sistema
  completo de experimentação ou transmutações.
- Sincronizar rede, itens e carga no multiplayer quando a LAN
  suportar esses tipos de estado. O protótipo atual é apenas solo.
- Revisar a luz, os controles e o desempenho em janela no Windows.

## Evidências em Godot 4.7.2

- `tools/check_energy_grid.gd`: 17/17 de regras locais.
- `tools/check_energy_world.gd`: 28/28, mundo descartável em
  Sobrevivência/Pacífico. Com mira e cliques, montou o circuito
  atravessando a borda de dois chunks, salvou e reabriu, quebrou
  um fio e descarregou a bateria. A Pedra forneceu 6 + 6 unidades
  por dois carvões; a terceira tentativa não consumiu nada e a
  Pedra foi preservada. A plataforma e pilhas eram do ensaio.
- O catálogo final tem 316 IDs e 212 receitas estáticas. A
  lâmpada acesa e a runa antiga não aparecem no Criativo.
- A regressão WSS da fase anterior passou no loopback; não
  implica energia no multiplayer ou validação no Windows.

## Alquimia avançada

A receita da Pedra Filosofal em Sobrevivência é liberada pela
coleta dos seis selos reconhecidos pelo ritual, **antes** do
confronto com Odran. Os selos não são consumidos e não basta
copiá-los para a mochila. Criativo mantém acesso de teste. O
lugar narrativo definitivo da Pedra poderá mudar; neste recorte,
ela é fabricada na bancada após a condição de fim de jogo.

Na bancada 3×3, coloque uma peça de tulameenita normal, carvão
(fonte de carbono) e a Pedra Filosofal em qualquer ordem. A troca
equivalente consome só a peça original e o carvão, devolvendo a
mesma parte de armadura em tulameenita transmutada. Preserva o
nível de Proteção e a proporção de desgaste, sem reparar a peça.
A receita existente da tulameenita comum não é substituída.

O bônus de **30% da tulameenita** multiplica a parcela de
Proteção das runas, não toda a redução de dano. Um conjunto
de diamante sem runas reduz 48%, contra 45% da tulameenita
normal. Com Proteção III em todas as peças, os valores passam
para **66%** no diamante e **68,4%** na tulameenita normal.
A transmutada também herda o bônus; aumenta proteção base
e durabilidade, sem tornar o jogador invulnerável.

## Bancada de Poções

Na bancada 3×3, use **vidro / vazio / vidro** na primeira linha,
**lingote de ferro / vaso / lingote de ferro** na segunda, e
**vazio / lingote de ferro / vazio** na terceira. Coloque a bancada
de poções no mundo e interaja para ver as fórmulas. Cada mistura
rende uma poção e exige uma garrafa vazia; a água da mistura já
vem da bancada. Um vaso normal sozinho não faz poções.

| Mistura | Além da garrafa vazia | Efeito |
|---|---|---|
| Cura | Favo de mel + frutas silvestres | Recupera até 6 pontos de vida |
| Fôlego | Cogumelo marrom + flor azul | Não perde ar debaixo d'água por 30 s |
| Resistência | Lingote de ferro + cogumelo vermelho | Reduz o dano recebido em 20% por 20 s |

## Livros por missão, sem comércio

NPCs raros oferecem missões em mundos solo no modo Sobrevivência.
O **clérigo** pede três biomas diferentes do bioma onde a missão
começou. O **mago** pede subir a Y≥90 e descer a Y≤32. A **bruxa
do pântano** pede entrar na água de dois chunks diferentes do
pântano. Aceite antes de explorar e volte a um especialista da
mesma classe. Depois da missão, escolha um livro. Não há moeda,
troca de ingredientes ou fabricação do livro pelo jogador.

- Clérigo e mago: **Proteção** sobe um nível até IV;
  **Renovação** recupera 35% da durabilidade máxima.
- Bruxa: **Proteção Menor** sobe um nível até II;
  **Renovação Menor** recupera 15% da durabilidade máxima.

Aplique o livro à armadura na grade de fabricação, em qualquer
ordem. A Runa de Proteção de versões antigas ainda é lida nos
saves, mas não pode ser obtida ou aplicada nesta versão. A
Bancada de Poções não é uma mesa de encantamento.

Cada especialista usa som próprio e curto. Em mundos novos,
as casas dos clérigos variam entre capela com campanário,
claustro e santuário baixo; os magos aparecem no observatório,
na biblioteca em degraus ou na estufa. A escolha é determinística
pela semente e a mesma na geração perto e no horizonte. Mundos
antigos não têm suas vilas redesenhadas.

## Verificação do fechamento nos fontes

- **22/22** nas fontes de energia, incluindo turbina na fronteira
  de chunks e mudança de vento/cobertura por evento.
- **38/38** na Bancada de Poções pelos controles, efeitos, frascos,
  quebra e retomada de mundo. **52/52** na armadura alquímica.
- **44/44** nos fluxos de conversa, missão e recompensa dos
  três NPCs com interação real; destinos e deslocamentos longos
  usam pontos de teste, não uma viagem contínua a pé.
- Plantas verificadas com portas livres, três camas alcançáveis
  por construção e três formatos por classe. Som verificado
  no sinal do mixer, não em alto-falantes.

Fechamento nos fontes para o modo solo. Não inclui uma nova
exportação Windows, nem sincronização dessas mecânicas na LAN.

## Polimento de modelos, mãos e sons

- O escudo tem aro de ferro, rebites e empunhadura real; a pintura original do
  jogador aparece no brasão de frente e na pequena insígnia traseira.
  A mão e os itens usam profundidade no primeiro plano.
- O arco tem perfil em facetas, corda ligada às extremidades e seis estados
  cosméticos compartilhados. A pequena soltura acompanha o disparo existente;
  não acrescenta uma etapa de carregamento ou muda dano, mira ou alcance.
- Os cinco barcos têm miniaturas de casco aberto, com proa e popa em degraus,
  bancos e remos recolhidos. Ferramentas ganham identidade por material;
  os consumíveis e itens especiais, por silhueta. Formas menores de construção
  e móveis são representadas na mão. Os demais ícones recortados ganham volume
  pelas bordas, em uma malha compartilhada por tile, sem alterar o inventário.
- A bancada de poções se distingue do vaso comum por suporte de cobre e frascos.
  O mundo reutiliza a cerâmica existente, com lotes por chunk mantidos por evento.
- Clérigo, mago e bruxa têm roupas, acessórios e saudações distintos. Brocaço,
  Dona Brota, Vitral, Barão das Comportas, Ferrúm, Ardelume e Odran têm novas
  marcas, materiais e efeitos de alerta ou impacto, sem mudança de ataque,
  colisão, alcance ou câmera. São 30 efeitos originais em PCM mono no pool
  espacial existente, sem amostras externas nem processamento contínuo.

A auditoria do rig verifica os **316 itens do Criativo** nas duas mãos e nas
três câmeras. A verificação de áudio exercita o cache e os acionamentos no
barramento SFX. A janela em Windows, a qualidade em alto-falantes e a taxa de
quadros no i3 não são cobertas pelas suítes headless.
