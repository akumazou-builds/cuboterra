# Cuboterra 0.1.3.5 · Os Reinos Sob a Terra

Base da branch dev/0.1.3.5 em 36a6faaaf6efdf242d228b745f68f9aa9824a998.
Godot Standard 4.7.2, GDScript e GL Compatibility.
Fechamento do escopo entregue nos fontes; validação gráfica e release pendentes.

## Fechamento nos fontes

O escopo integrado é uma mina com chave, portão e atalho, sete
ambientes subterrâneos, sete chefes opcionais da progressão, seis
selos naturais, ritual e pórtico restaurado. O Brocaço começa ao
entrar em sua arena com a chave; os outros encontros têm interação
voluntária. Foram conferidos inventário, pausas, descarregamento
local, a reabertura de mundos e a compatibilidade do armazenamento.
Não equivale a uma release nem a um executável exportado.

- **Pacífico:** a campanha anterior completou 140/140 checagens,
  num save novo da superfície ao pórtico reaberto. Mina → Raízes
  e Ferruginosas → Fornalhas foram percorridos pelos controles.
- **Normal:** o duelo final passou 12/12 ao retomar uma cópia legítima dos
  seis selos e do rito. Em duas novas tentativas contínuas, a primeira morreu
  no caminho da Mina (1/7); a segunda atravessou a ligação e obteve três
  selos, mas morreu sob pressão de hostis no duelo do Barão (3/7). Não foi
  comprovada uma campanha contínua no Normal.
- **Outra semente:** 121126 passou 47/47 verificações geométricas locais. O
  gerador agora estabiliza apenas areia/cascalho no primeiro teto acima da
  folga da rampa, sem mover o traçado ou alterar água. Os 35 passos ficaram
  livres após o assentamento; arquivos previamente gravados não são reparados
  nem convertidos.
- **Regressão:** o gate de fontes passou 8/8 suítes no Godot 4.7.2 headless.
  As auditorias independentes de armazenamento, aparência no motor, ícones e
  áudio digital complementam a campanha. Os 84 chunks percorridos na
  referência Pacífico mantiveram blocos e biomas idênticos no gerador antes e
  depois do ajuste da rampa.
  O relatório do Criativo confere 303 IDs e 210 receitas.
- **Sem mudanças de formato:** mundos normais continuam v3/CBT1.
  CBT2 é um trial isolado; não migra mundos existentes. Mundos
  pré-Lagos podem ficar em 5/6, sem um lago ou selo inserido à força.

Os quatro cortes restantes são artifícios do teste automatizado,
não atalhos oferecidos ao jogador. Não se provou a viagem a pé
dessas quatro ligações nem uma campanha inteira na segunda semente.
A lista de janela no i3 ainda vale: imagem, som audível, tempo de
quadro e pico de memória com renderização. O pico Linux de 498 MiB
foi de uma execução curta headless, não RAM no Windows nem VRAM.
O objetivo de 3,33 ms e 4 GB no hardware de referência não foi medido.

O plano original abaixo era mais amplo: esta revisão não entrega
lava nas Fornalhas, um sistema amplo de novas ruínas e armadilhas
nem a restauração de um palácio inteiro. Lumélia é ambientação e a
vitória final restaura o pórtico visual, mantendo a passagem livre.

## Percurso planejado (histórico)

Entrar por uma galeria, explorar as Grutas das Raízes, minerar e alcançar a
Mina do Sino Partido. Resolver um mecanismo, enfrentar Brocaço, coletar a
recompensa e reabrir o mundo. Validar este percurso antes da expansão.

1. Medir a base, conferir IDs, leitura legada e orçamento de memória.
2. Versionar a geração, conectar salões e medir visibilidade por seção.
3. Integrar biomas, mineração, água e lava. Proteger vilas e rocha-base.
4. Construir ruínas e dungeons com caminhos validados, enigmas e armadilhas.
5. Ativar criaturas, arenas e recompensas por eventos da simulação próxima.
6. Integrar equipamentos, texturas originais de 32 px, iluminação e áudio.
7. Repetir regressão, medir RAM do processo e comparar as câmeras no i3.

Os sete ambientes previstos são Grutas das Raízes, Jardins de Lumélia,
Galerias Ferruginosas, Catedrais de Cristal, Lagos do Silêncio, Fornalhas
da Terra e Jardim Petrificado. Os pares de chefes são Brocaço e Dona Brota,
Barão das Comportas e Vitral, Ferrúm e Ardelume. Seis selos despertam Odran.
A vitória restaura o palácio e permite continuar no mundo.

## Critérios de integração

Executar tools/check_release.gd após cada integração. Conferir a obtenção
e o uso de cada item público. Manter os estados internos fora do Criativo.
Preservar saves, entidades e o campo cargo. Usar um XDG_DATA_HOME temporário
por suíte. Comparar a vila 1557406479, o voo 121126 e comércio na semente 1.
Medir o quadro completo contra 3,33 ms e o processo contra 4 GB no i3.
Resultados headless não validam a imagem, a escuta ou o desempenho gráfico.
## Referência anterior às integrações

Cópia isolada de `36a6faaaf6efdf242d228b745f68f9aa9824a998`, Linux com Godot Standard 4.7.2.stable.official.ed1daf0bf em modo headless. Importação com saída 0 e erros ao abrir o socket TCP do editor no ambiente restrito. O lint verificou 66 scripts com zero erros e seis avisos. Os nove testes de algoritmos em Python passaram.

Cada suíte usou seu próprio diretório temporário de dados XDG, em até três processos simultâneos, sem acelerar os quadros. As contagens correspondem às linhas PASS e FAIL. A auditoria release usa um relatório separado.

| Suíte | PASS | FAIL | Saída |
|---|---:|---:|---:|
| `ai_audio` | 76 | 0 | 0 |
| `demo` | 31 | 0 | 0 |
| `ecology` | 40 | 0 | 0 |
| `expansion` | 35 | 0 | 0 |
| `fauna_appearance` | 15 | 0 | 0 |
| `fauna_motion` | 10 | 0 | 0 |
| `frontier` | 149 | 0 | 0 |
| `lake` | 5 | 1 | 1 |
| `livery` | 8 | 0 | 0 |
| `phase2` | 79 | 0 | 0 |
| `phase3` | 50 | 0 | 0 |
| `player_motion` | 24 | 0 | 0 |
| `release` | — | 0 | 0 |
| `skin_library` | 10 | 0 | 0 |
| `skins` | 13 | 0 | 0 |
| `spawn` | 7 | 0 | 0 |
| `swim` | 13 | 0 | 0 |
| `village_blocks` | 125 | 0 | 0 |
| `weather` | 11 | 0 | 0 |

- Auditoria do Criativo · 297 IDs previstos · 297 slots
- Receitas estáticas testadas 210
- Cuboterra · 297 entradas no Criativo · 0 falhas

- `lake` — release

O Godot apontou objetos ou recursos pendentes ao encerrar `ai_audio`, `fauna_appearance`.
A suíte lake espera 0.1.3.3 e o menu da base mostra 0.1.3.4. As verificações em modo headless não demonstram FPS, consumo no i3, gráficos ou áudio audível.
## Auditoria de IDs antes da ampliação

- Em scripts/core/ids.gd os blocos e estados ocupam 0–253. Sobram 254 e 255. Os itens já ocupam 256–388. O ID 256 identifica o graveto. Ampliar o tipo numérico por si só não resolve a colisão. Reservar uma faixa lógica separada para blocos adicionais e manter os IDs existentes.
- Em scripts/voxel/block_database.gd revisar is_valid, shape_of, is_solid_block, as sete tabelas indexadas por ID e as três entradas de textura por bloco. O conteúdo de uma tabela booleana continua cabendo em byte. Os índices do atlas são independentes dos IDs.
- Em scripts/voxel/voxel_chunk.gd cada grade 16 × 128 × 16 usa 32.768 bytes. Em chunk_storage.gd o formato CBT1 exige esse tamanho descomprimido e usa DEFLATE. Em gen_job.gd a leitura vazia leva à regeneração. Preservar o leitor CBT1, distinguir arquivo ausente de formato desconhecido, testar gravação atômica e nunca sobrescrever dados desconhecidos. Comparar paleta local com representação ampliada só em chunks que precisarem, incluindo custo nas cópias em trânsito.
- Revisar os acessos à grade em terrain_generator.gd, villages.gd, voxel_chunk.gd e voxel_world.gd, a passagem de vizinhos por mesh_job.gd e o buffer de bordas e consultas do chunk_mesher.gd. Não confundir o passo vertical de 256 células com o limite dos IDs. Altura, biomas e luz têm domínios próprios. Recalcular estimativas de memória e medir geração, malhas e edição em fronteiras.
- Revisar scripts/systems/item_database.gd, scripts/ui/inventory_ui.gd e scripts/core/ids.gd para classificação e catálogo. is_block identifica faixa, não validade. Em scripts/player/inventory.gd validar leitura de pilhas antigas e novas, incluindo a conversão de pétalas 92–97 em 91 e a colmeia cheia 61 aceita em pilha antiga, mas ausente da paleta. Conferir também recipientes, alforjes, receitas, comandos, saques e equipamentos.
- tools/check_block_ids.gd fixa o contrato atual e testa CBT1 em diretório descartável. tools/check_release.gd confere também os slots reais do Criativo. Atualizar os dois ao ampliar o contrato sem apagar os casos legados.

## Primeiras plantas

DungeonPlan produz e valida a planta lógica da Mina do Sino Partido.
A suíte check_dungeons exercita mil sementes, a chave antes do portão,
o caminho até a arena e o atalho após vitória. A planta lógica não cria nós por si só.

## Brocaço e o Selo do Sino Partido

A primeira integração abriu a mina em mundos novos com metadados v2 e `brocaco_layout: 1`. Uma versão antiga
não abre esses mundos nem seu backup v2, o que evita perder o selo ainda
desconhecido por ela. Saves com metadados v1 seguem legíveis e continuam
gravando v1. O layout da mina
é o mesmo; portões temporários usam o terreno carregado para seleção e
colisão, sem gravar blocos de portão nos arquivos. Saves criados antes
desse campo conservam as passagens abertas, inclusive se o jogador
salvou dentro da arena. O formato dos chunks continua CBT1.

O jogador interage com o piso sob a placa da chave para abrir a arena.
O chefe só é criado na área local ao entrar após pegar a chave. A
investida tem preparação, direção fixa e uma janela de dano integral
se o chefe atingir a borda ou um obstáculo. O modelo voxel compartilha
malhas; não anima fora do encontro. O acesso aos portões é atualizado
por eventos de chunks relevantes e de progressão, sem varredura global.

A vitória abre o acesso ao pedestal e ao atalho. O Selo do Sino Partido
usa o ID 389, tem ícone próprio de 32 px, não tem receita e entra na
paleta do Criativo. Vitória e concessão são registradas por mina, no
mesmo arquivo que o inventário. Sem espaço, o selo fica pendente para
uma próxima visita. O combate e o atalho não exigem CBT2.

### Verificações do encontro

No Godot Standard 4.7.2 headless, `check_brocaco_core` passou 18
verificações e `check_mine` passou 11, incluindo as três sementes de
referência. `check_brocaco` passou 23 verificações com os controles do jogo
em um mundo novo descartável: caminhada a partir da entrada subterrânea,
chave, esquiva, luta, atalho, mochila cheia, reabertura, concessão única
e nova visita à arena sem reaparecimento. Começar pela entrada não valida
o caminho desde a superfície. A auditoria confirmou 298 slots no Criativo
e 210 receitas. As 10 falhas de comércio/ferraria em `check_phase2`
também ocorreram em a841e9b no mesmo Godot. Não houve teste em janela,
escuta física ou medição no Windows/i3.

### Polimento da mina e proteção de saves

O portão mostra grade de metal e bronze; chave e selo têm pedestais com
silhuetas distintas. Os cliques no próprio objeto respeitam o alcance e
a parede mais próxima. O chefe usa sinais de áudio posicionais para
preparação, impacto, atordoamento e vitória. O reconhecimento do jogador
abrange as bordas da sala sem ampliar o deslocamento da investida.
A validação do som em alto-falante continua pendente.

Em 41 ciclos da semente 1557406479, o teste de 64 eventos de chunk reduziu
as reconstruções de MultiMesh de 3 para 1, e as alterações nas barreiras
de 81 para 27. Usar a chave deixou de criar outra MultiMesh (1 para 0)
e passou de 45 para 9 alterações nas barreiras. O teste headless não
mostrou ganho temporal consistente e não mede FPS.

O backup de `world.json` é rotacionado apenas a partir de primário legível,
por substituição atômica; um erro de escrita não apaga a última cópia
válida. Um primário de versão futura não pode ser aberto pelo backup mais
antigo nem sobrescrito. A suíte `check_mine_save` injeta falhas de I/O, verifica reabertura e
cobre recompensa independente em duas minas. Outro teste cobre backups
de versão futura mesmo sem primário legível. Se o salvamento falhar na
saída, o jogo mantém o mundo aberto e oferece nova tentativa; o autosave
não anuncia sucesso falso. São falhas simuladas, não um teste de queda
de energia.

### Visor do Brocaço

Os olhos do visor mostram segmentos que enchem durante os 0,90 s
de preparação, uma barra cheia na investida e um traço partido no
atordoamento. O visor usa a fase e o progresso que o combate já envia,
sem relógio próprio, luz, novos nós ou novas malhas. Abertura, duração,
direção da investida, colisão, raio da broca, queda e gravação não mudam.

Foram comparadas 230 poses e raios da broca, com hashes iguais.
Em Godot 4.7.2 headless, 19 verificações de cena pelos controles
e 40 de câmera e geometria. A aparência em janela e o custo
de GPU/FPS permanecem sem validação.
Em ângulos oblíquos, a própria broca pode esconder parte do visor;
a pose original continua indicando o atordoamento.

### Entrada caminhável e animações do Brocaço

Mundos novos usam metadados v3 com `cave_layout: 2`: uma mina elegível
recebe uma rampa com degraus da superfície até a galeria. Sem patamar
seco e livre, a geração não força uma saída (por exemplo, na mina
testada da semente 121126). Na semente 1557406479, região (-2,2), o
patamar fica em X −158, Y 46, Z 340; a boca em −159, 46, 340. Os
layouts 0 e 1 continuam disponíveis para os mundos existentes, sem
retroajuste de terreno; o formato de chunks permanece CBT1.

O giro inicial é gradual, mas a trajetória continua fixa durante a
carga. O visual ganha antecipação, passos diagonais, reação ao golpe,
atordoamento e queda com frenagem da broca. A transição da derrota
pausa junto com o jogo e termina sem ficar atualizando o chefe.

O Godot 4.7.2 headless passou 51 verificações da entrada à saída
(`check_brocaco.gd -- --surface-roundtrip --animation`), 41 no núcleo
do combate, 22 no visual e 29 na geração da rampa. Também foi possível
descer e subir na semente 1, na região (-7,3) (6 verificações no controle
do jogo, com `--surface-only --surface-roundtrip --seed1`). As rampas
foram atravessadas sem salto automático. O teste parte do patamar,
não do nascimento padrão na superfície. A caixa de seleção da broca
acompanha a pose ao atacar, sem alterar a colisão ou dano da carga.

O mesmo conjunto de 384 chunks teve blocos e biomas idênticos antes e
depois do filtro do planejador para chunks fora da rota. Na região da
mina de referência, a mediana do planejamento isolado caiu de 88 para
16 µs. A animação mais detalhada custa cerca de 3,8 µs por pose no
microteste headless e conserva 8 instâncias e 5 malhas, sem recriação
nem atualização contínua depois da queda. Nenhum dado mede FPS no i3.

## Geração de terreno

Na primeira rodada da 0.1.3.5, os mundos novos gravavam cave_layout 1. Sem o campo, a geração
continua igual à da fase 4 inclusive nas regiões sem arquivo .chk. O jogo
salva apenas chunks modificados, por isso ausência de arquivo não comprova
que a região é inédita. Os workers usam o mesmo campo do gerador principal.

A rede abre pedra em regiões de 128 × 128 com salões, varandas ocasionais
e galerias cardinais antes da geração dos veios. A margem de oito blocos
sob o terreno pode interromper passagens. check_cave_connections testou
200 rotas em rocha uniforme e 100 sementes. check_caves comparou SHA-256
do legado, biomas, superfície, rocha-base e geração reversa nas três sementes.

### Grutas das Raízes · primeiro passe visual

Salões naturais secos sob biomas vegetados podem receber raízes
facetadas e tufos de musgo. O salão é escolhido de forma determinística
por região, sem alterar a geração ou mesclar o visual à malha do terreno.
A região da Mina do Sino Partido fica fora da seleção.

O efeito existe apenas perto do salão e em chunks simulados. São até
oito pontos por salão, em no máximo quatro chunks, e uma malha por
chunk. As sondas se limitam a colunas candidatas e acontecem ao entrar,
carregar ou alterar um apoio; não há processamento próprio por quadro.
A âncora exige pedra no teto, coluna seca, piso natural e espaço acima
do personagem. A decoração não tem colisão, não grava blocos e some
quando o apoio deixa de existir. Uma pedra removida e reposta com o
mesmo ID fica indistinguível do estado anterior após reabrir o mundo.

Referência: semente 1557406479, região (-2,3); centro do salão em
(-212,23,442) e piso seco perto de (-212,14,442). A geometria liga
o salão à rede existente. Não é um novo ambiente de loot, geração ou
criaturas; outros biomas e chefes continuam planejados.

No Godot 4.7.2 headless, o teste com controles normais passou 23
verificações: parte da galeria
seca, caminha ao salão e confere montagem, retirada do apoio, descarga
e retorno sem duplicar. Uma fixture separada comprova que a única
mudança persistida foi o voxel minerado: 22 verificações e nove hashes
do gerador iguais ao commit anterior. Validamos também reabrir parado
dentro do salão, sem exigir movimento para reconstruir o cenário.
Na câmara de referência foram oito âncoras em três malhas (848
triângulos). A bancada `bench_root_grotto_events.gd` observou zero
leituras de voxels ou reconstruções em repouso e em 80 eventos de
movimento dentro da área. O tempo é de CPU no Linux, não FPS ou VRAM.


### Dona Brota · desafio opcional nas Grutas

Em salões das Raízes com piso natural seco, folga e base firme, o
pedestal oferece um desafio opcional. Entrar na Gruta não ativa a
guardiã. Na semente 1557406479, região (-2,3), o pedestal fica em
(-212,15,446) e a guardiã em (-214,15,442). A seleção não altera terreno
e recusa salões sem espaço ou com chunks ainda não prontos.

Dona Brota prende uma erupção a um ponto do chão, indica o raio antes
do golpe e abre uma janela de vulnerabilidade. Sair do raio, usar o
escudo ou usar cobertura permite evitar o impacto. O aviso e as raízes
da erupção reutilizam suas malhas; som e efeito de impacto só disparam
em transições. Ao sair da arena, a IA suspende sem gastar trabalho por
quadro e retém a vida até sair da Gruta. Alterar o apoio interrompe o
duelo. O modelo distingue preparação, erupção, exposição e derrota.

A vitória é registrada por região, não reaparece ao reabrir o mundo e
conta como vitória de chefe. O selo físico foi acrescentado no
incremento abaixo; sua ligação com Odran ainda não está disponível.

No Godot 4.7.2 headless: 17 verificações da cena (percurso da galeria,
invocação opcional, esquiva, dano, vitória e reabertura), 30 do núcleo,
14 da arena, 13 do visual e 37 da persistência. A cena foi vencida em
Sobrevivência com controles normais, sem dano recebido. A defesa
reduziu os golpes de ferro de 6 para 1,5 fora da janela aberta. O
visual manteve 11 instâncias, 6 malhas compartilhadas e 768 triângulos;
a medição é estrutural, não de FPS. Faltam imagem em janela, escuta
física e teste no i3.

#### Polimento do círculo de aviso

O aviso é um círculo travado no ponto anunciado. A borda marca o
mesmo raio desde o início; só as folhas internas se movem. A
erupção continua outra malha, com raízes 3D que aparecem no mesmo
ponto e não perseguem o jogador. Raio 1,35, aviso de 1,10 s,
erupção de 0,26 s, guarda exposta de 2,60 s e dano bruto 5,5
não foram alterados. O visual não cria luz ou colisão.

O aviso passa de 48 para 24 triângulos, com um lote. O cancelamento
remove os efeitos e os relógios locais sem deixar trabalho em repouso.
No Godot 4.7.2 headless, 32 verificações de cena pelos controles
e 23 de geometria da câmera. A projeção não mede a aparência
em janela nem FPS. O solo e os registros de vitórias e selos não
mudam pelo visual.

#### Selo da Raiz Desperta

Depois da vitória, o botão direito no novo pedestal concede o Selo
da Raiz Desperta (ID 390, pilha de 1, arte 32×32). Em Sobrevivência
a coleta é única por mundo; vencer outra Gruta não duplica o item.
Grutas registradas como vencidas no save anterior já são elegíveis.
A mochila cheia deixa a coleta pendente. O pedestal exige um apoio
seco e firme e pode mudar para um ponto próximo se o apoio for
minerado. O registro de coleta e a pilha são gravados juntos no
manifesto; uma falha na gravação mantém ambos na sessão para retentar.

Mantém o padrão normal v3/CBT1, sem novas entidades persistentes,
regras de luz, blocos, receitas ou mudança na geração. A auditoria
encontrou 299 slots distintos no Criativo e as mesmas 210 receitas.
Os 26 testes de concessão/persistência, os 13 da localização do
pedestal e as 2.600 verificações do contrato de IDs passaram
no Godot 4.7.2 headless. Na referência, o pedestal usa (-212,15,446);
eram necessárias 20 leituras de voxel para escolher o ponto. Um apoio
minerado fez o pedestal passar à coluna vizinha (-211,15,446).
A bancada não registrou novas leituras em repouso ou nos 80 movimentos
locais. O teste de cena registrou 30 verificações no fluxo real e 10
com vitória prévia, incluindo mochila cheia, reabertura e coleta pelo
controle real. Versões que não conhecem o ID 390 não devem
regravar um mundo que já recebeu o selo. Ainda não ativa Odran.


### Galerias Ferruginosas · primeiro passe visual

Salões compatíveis ganham crostas opacas de oxidação sobre faces
reais de pedra ou minério de ferro. Não são novas jazidas, não geram
saque e não mudam colisão, blocos ou saves. As manchas aparecem só
perto do salão, em chunks simulados. As faces inundadas, paredes
ausentes e rotas já reservadas à Mina ou às Raízes são excluídas.

O mesmo controlador das Grutas seleciona um único tema por região,
reaproveitando os eventos de posição, streaming e edição. Cada
sonda do controlador lê até seis células, há no máximo oito candidatas por salão
e um lote opaco por chunk. Se o apoio some ou a face encharca, aquela
mancha sai do lote, sem migrar para a face que ficar atrás da que foi
minerada. Nenhuma atualização é executada continuamente com o
jogador parado.

Referência na semente 1557406479, região (-2,4): centro da câmara
(-197,14,574), piso seco próximo de (-197,8,574) e entrada da
galeria perto de (-195,10,568). Dona Brota continua restrita às
Grutas com arena compatível. Este é um primeiro passe de
ambientação, não uma dungeon com chefe ou item novo.

No Godot 4.7.2 headless, a cena teve 27 verificações (caminhada,
mineração, descarga e retorno), a persistência teve 24, e os testes
de plano/âncora/visual tiveram 10/47/6. Na referência, ficaram quatro
malhas opacas com 548 triângulos ao todo. Sem novas leituras de voxel
ou reconstruções parado, em deslocamentos locais ou eventos alheios.
O hash da geometria das Grutas e os eventos da Dona Brota permaneceram
iguais. Não houve teste em janela ou no i3.


### Percurso integrado da fase 5

O driver `tools/check_phase5_journey.gd` usa a semente 1557406479 e
um único mundo descartável em Sobrevivência. O teste de referência
usa Pacífico para isolar a rota e os dois chefes dos encontros
aleatórios; ambos os chefes mantêm suas mecânicas. O kit de teste
(espada, armadura de ferro e pão) é entregue só no início. O ponto
inicial é o patamar da superfície, não o nascimento padrão. Depois
de abrir a cena o driver usa o movimento, a mira e os comandos do
jogo, sem editar o terreno para abrir rotas.

A rota guiada conecta a Mina do Sino Partido, Grutas das Raízes e
Galerias Ferruginosas. O driver recolhe o selo do Brocaço, reabre a
Mina a partir do raio de invocação vencido, vence e reabre a Gruta
da Dona Brota e, por fim, salva e reabre nas Ferruginosas. Confere
a mesma identidade do mundo, os registros por região, o selo
único e a ausência de avisos, atores e malhas fora de seu próprio
encontro. Metadados v3/CBT1 normal permanecem o padrão.

As tentativas exploratórias em Normal não completaram a cadeia
inteira: uma venceu ambos os chefes, mas travou ao seguir o
corredor das Raízes. Os testes separados de luta em Normal continuam
válidos. O teste Normal opcional não é condição para reproduzir o
resultado controlado no Pacífico.

Na execução de referência, passaram 51 verificações no Godot 4.7.2
headless. Foram quatro carregamentos do mesmo mundo e 11 marcos
instrumentados; não houve teleporte durante os trechos guiados nem
violação de posse de ator. A instrumentação observou pico de 60 chunks
em simulação nesta amostra; não mede FPS, GPU ou RAM total no Windows.

```sh
XDG_DATA_HOME=$(mktemp -d) XDG_CONFIG_HOME=$(mktemp -d) godot --headless -s tools/check_phase5_journey.gd
```

No teste separado de ciclo de vida, uma saída sincronizada com a
derrota expôs callbacks consultando a instância antiga depois de
retirá-la. Agora os avisos e o ator selecionável pertencem à
instância correta, e a vitória é gravada pela região original.
O ensaio injeta transições para isolar essa corrida de eventos;
não substitui uma partida pelos controles. Passaram 28 verificações
nessa variante (`tools/check_phase5_encounter_lifecycle.gd -- --reentrant-death`),
sem erros do motor.

### Catedrais de Cristal · primeiro passe visual

Salões naturais raros e altos podem receber agulhas facetadas
lilás e azuis. A semente 1557406479, região (-4,3), tem centro em
(-430,22,425), piso seco perto de (-430,9,425) e 27 células de ar
na coluna central. Uma chegada pela galeria leste parte de
(-413,11,424). A seleção não se sobrepõe à Mina, às Raízes nem
às Ferruginosas.

As agulhas ficam no teto natural previsto, acima da folga do
jogador. Minerar o apoio remove a peça sem transferi-la para a
camada de cima. O material é opaco, sem emissão ou luz 3D; a
ambientação não muda inteiros de luz, colisões, geração,
registros de vitória, formato de save ou catálogo de itens.
Não há minério coletável ou recompensa física nessa câmara.

Godot 4.7.2 headless: 15 verificações na cena, 18 de compatibilidade
e persistência, 49 na sonda de teto, 13 no plano e 7 na geometria.
A câmara de referência produziu oito âncoras, cinco malhas opacas
(uma por chunk) e 960 triângulos. Repouso e movimento local não
reconstruíram a malha. A comparação dos inteiros de luz e das
condições de surgimento de mobs em 42 pontos ficou idêntica. Não
mede visual em janela ou FPS.

### Vitral · desafio opcional

Em Sobrevivência com layout 2, uma Catedral apta recebe um pedestal. O
terreno permanece natural. Na referência 1557406479, região (-4,3),
o piso é de 9×9 em Y=10, com pedestal em (-420.5,10,423.5) e guardião
em (-424.5,10,425.5). O acesso pelo leste é caminhável. Duas faixas
ortogonais anunciam a refração; os quadrantes laterais são seguros.
Só é possível ferir o Vitral com a guarda aberta após o ataque.

Sair da arena interrompe o ataque e suspende o chefe; sair da Catedral
descarta a luta. Mexer no piso ou na entrada do patamar invalida o
ponto se a arena deixa de ser segura. Vitória fica na região original
mesmo se o jogador sai da Catedral no mesmo instante da derrota.
O save grava só a vitória por região, sem adicionar item, ID, luz
dinâmica ou alteração no terreno gerado. CBT1 segue padrão.

Godot Standard 4.7.2 headless: 15 verificações de arena, 27 de
persistência, 38 do combate, 12 do ciclo de cena e 18 do modelo e das
faixas. A geometria do aviso
coincidiu com o teste de dano em 2.209 pontos amostrados. O combate
e a transição de dono foram exercitados separadamente. Rode o playtest
`tools/check_vitral_scene.gd` sem `--fixed-fps`, pois o intervalo entre
golpes usa o relógio real. Um teste extra
reabriu e salvou o mesmo mundo na revisão anterior, sem apagar a
vitória ou mudar estados de Brocaço e Dona Brota. O teste de pico PCM
da ovelha reproduziu a mesma falha na revisão-base, não no Vitral.
A bancada leu 571 voxels na chegada (367 da arena e 204 da decoração)
e nenhum em repouso ou em 80 movimentos locais com o pedestal. Sem
alterações nos inteiros de luz em 42 pontos. Os 1.500 ticks controlados
do chefe tiveram p50 de 3 µs e p95 de 3–4 µs de script nas sondas; isso não mede o tempo do
quadro. Ainda faltam verificação gráfica, escuta em janela e medição no i3.

#### Polimento da cruz

Durante 1,24 s de preparação, o contorno da área de risco fica inteiro.
Só os frisos internos se movem para o centro. No impacto, o desenho
troca para barras e um losango; a área não se propaga. O efeito pausa
com o jogo e é descartado ao interromper a luta. A malha tem 10
triângulos em uma superfície (antes 64), sem luz ou colisão nova. O dano
continua 6 antes da armadura; refração de 0,28 s e guarda aberta de 2,65 s.

Validado no Godot 4.7.2 headless: 26 condições de forma e progressão,
incluindo 2.209 posições de área; 14 condições de câmera e
35 verificações de cena pelos controles. O Selo do Prisma e o
manifesto não mudam. A comparação das câmeras foi geométrica;
contraste real em janela, GPU e FPS no i3 ainda não foram avaliados.
Na bancada A/B de CPU, o p50 de disparar o aviso passou de 2 para
4 µs (um ciclo real e 224 sinais de teste). Não houve leituras de
terreno durante os avisos. As leituras ao invalidar o apoio foram
as mesmas da base. A malha menor não prova ganho de FPS.

#### Selo do Prisma

O botão direito no pedestal de uma Catedral vencida entrega o Selo
do Prisma (ID 391, pilha de 1, arte 32×32). Em Sobrevivência há uma
coleta natural por mundo, independente dos selos do Brocaço e da Dona
Brota. A mochila cheia preserva a pendência. Uma vitória anterior
também serve; o pedestal requer chão seguro e seco, mas não depende
de a área inteira do duelo continuar intacta. Nenhum estado de luta
é restaurado ao reabrir o mundo.

Flag e inventário compartilham o mesmo manifesto. O catálogo tem
300 entradas no Criativo e as mesmas 210 receitas. Nenhum novo
bloco, mudança em CBT1 ou entrada automática de CBT2. Não regrave
um save que já recebeu o selo em um executável que desconheça o
ID 391. O troféu ainda não ativa Odran.

No Godot 4.7.2 headless: 28 verificações pelos controles reais e
10 num save com vitória anterior, 21 de concessão/persistência,
14 de posicionamento e 13 de regressão do pedestal da Dona Brota.
Na referência, o pedestal usa (-421,10,423) e, se o apoio for minerado,
o vizinho (-421,10,424); as duas posições são alcançáveis a pé.
A escolha inicial usou 28 leituras de voxel. O teste de catálogo
confirmou os três selos, 300 slots e nenhuma receita nova.

### Lagos do Silêncio · primeira bacia e margem

A água da geração anterior era de superfície; não havia uma bacia
subterrânea garantida. Somente novos mundos de Sobrevivência ou
Criativo, com layout 2 e CBT1/v3, recebem `silent_lakes_layout=1`.
O mesmo valor segue pela fila de geração real. Saves existentes,
Hunger Games e o trial CBT2 não passam a gerar o lago.

O plano é determinístico, evita outras variações e a Mina, e
protege rocha-base e terreno da superfície. Na semente 1557406479,
região (6,-1), o salão é (820,13,-41), a bacia (824,8,-46) e a
margem verificada (823,8,-42). São 62 águas-fonte em Y6 e Y7,
cruzando dois chunks, com fundo firme e acesso seco depois dos
ticks de gravidade. O cascalho natural permanece intacto; a
passagem fica ao lado. Uma proteção sob a superfície só fecha
uma coluna de água se ela não tiver cobertura sólida. Nada
muda no restante do mundo ou em chunks já gravados.

Na margem, juncos e pedras são uma malha opaca estática por
chunk apto. A referência tem 5 pontos, 830 triângulos em uma
malha e 20 leituras de voxel na entrada só para a decoração.
Os 80 movimentos locais e o repouso não consultaram nem
reconstruíram o lote. No mesmo lago, os 42 pontos de luz inteira
e regra de spawn ficaram iguais com e sem decoração.

Godot Standard 4.7.2 headless: 12 verificações do plano, 15 da
água com simulação real e 7 da fila de geração. O controle
que abre uma parede produz fluxo, mas a bacia íntegra não
vaza no carregamento, reativação ou reabertura. Os 158 chunks
legados de referência continuaram byte a byte iguais. A cena
real passou 19 verificações (caminhada na galeria, 2,56 blocos de
nado submerso, saída a pé e reabertura) e mais 9 no mundo antigo.
O passe do lago não mediu FPS nem teve validação em janela. O encontro separado está descrito abaixo.

#### Barão das Comportas · duelo voluntário

O altar só aparece em Sobrevivência, numa bacia intacta com passagens
secas e chunks ativos. Na semente 1557406479, região (6,-1), o
altar preferencial fica em (825.5,8,-41.5) e o Barão na margem
norte em (824.5,8,-49.5). A onda se anuncia em uma faixa e depois avança
entre as duas margens, deixando os lados fora da faixa. O modelo
fecha a comporta para o ataque e abre a guarda na recuperação.

A água e o terreno nunca são modificados pelo duelo. Sair da arena
suspende a luta; sair do Lago a encerra. Se a bacia não estiver
apta, não há altar. Vitória é persistente por região em mundos
que já tinham a opção de gerar Lagos, sem novo formato, item,
receita, migração ou alteração no trial CBT2.

No Godot Standard 4.7.2 headless, 15 verificações da arena,
15 do visual, 28 do combate, 24 de persistência e 8 de ciclo
reentrante. O escudo nativo bloqueia a onda quando está voltado
para a comporta.
A bancada percorreu 1.800 ticks controlados: seis ondas com uma
faixa de 6,60 × 0,96 bloco, dano único e esquiva lateral depois
de lançar. Houve até quatro leituras locais de voxel num tick.
Fora do duelo, no altar ou após a vitória, não há leitura nova
em repouso. Os voxels e 42 pontos de iluminação/regra de spawn
no mesmo Lago ficaram intactos. A bancada não mede FPS, áudio
audível ou leitura do aviso em janela.

##### Polimento visual da onda

Os trilhos permanecem visíveis desde o começo e a água pode aparecer
entre as marcas. As quatro setas se deslocam no sentido da onda
somente dentro da faixa. A crista tem espuma dentada baixa e segue
exatamente os sinais do golpe. Preparação de 1,16 s, velocidade de
4,6 blocos/s, largura/volume e dano bruto de 5 não mudam. O escudo
e o nado lateral continuam funcionando. A pausa congela a animação;
sair cancela o aviso sem reiniciá-lo ou tocar na simulação de fluidos.

As malhas reaproveitadas conservam 24 triângulos no aviso e 6 na
crista. O efeito só usa animação temporária na preparação, sem leitura
do mundo em repouso. Preservadas as 62 fontes, terreno, iluminação e
save. Godot 4.7.2 headless: 33 verificações de cena pelos
controles e 37 verificações geométricas de câmera. Não mede
aparência em janela, GPU ou FPS.

#### Selo da Maré

O pedestal da margem de um Barão vencido entrega uma única unidade
do Selo da Maré (ID 392, pilha unitária, arte 32×32). O mundo não
pode gerar outra coleta natural do mesmo selo. Vitórias já salvas
são reconhecidas; o selo continua pendente se a mochila estiver
cheia. Se a bacia mudar, o pedestal depende só de um apoio seco
e uma aproximação segura, não da arena inteira.

Coleta e inventário são gravados juntos, sem alterar a água ou o
formato v3/CBT1. O catálogo chega a 301 slots no Criativo, sem
nova receita. Não regrave em um executável que não conheça o ID
392. Os quatro selos atuais ainda não ativam Odran. Um mundo
criado antes dos Lagos não pode desafiar o Barão com as regras
atuais, inclusive em chunks ainda inéditos. Um mundo com vitória
do Barão de antes da recompensa pode coletar normalmente.

Godot 4.7.2 headless: 22 verificações de concessão/manifesto,
14 da localização e 16 do item, inclusive os modelos usados
pelas duas câmeras. O ponto preferencial é (825,8,-42); se o apoio
sumir, o pedestal se muda para (823,8,-42). A seleção fez seis
leituras de voxel, só por evento. A cena passou 31 verificações
atravessando, lutando e coletando pelos controles e mais 11 com
uma vitória prévia, preservando 315 voxels da bacia, entre eles
as 62 fontes. Sem inspeção em janela.

### Ferrúm · desafio nas Galerias Ferruginosas

Em Sobrevivência de layout 2, uma Galeria Ferruginosa com piso
plano e saídas secas oferece o altar de Ferrúm. A geração e as
cores da decoração não mudam e o encontro não exige a opção
dos Lagos do Silêncio. Na referência, use a semente 1557406479
e a região (-2,4): altar em (-194.5,9,571.5) e Ferrúm
em (-192.5,9,576.5).

Três placas numeradas mostram a ordem dos impactos antes do
primeiro golpe. A guarda abre só depois do terceiro. Recomenda-se
ficar numa zona sem placa durante a sequência e atacar de perto
na abertura. A luta suspende ao sair da área, descarrega ao sair
da Galeria e não altera terreno ou luz inteira.

O registro regional de vitória usa o manifesto atual, sem novo
formato ou alteração em CBT2. O selo foi acrescentado no incremento abaixo. No Godot 4.7.2 headless:
14 verificações da arena, 19 do visual, 28 do núcleo, 30 de
persistência e 40 pelos controles normais, incluindo a esquiva
e vitória com reabertura. Os 405 voxels amostrados ficaram
intactos. Uma bancada de 1.950 ticks observou seis sequências,
zero consultas entre os impactos e continuidade dos 42 valores
de luz e spawn. Fora da luta não há leituras em repouso.
Sem validação em janela ou medição de FPS neste passe.

#### Polimento dos três impactos

As três placas conservam centros, raios e números. O contorno
duplo marca a próxima; dentes internos aparecem brevemente no
impacto e hachuras distinguem as que já dispararam. Antes do primeiro
golpe, a placa 1 está indicada. A marca só avança em resposta a um
impacto confirmado, sem antecipar o próximo pelo relógio do efeito.
Um pulso sem impacto não recebe hachura.

A preparação continua com 1,10 s, o intervalo de golpes com 0,56 s
e a cauda do último com 0,24 s. O dano bruto continua 5. O efeito
finito acompanha a pausa e é cancelado em retirada, remoção de
apoio ou derrota. Uma malha, uma superfície e nenhum custo de
simulação fora do combate; a gravação do selo não mudou.

Godot 4.7.2 headless: 50 verificações de cena pelos controles
e 19 de geometria da câmera. A animação, ordem, efeitos
de pausa e dados foram conferidos sem medir aparência em janela,
GPU ou quadros no i3.
Na bancada, os 224 ciclos não fizeram leituras de terreno. O lote
mantém 456 triângulos. Na revisão inicial, cada anúncio reordenado refazia a malha. Agora
o aviso conserva um cache local de até três ordens exatas e desenha
uma única malha por vez. Trocar o conjunto absoluto de centros ou o
raio descarta a família anterior. Sair da Galeria ou descartar o
encontro libera o cache; suspender dentro da mesma Galeria o conserva.
Nada disso entra no save.

Em 36 anúncios cíclicos, a base montou 36 malhas; o cache montou
três e reutilizou as outras 33 vezes. Os dados geométricos das três
ordens permaneceram iguais. O teste de cena teve 45 verificações,
incluindo alterar a ordem caminhando e voltar à malha anterior. Isso
conta alocações e uso na CPU, não ganho em FPS ou RAM do processo.
Na mesma bancada, as reentradas de ordem após o aquecimento passaram
de p50/p95 de 521/565 para 4/6 µs no script. O total de canais
compactados das três malhas foi de 53.652 bytes (cerca de 52 KiB),
sem incluir metadados do motor, RAM do processo ou VRAM.

#### Selo da Magnetita

O Selo da Magnetita (ID 393, pilha unitária e arte de 32×32) sai
do pedestal de recompensa de uma Galeria vencida. A concessão
natural é única por mundo, inclusive em mundo pré-Lagos com
vitória salva. Com a mochila cheia, o selo aguarda no pedestal
e continua disponível ao reabrir. O pedestal precisa apenas de
um ponto seco e apoio: não depende da arena inteira continuar intacta.

Inventário e coleta são gravados juntos no manifesto v3/CBT1,
sem mudar os blocos. O catálogo passa a 302 slots do Criativo
e mantém as 210 receitas. Um executável anterior ao ID 393
não deve regravar o save premiado. Os cinco troféus ainda
não ativam Odran.

### Fornalhas da Terra · primeiro passe visual

Salões naturais secos selecionados recebem chaminés escuras
facetadas e crostas em tons de âmbar sobre apoios previstos.
Os enfeites ficam nos flancos, deixando as galerias livres.
Minerar uma base remove a chaminé, sem transferi-la para outra
pedra. Repor a base natural pode restaurar o mesmo sítio.

A seleção exclui a Mina, Grutas das Raízes, Galerias Ferruginosas,
Catedrais de Cristal e Lagos do Silêncio. Não há edição do
terreno, lava, emissão, mudança nos inteiros de luz, colisão,
partícula, chefe ou item novo. O estado é derivado e não
acrescenta nenhum campo ao save.

Semente 1557406479, região (-1,4), centro do salão (-86,19,560),
oito apoios naturais em Y13 e chegada oeste pela galeria em
(-103,16,560). A referência usa três malhas opacas, 136 triângulos
por chaminé (1.088 no total). A entrada lê 32 voxels; em repouso e
em 80 mudanças de célula não há novas consultas ou reconstruções.
Os 42 pontos de luz inteira e regra de spawn ficaram iguais,
assim como os hashes de geometria dos quatro outros temas.

Godot 4.7.2 headless: 13 verificações do plano, 19 da sonda,
7 do visual, 8 da edição/reativação e 18 de entrada a pé, volta
e reabertura. A suíte de save passou 16 verificações; depois
de assentada a simulação normal do mundo, o único byte que
mudou no teste com edição foi o apoio que o jogador quebrou.
Sem medição de FPS ou validação em janela neste passe.

#### Ardelume · confronto voluntário na Fornalha

Em Sobrevivência de layout 2, uma Fornalha com piso seco, espaço
para esquiva e saídas caminháveis recebe o altar de Ardelume.
Na semente 1557406479, região (-1,4), o altar está em
(-95.5,14,558.5) e Ardelume em (-89.5,14,560.5). O ataque anuncia um leque no chão; um arco avança depois pela
mesma área. Saia pelo flanco e ataque quando a guarda abrir.
A luta não cria fogo, lava, luz dinâmica ou alterações de terreno.

Sair da área suspende o encontro e sair da Fornalha o descarrega.
A vitória fica no manifesto v3/CBT1, não depende dos selos ou dos
Lagos do Silêncio, e não recria o altar ao reabrir. Não acrescenta
receita ou migração de save. O selo está no incremento abaixo.

No Godot 4.7.2 headless: 15 verificações da arena, 17 do visual,
33 do combate, 28 de persistência e 32 pelos controles. O ciclo
também passa num mundo anterior aos Lagos. A frente percorre até
5,65 blocos; permanecer no leque causa no máximo um golpe.
Sair pelo flanco evita dano mesmo dentro do alcance radial.
Os 486 voxels da área permaneceram iguais após vencer e reabrir.
Na bancada de 2.220 ticks, a crista consulta no máximo oito
voxels locais por tick e não há leituras em repouso fora da luta.
Os 42 pontos de luz inteira e spawn ficaram iguais. Sem
verificação em janela ou medição de FPS.

##### Polimento do leque e da crista

O contorno inteiro do leque permanece desde o sinal; marcas suaves
no interior distinguem a preparação da crista em avanço. A crista
respeita os limites radiais e de ângulo do golpe. A borda do flanco
continua segura. Aviso de 1,28 s, guarda aberta de 2,70 s e 5 de
dano bruto permanecem. A pausa congela o efeito; saída, invalidação
ou vitória não deixam marcas ou animações pendentes.

O aviso usa 32 triângulos (antes 196); a crista continua com 192.
As duas malhas são reaproveitadas num mesmo nó. A mudança não cria
luz, calor, lava ou partículas; os dados de terreno, dano e save
são os mesmos. O teste em cena passou 39 verificações por Input,
e a sonda de câmera passou 21 verificações geométricas. Ambas
no Godot 4.7.2 headless. Não foram medidos render, GPU ou FPS.

#### Selo da Brasa

O Selo da Brasa (ID 394, pilha unitária e arte de 32×32) pode
ser recolhido no pedestal de uma Fornalha vencida. A concessão
natural é única por mundo, inclusive em saves que já tinham a
vitória e em mundos v3 anteriores aos Lagos. A mochila cheia
conserva o selo pendente e não bloqueia outra vitória. O pedestal
depende de um apoio seco, não da arena inteira.

Inventário e registro são gravados juntos no manifesto v3/CBT1.
A entrada aparece uma vez entre os 303 itens da paleta Criativa,
sem receita nova. Um executável que desconhece o ID 394 não deve
regravar um save que já o recebeu. O ritual que usa os seis registros é descrito abaixo, ainda sem combate.

Godot 4.7.2 headless: 34 verificações da concessão e manifesto,
15 de posição/apoio e 17 do item, incluindo o modelo na mão.
A referência usa o pedestal em (-96,14,558), com alternativa
seca em (-96,14,559). As seis marcas de coleta são independentes.
A seleção fez 14 leituras na ação e nenhuma em repouso,
movimentos locais ou depois da coleta. Os valores de luz inteira,
as 62 fontes de água testadas e os chunks permaneceram intactos.
A coleta pelos controles passou 35 verificações em mundo novo
e 12 em v3 pré-Lagos, sem mudar os 486 voxels amostrados.

### Jardim Petrificado e ritual de Odran

A semente 1557406479, região (0,1), tem centro em (49,21,201),
chegada pela galeria oeste e altar em (42,15,202). A ambientação
é derivada do terreno: árvores/raízes petrificadas sem colisão,
luzes extras ou alteração de voxels. O arco do altar é simbólico.

Em Sobrevivência de layout 2, o altar confere seis coletas
registradas. Vencer sem recolher um selo ou criar uma cópia
no Criativo não preenche a marca. Guardar ou perder o item
físico depois de a coleta ter sido registrada também não impede
o acesso. O botão direito com as seis marcas abre uma vez no
Jardim escolhido e grava a região no manifesto v3/CBT1. Não
consome o inventário, não modifica terreno nem cria um chefe.
Mundos anteriores aos Lagos sem Maré recebem um aviso, não
uma migração.

Na validação do ritual, os registros foram semeados em mundos isolados de
teste; não se validou ainda o percurso completo dos seis chefes
em uma partida. Godot 4.7.2 headless: 67 verificações
de progresso, 21 do piso, 12 do plano, 9 dos visuais e 50 na
cena com 0, 5, 6 ou mundo pré-Lagos. Com seis registros, o
clique reentrante e a reabertura conservaram um único
armamento. Os 294 voxels e os valores de luz amostrados
permaneceram iguais. Falta inspeção em janela.

### Confronto final com Odran

Em Sobrevivência com o ritual ativo no Jardim, o altar a leste
inicia um duelo voluntário. A abertura da coroa fica fixa durante
cada investida. Abaixo de meia vida, alterna nos avisos seguintes.
O escudo rebate de frente e a janela após o ataque permite acertar
Odran. A vitória no mesmo Jardim é registrada no manifesto v3/CBT1
e restaura apenas o pórtico visual sobre o próprio apoio. A passagem
central segue livre. Nada consome os seis selos ou altera terreno,
simulação de luz ou a versão de armazenamento.

Godot 4.7.2 headless: 45 verificações do combate, 19 da arena, 18 dos
visuais e 30 da cena pelas entradas do jogo, com vitória e reabertura.
O ensaio de CPU mediu 30 leituras locais em 2.700 ticks de duelo,
sem consultas de terreno em repouso ou depois da vitória. A cena usa
seis coletas semeadas, não a sequência integral de chefes. Ainda faltam
inspeção em janela e medições de RAM e FPS no i3. Para o percurso
integrado sem registros pré-semeados, veja a seção seguinte.

### Jornada no mesmo save

`tools/check_phase5_full_journey.gd` passou 140 verificações no Godot
4.7.2 headless. Começou em um mundo descartável Sobrevivência/Pacífico,
semente 1557406479, layout 2, manifesto v3/CBT1 e Lagos habilitados ao
criar o mundo. O kit inicial fabricável de QA inclui três espadas de
ferro, escudo, armadura de diamante e 64 bifes. Não inclui selos, chave
ou qualquer registro de vitória.

A sequência começou no patamar de superfície da Mina. Passou por Brocaço,
Dona Brota, Vitral, Barão das Comportas, Ferrúm, Ardelume e Odran, sem
trocar de mundo ou repor equipamento por código. Depois de coletar o
Selo do Sino, usa o atalho aberto da Mina e segue pela galeria natural
até as Grutas das Raízes, sem voltar ao menu ou reposicionar o jogador.
Foram 12 metas a pé do tesouro à entrada pelo atalho e 135 passos
na galeria até o salão das Raízes, cruzando a divisa uma única vez.
Depois da Magnetita de Ferrúm, percorre também os 143 passos e
32 saltos da ligação Ferruginosas → Fornalhas. O streaming segue
ativo. Dona Brota e Ardelume só são invocados nos altares por clique.
Os quatro cortes técnicos restantes encurtam outras ligações entre
regiões, nunca duelos ou coletas. Chave, portão, caminhos locais,
duelos, coleta e rito usam os controles.
Os registros e a mochila são verificados no disco antes dos checkpoints
manuais. Ao fechar e reabrir o mesmo mundo, os sete resultados, os seis
troféus e o pórtico único permanecem. Pacífico é selecionado ao criar
o mundo e preserva todos os sete duelos voluntários, mas não inclui a
pressão de hostis comuns. O ensaio separado no Normal chegou aos seis
selos e ao ritual, mas a rodada contínua não terminou. Na segunda sessão,
uma cópia byte a byte desse save reabriu viva no mesmo ponto. A vitória
de Odran foi obtida pelos controles e o pórtico persistiu após nova
reabertura (23 verificações). Nenhuma vitória ou coleta foi semeada.
A auditoria geométrica separada
validou 36 condições; o controle pré-Lagos permaneceu bloqueado em 5/6
sem migrar o save. Não se mediu a rota inteira entre regiões, GPU, som
em janela, custo no i3 ou outras sementes.

Para reproduzir, execute no checkout do projeto, com `godot` apontando
para o Godot Standard 4.7.2. Não use `--fixed-fps`: as janelas dos
ataques leem o relógio monotônico.

```sh
qa=$(mktemp -d /tmp/cuboterra-qa.XXXXXX)
export XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME"
godot --headless --path . --editor --import
godot --headless --path . --script tools/check_phase5_full_journey.gd -- --pacifico
godot --headless --path . --script tools/check_chain_waypoint_geometry.gd
```

### Jardins de Lumélia

A semente 1557406479, região (−4, 2), tem um salão natural seco
com centro em (−467, 14, 319), piso de caminhada em Y9 e acesso
pela galeria oeste. A ambientação usa 1/32 de bloco como grade:
cogumelos cor de damasco, pétalas marfim e rosa e folhas
recortadas turquesa. São pigmentos foscos, não fontes de luz.

Lumélia tem prioridade abaixo dos seis temas anteriores e nunca
ocupa uma Mina. Os pontos ficam sobre a rocha original e só reaparecem
no mesmo apoio: sem procurar outro sítio depois de mineração ou água.
O controlador usa eventos de células e chunks ativos, não um timer
ou uma varredura de fundo. Os dados não entram no manifesto e o
trial CBT2 permanece sem Lumélia.

No salão de referência: 7 marcas, 3 lotes (um por chunk ativo) e 1136 triângulos.
Os controles do jogo passaram 24 verificações no Godot 4.7.2 headless.
No ensaio, a entrada leu 28 voxels e não houve consultas de terreno
com o jogador parado ou circulando dentro do salão.
As sondagens separadas conferiram a mesma geração e os mesmos arquivos
de terreno na reabertura. Aparência em janela, FPS e RAM no i3 não medidos.

### Regressão consolidada após os polimentos

Na revisão 80509f3, o Godot 4.7.2 headless repetiu a jornada
em um único mundo sobre a semente 1557406479, Sobrevivência/Pacífico
e v3/CBT1: 132 verificações, sete vitórias e seis troféus obtidos
pelo jogo. As seis transferências técnicas encurtaram apenas as
ligações entre regiões. A cena final voltou com o pórtico restaurado
e sem reinvocar Odran. A rodada no Normal obteve seis troféus e armou o rito, mas o controle positivo do último duelo perdeu a posição quando houve interferência de um zumbi. O teste encerrou vivo, sem confirmar a vitória nem a reabertura nesse modo.

A matriz de armazenamento passou 226 verificações: mundos normais
mantêm CBT1, e a conversão de um chunk editado é restrita ao trial
CBT2. Chunk vizinho não editado conserva os bytes CBT1. A bancada
testou reabertura mista, falha e restauração por uma cópia íntegra,
não uma migração automática. O controle pré-Lagos mostrou 5/6 no
altar sem fingir Maré ou destravar o rito. As cinco coletas desse
controle foram montadas em fixture descartável.

A matriz de avisos e cores confirma a forma prevista e as transições
no motor; ainda falta verificar leitura em janela, áudio audível e
quadros/RAM no i3. A passada manual está em CHECKLIST_DE_BUILD.md.
A correção de uma variável duplicada na fixture da Dona Brota não
muda o executável.

### Duelo final no Normal a partir do rito

Em uma segunda sessão, foi reaberta uma cópia íntegra do
checkpoint Normal de seis conquistas e rito da rodada acima.
A cópia não recebeu itens, atalhos nem mudanças de dificuldade;
a entrada, o clique no altar, a luta e os movimentos de defesa
ocorreram pelos controles do jogo. O duelo, o pórtico e a
reabertura passaram 12 verificações. Houve quatro avisos e 11
golpes no chefe, sem mortes, voo ou teleporte. Os hostis permaneceram
habilitados; a origem do dano recebido não foi identificada. A auditoria
de disco comparou os 74 chunks preexistentes byte a byte: o jogo não os
reescreveu e gerou quatro novos chunks CBT1 no percurso.
O mundo manteve os seis selos e v3/CBT1. Isto complementa a
rodada anterior; não é uma campanha Normal contínua do início ao fim.
A prova controlada da área de dano da coroa permanece nos
testes do Pacífico.

Para repetir, copie o mundo Normal da semente 1557406479 para um
perfil XDG descartável. O checkpoint deve ter os seis registros,
rito concluído e o jogador parado no patamar do altar do rito,
antes de invocar Odran. Passe o nome da pasta do mundo e o SHA-256
do `world.json` da cópia:
`godot --headless --script res://tools/check_odran_normal_checkpoint.gd -- "<mundo>" "<sha256>"`.
Não rode no perfil original: a vitória altera a cópia.

### Travessia natural das Ferruginosas às Fornalhas

Ensaio isolado em Sobrevivência/Pacífico, v3/CBT1, semente
1557406479: 10 checagens da sessão com controles. Parte da
posição de retorno do Selo da Magnetita e segue 143 passos até o
altar de Ardelume, com 32 subidas de um bloco. O ponto inicial faz
parte da preparação do save descartável; depois dele, toda a
travessia usa movimento e salto, com streaming normal, sem
teleporte, voo, mineração ou abertura artificial. Nenhum selo ou
vitória foi fornecido ao teste. Nenhum chefe estava ativo durante
a caminhada: o altar e a arena de Ferrúm foram descarregados
antes de aparecer o altar de Ardelume, que só invoca ao clique direito.

Uma cópia do checkpoint reabriu na mesma posição e com o altar
opcional, sem criar selos, progresso ou chefe. Os 20 chunks CBT1, o
manifesto, seu backup e as entidades ficaram byte a byte iguais
(oito verificações).

Este trecho reaproveita a geração existente e não cria corredor,
marcadores, auto-salto, gravação automática ou migração. A prova
é usada como regressão independente. A campanha de sete chefes
também percorre o trecho pelos controles, saindo do ponto real de
retorno após a coleta da Magnetita. Os quatro cortes atuais da
campanha e a passada em janela seguem separados.

`tools/check_ferrum_furnaces_route.gd` verifica geometria offline.
`tools/check_phase5_ferrum_furnaces.gd` usa a cena e os controles.
Rode ambos com o Godot 4.7.2 headless em perfis XDG separados e
descartáveis.

## Proteção dos arquivos

A escrita continua em CBT1. check_chunk_guard cobre 26 casos. Uma carga
inválida produz um terreno provisório sem edição ou simulação do chunk e
um aviso no HUD. O destino é revalidado antes da substituição. O custo da
leitura adicional de um chunk modificado ainda exige medição em HD. Se a
gravação falhar, o chunk permanece em memória para nova tentativa. Fechar o
jogo com erro de disco ainda pode perder alterações pendentes. Não há
recuperação automática de arquivos corrompidos.

check_block_ids passou 2.587 verificações. check_chunk_migration passou 24
casos do codec experimental CBT2, incluindo paleta, u16, integridade e IDs.
Não há migração automática nem uso de blocos acima de 255 no jogo.

## Integração experimental do CBT2

O padrão continua CBT1: mundos normais são criados com metadados v3 e
não são convertidos. Somente a API de testes cria um trial em namespace
isolado, fora da lista normal, com primário e backup v4. Ela não aceita
um mundo existente como destino. O cabeçalho de experimento precisa
declarar CBT2 e a flag de trial; uma versão anterior não abre esses
metadados nem pelo backup.

No trial, o carregador lê CBT1 e CBT2, sem converter no carregamento.
Na gravação normal do trial, um chunk novo ou modificado é escrito
em CBT2. Um formato desconhecido, checksum inválido, chunk truncado ou
ID que não cabe na grade de bytes impede a edição e a regravação.
O codec genérico já representa IDs mais largos, mas o jogo não os
ativa: a grade, as tabelas e os geradores ainda trabalham com bytes.

Testes descartáveis cobrem mundo misto, reabertura por controle normal,
equivalência de malha perto e distante, guarda de arquivos inválidos
e restauração byte a byte de uma cópia com conversão parcial. Essa
restauração foi feita por uma fixture separada, não por uma migração
automática do jogo. A falha de escrita é injetada; isto não valida
queda de energia ou substituição de arquivo no Windows.

No Godot 4.7.2 headless: 70 verificações de armazenamento, 51 de
metadados, 48 de jogo integrado, 31 de malha, 27 de rollback e 23
de worker. O leitor real do commit anterior recusa a metadata trial.

O benchmark `tools/bench_cbt2.gd` usa 192 chunks de jogo, incluindo
mina e edições esparsas. Nas amostras, CBT2 ocupou 229.353 bytes contra
217.047 em CBT1 (+5,67%). O caminho nativo da grade de bytes produz o
mesmo arquivo CBT2 que o codec genérico, evitando criar a grade int32
temporária de 131.072 bytes. Na mina, o encode isolado em Linux caiu
de cerca de 2,0 ms no codec genérico para 1,2 ms no caminho de bytes;
CBT1 ficou perto de 0,23 ms. O decode CBT2 de bytes permaneceu em cerca
de 1,05 ms contra 0,06 ms no CBT1. Isso não mede I/O em HD, RAM do
processo nem FPS; não há justificativa de desempenho para mudar o
padrão com essas amostras.

## Montagem da mina

MineBuilder ocupa regiões selecionadas por semente. Usa apenas blocos
existentes, com escada de acesso, salas de madeira e pedra, luminárias,
corredores de três blocos e arena. O terreno raso pode truncar a estrutura.
check_mine verificou as três entradas do README, a passagem, o espaço da
arena e a ordem de geração. A validação inicial foi geométrica, sem controle humano.

## Rodada integrada em e121439

No Linux com Godot Standard 4.7.2 headless, as 26 suítes check_*.gd
saíram com código 0. Cada processo usou uma pasta XDG_DATA_HOME temporária,
com três processos no máximo. As 19 suítes da base foram repetidas junto
com block_ids, cave_connections, caves, chunk_guard, chunk_migration,
dungeons e mine. A suíte lake passou nas seis verificações após sincronizar
a versão. phase2 passou nas 79 verificações. O Criativo manteve os 297
slots e 210 receitas estáticas. A suíte phase3 avisou sobre dois objetos
pendentes no encerramento. O lint conferiu 70 scripts de produção, zero
erros e os seis avisos anteriores. Os nove testes de algoritmos passaram.

### Geração e indexação em CPU

Uma execução isolada de tools/bench_underground.gd no ambiente Linux.
64 chunks por semente e versão, alternando a ordem em torno de uma mina.
A tabela registra microssegundos por chunk em série. Exclui leitura de
disco, malhas e renderização. Não permite inferir tempo de quadro ou uma
diferença estável de desempenho.

| Semente | Mediana anterior | Mediana nova | p95 anterior | p95 novo |
|---|---:|---:|---:|---:|
| 1557406479 | 8385 | 8518 | 9154 | 9153 |
| 121126 | 9260 | 9465 | 11275 | 11383 |
| 1 | 9107 | 8903 | 11447 | 11030 |

A malha já usa seções de 16³ e o modo de superfície distante. Medir a
visibilidade de seções próximas antes de descartar mais geometria. Validar
edição, câmera externa, teletransporte e fronteiras em tela. Não houve
mudança na distância do horizonte ou nos limites de simulação.
