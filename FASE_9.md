# Fase 9 · Idiomas · 0.1.3.9

`/publish` conclui a cobertura nominal dos 90 comandos de referência Java 1.21.11. O Cuboterra compartilha uma cópia isolada do terreno salvo; os sistemas de progressão e a sintaxe completa não são equivalentes ao Minecraft.

Base: `3b8f0d334c4d00f4abc945792fd2c33f54ada96f` (fase 8), Godot Standard 4.8,
renderer Compatibility. A fase começa pelos menus de entrada e configuração.

## Primeiro incremento

- Inglês em perfis novos ou antigos sem preferência. Em **Settings → Interface
  → Language**, escolha English, Español, Português (Brasil) ou 简体中文.
- Menu inicial, criação, lista e detalhes de mundos, configurações e pausa
  principal alternam sem reiniciar. A preferência é local; não é sincronizada
  via LAN e não muda IDs, atalhos, nomes de mundos nem dados do save.
- Textos ausentes no catálogo mantêm o português original. Inventário, itens,
  receitas, HUD, quests, chat, diálogos de LAN e editor de personagem ainda
  precisam de um passe próprio.
- O catálogo UTF-8 fica em `assets/i18n/front_end.tsv`. Traduza a frase antes da
  interpolação, preserve os parâmetros e não traduza nomes escritos pelo
  jogador, IDs ou comandos. Há uma variante integrada de Noto Sans CJK SC com
  os caracteres do catálogo atual; amplie-a quando o catálogo ganhar glifos.
  Texto livre continua recorrendo às fontes instaladas para glifos não inclusos.
  A fonte original é do [projeto Noto CJK](https://github.com/notofonts/noto-cjk);
  o subconjunto renomeado é distribuído com a licença OFL 1.1 ao lado.

## Comandos e mecânicas solo

[COMANDOS.md](COMANDOS.md) inclui sintaxe, exemplos e limites. A [matriz Java](COMPATIBILIDADE_COMANDOS.md) separa os 78 nomes testados em algum recorte dos comandos ainda ausentes. Alterações que persistem seguem o salvamento normal dos mundos. O guia e o retrato do mundo em `/dialog` não pausam a partida. `/version` lê o projeto e o runtime; `/tick query` lê os monitores do motor. `/execute store` aceita apenas consultas tipadas de placar, hora e XP. Tab completa comandos autorizados no solo e na LAN. Dano de queda e retorno automático podem ser configurados por mundo solo. `/save-off` pausa só checkpoints periódicos; `/datapack` controla as rotinas nativas; `/time query` lê a data e o tempo de jogo. `/debug` mede etapas do terreno, `/forceload` retém até quatro chunks já carregados sem simulação à distância, e `/test` executa sondas isoladas pelo chat. `/locate biome` procura amostras reais e `/team` personaliza a identidade local. O anfitrião LAN pode listar e desconectar visitantes, sem expor IPs ou liberar comandos de mundo na LAN. `/stop` fecha a sala depois de salvar; banimento e perdão são por perfil do mundo. `/fillbiome` altera a cor e a leitura das colunas carregadas sem reescrever voxels. A sessão LAN aceita mensagem privada via anfitrião e limite de inatividade opcional. `/execute` consulta também bloco, bioma, área ativa, cronômetro e retorno da rotina.

## Borda do mundo

`/worldborder get/set/add/center` define um limite horizontal persistente
para o jogador sem montaria no solo comum. Mundos antigos não ganham borda
automaticamente. O limite não teleporta o jogador: se ficar do lado de fora
após encolher ou mover a borda, ele ainda pode voltar. Não afeta teleporte,
montarias, criaturas e edição de terreno. Sem parede visual, dano ou transições.

## Validação

- `/defaultgamemode`: 19/19 no Godot 4.8, incluindo criação real pela tela de mundos salvos, semente assinada, cancelamento e bytes intactos do mundo de origem.

- `/return`: 29/29 em janela Linux no Godot 4.8; valida retorno assinado, zero, falha, consultas tipadas, funções aninhadas, orçamento de passos e agendamento.

- `/function`: 10/10 em janela Linux; aciona relógio, clima, HUD e consultas reais via chat.
- `/schedule`: 16/16 em janela Linux; usa uma fila limitada e preserva a contagem ao pausar ou reabrir.

- `/spectate`: 12/12 em janela Linux na Godot 4.8; acompanha fauna real,
  sem mover o jogador ou assumir controle do alvo.
- `/advancement`: 14/14 em janela Linux; chat, coleta, fabricação,
  tela de estatísticas e reabertura do mundo.
- `/recipe`: 20/20; guia real contém receitas marcadas mesmo sem ingredientes,
  sem mudar o crafting manual nem liberar a Pedra Filosofal.

- Espectador por comando: 15/15 em janela Linux na Godot 4.8; preserva o modo e os dados do save original,
  retoma no ponto de entrada e não fica ativo após reabrir.
- `/data`: 12/12; leitura pelo chat sem alterações de vida, XP ou inventário.
- `/place`: 17/17; forma nativa, ocupação, interrupção e persistência.

- `/spreadplayers`: fluxo real do chat, incluindo superfície seca, água,
  ocupação por criatura, borda do mundo e área descarregada.
- `/stopwatch`: tempo de jogo real, pausa, remoção e reabertura do save.
- `/loot`: lote indivisível na mochila e 18 comparações de geração
  dos baús existentes com a sequência original de sorteio.

- `/attribute`: 12/12 na Godot 4.8 em janela Linux e sem renderização.
  Mede deslocamento a pé, confirma que o voo fica igual e testa reabertura.
- `/ride`: 14/14 em janela Linux, com cavalo, barco e carrinho, rejeição
  de alvo obstruído, assento inválido ou segunda montaria, recusa de saída
  bloqueada e reabertura com sela, alforje e mochila preservados.
- `/tellraw`: 30/30 em Godot 4.8 sem renderização, com envio pelo chat,
  texto literal no histórico e HUD, Unicode, execução condicional e
  rejeição de componentes ricos e modos incompatíveis.

- Borda na Godot 4.8 (janela Linux com renderer Compatibility): deslocamento
  a pé em X e Z, voo, retorno após reduzir/mover a borda e reabertura do
  mundo descartável. Regressões de natação, montarias e chat passaram.

- `tools/check_localization.gd`: 23 verificações com a cena principal e a
  pausa reais, incluindo os quatro idiomas, interpolação, nomes literais,
  fallback e 311 glifos chineses do catálogo. Segunda execução com
  `-- reopen`: 2 verificações sobre a escolha persistida, tecla e limite de FPS.
  Para rodar, use um perfil descartável em `XDG_DATA_HOME` sob /tmp.
- Export-pack do preset Windows incluiu o catálogo, a licença e a fonte.
  O PCK abriu em Godot 4.8 headless; não houve teste gráfico no Windows.
  Houve um aviso no encerramento headless sobre dois objetos de áudio WAV;
  não é uma verificação de reprodução audível.
- Auditoria dos fontes: 339 itens criativos e 228 receitas, sem falhas.
- Pendente: conferir cortes, glifos e encadeamento de telas em janela no
  Windows em 1280×720 e nas escalas de UI permitidas; passar pelas telas de
  idioma incompletas antes de considerar a fase fechada.

## Espectador e seleção pela mira

- Solo: **Jogar → Criar mundo → Modo de jogo → Espectador**. Voo sem colisão
  com o cenário e sem interação: WASD move, Espaço sobe, Agachar (Shift padrão)
  desce e Correr (Ctrl padrão) acelera. O modo e a posição sobrevivem à
  reabertura. Não converte mundos existentes nem altera a eliminação em Hunger
  Games. Não carrega duelos de chefes.
- Pressione o botão do meio apontando para um bloco. No Criativo, um item ausente
  pode ser criado; uma mochila lotada não tem pilhas sobrescritas. Na
  Sobrevivência, só seleciona ou traz uma pilha já existente. Girar a roda
  continua trocando de slot no mundo e rolando as listas no inventário.
- Para ampliar o catálogo chinês, gere a fonte com
  `python tools/subset_ui_font.py /caminho/NotoSansCJK-Regular.ttc`.
- Godot 4.8 headless: 17/17 em clique do meio, 17/17 em Espectador,
  11/11 no inventário e 23/23 no catálogo. Ainda sem Windows em janela.

## Cavalo e degraus

O cavalo selado vadeia apoiado no fundo em água rasa e desmonta o jogador
ao entrar em água funda. Na margem rasa, sobe para o chão sem pular. A
montaria não pode ser retomada em água funda. Valores inválidos de velocidade
e salto vindos de um save são ajustados aos limites da espécie.

A pé, o jogador no chão passa da laje para o bloco inteiro adjacente quando
o desnível é de meio bloco, mesmo com pulo automático desligado. Montado,
o cavalo tenta primeiro o meio degrau e depois um bloco, somente com piso
e área livre para o cavaleiro. Não modifica o movimento dos outros mobs.

Godot 4.8 headless: ver `tools/check_horse_water.gd` e
`tools/check_slab_step.gd`. Resultados: montaria 20/20 e laje 5/5. Os cenários incluem sela por clique, W no solo,
margem, água funda, laje, parede alta e teto baixo. Falta validar em janela
no Windows.

## Armaduras vestidas

As sete famílias têm texturas próprias de 32 px por face, usando a malha
do avatar com peitorais texturizados, ombreiras, elmos, perneiras e botas.
Deborita mantém contraste roxo escuro e as duas tulameenitas são distinguíveis.
Os recursos são reaproveitados ao trocar de item; ícones, balanceamento e
dados de mundo não mudam.

Godot 4.8 headless: 44 verificações de malha, textura, cobertura e sincronia
da mochila, e 52 de alquimia e persistência. Revisar iluminação em janela
no Windows. A comparação externa em Blender usa os modelos reais, mas
não é uma captura da luz do jogo.

## Irrigação e cavalos selados

O trigo das vilas só rebrota durante o trabalho do agricultor com água a até
quatro blocos na horizontal, no nível do solo ou no nível do trigo. Se
faltar água, o plantio permanece pendente e retoma ao ser irrigado. Fazendas
de mundos novos têm fontes contidas. Terreno de mundos antigos não muda
sozinho: irrigue a fazenda para voltar a crescer. Não há plantio de sementes
separado nesta rodada.

Cavalos selados desmontados andam sozinhos enquanto o terreno está ativo.
Ao sair da área simulada, a ficha do animal é guardada; ao voltar, a montaria
é reposta uma vez com a sela, o inventário e os atributos. Não há IA rodando
fora da área ativa.

Godot 4.8: irrigação 20/20, cavalo selado 14/14. O roteiro antigo de comércio
e ferreiros teve as mesmas 10 falhas antes e depois; a safra no roteiro passou.
Janela Windows ainda não verificada.

## Carrinho, rampas e energia

- Trilhos alinhados sobre pisos com um bloco de desnível montam uma rampa
  reta automaticamente. Curvas no plano continuam funcionando; sem T ou curva
  na rampa. O carrinho para se o cavaleiro não couber sob o teto.
- Clique direito olhando para o carrinho embarca mesmo segurando trilho ou
  carrinho na mão. W avança, S recua, Agachar desmonta. Ao embarcar, a
  direção escolhe uma saída disponível, sem auto-inverter no fim do percurso.
- O [trilho energizado](TRILHO_ENERGIZADO.md) funciona manualmente sem
  carga. Com Condutor vizinho ligado à bateria, a partida acionada ou a
  chegada nessa peça debita duas unidades para dar impulso.
- Godot 4.8: rampa e direção 22/22; energizado 14/14; trilho plano/curvo e
  transporte 19/19. Os dados ferroviários v1 são lidos sem migração de mundos.
  Não regrave os novos trilhos em versões antigas.

## Repouso na cama

O travesseiro da malha vira a referência de orientação e apoio do jogador e
do morador deitados. A câmera do repouso evita o teto e volta à posição
anterior quando o personagem se levanta. IDs, cabeceiras e pés persistidos
não mudam. A prova `check_bed_pose.gd` passou de 13/33 para 33/33 no
Godot 4.8, com quatro orientações, clique nas duas metades e verificação do
contato de costas e cabeça. Sem confirmação gráfica no Windows.

## Fiação de sinal e dispensador

1. Ponha a **Alavanca industrial** no piso com clique direito. Use o mesmo
   botão na alavanca para ligar/desligar. O braço no topo indica o estado.
2. Ponha **Cabos de sinal** lado a lado. Eles desenham reta, canto ou subida
   de um bloco onde houver apoio e folga. A alavanca alimenta os quatro
   lados. Repetidores mantêm entrada atrás e saída pela frente.
3. Leve o sinal até a traseira do **Dispensador**, com a boca voltada para
   onde deve agir. Alimente-o com a rede de energia e uma bateria com carga.
   O cabo azul leva sinal; o Condutor de cobre leva energia.
4. Clique direito no dispenser para abrir os nove espaços e a mochila.
   Agache e clique para abrir a configuração. A subida do sinal gasta
   uma unidade quando a ação é bem-sucedida: lança uma flecha no jogo,
   coloca/recolhe água com balde ou ejeta um item comum. Sinal mantido alto
   não repete, nem a reabertura de um save repete o pulso antigo.

O novo estoque posicional é gravado no mundo e traz as pilhas antigas.
O sinal é binário, sem atenuação de 15 níveis nem condução através de
blocos sólidos. Não é uma cópia integral da Redstone ou do dispenser
do Minecraft. Use uma cópia do save para abrir em versões anteriores.

Godot 4.8: lógica de sinal 72/72, circuito no piso 16/16, visual 20/20,
dispenser 19/19, portas 2×2 34/34 e 3×3 38/38. Sem teste gráfico Windows.

## Quadros de parede · Coleção Cuboterra

A coleção tem 22 artes originais, com motivos de biomas, animais, vilas e
minerais. Os dois murais de deborita usam textura de 32 × 24 pixels (largura ×
altura) para ocupar uma parede de 8 × 6 blocos, sem suavização.

- No solo, agache e clique com o botão direito segurando um quadro para escolher
  uma arte que caiba. Mire no canto inferior esquerdo da área, sem vidro,
  saliências ou outros quadros. O clique normal ainda pendura a tela em branco
  para usar com o pincel. Não há itens ou receitas duplicados.
- Casas com uma face interna livre recebem quadros pequenos pela seed, sem alterar
  os blocos da construção. Os maiores podem ser instalados pelo jogador, inclusive
  na divisa entre chunks. A saída da área solta os nós decorativos; a remoção
  pelo jogador permanece salva.
- As telas pintadas antigas conservam o conteúdo. A coleção usa chaves estáveis
  para gravar os desenhos; não muda o formato do mundo ou os IDs dos itens.
- Validação: `tools/check_painting_catalog.gd` e `tools/check_painting_scene.gd`
  usam Godot 4.8. O aspecto em uma janela Windows e a sincronização LAN não foram
  verificados; a seleção e a decoração nova são para solo.

### Segunda coleção de quadros

Mais 30 obras, reunidas em Biomas, Vida nas Vilas e Exploração; 52 no total.
Os novos desenhos vão de 40×40 a 128×96 pixels e mantêm bordas nítidas.
Alguns pequenos aparecem em um ponto novo das casas, sem trocar os antigos.
Catálogo, chaves de save e opacidade dos quadros originais foram preservados.
A textura é aberta só quando uma obra é usada ou visualizada no seletor.
Os três atlas novos foram gerados para o Cuboterra e separados e ajustados
ao formato final pelo gerador `tools/gen_painting_expansion.py`.


## Segundo passe: idioma dentro do jogo e chat

O catálogo passou a incluir F3, inventário, nomes de itens e blocos,
equipamentos, ferraria, comércio, estações, diálogos, chefes, pinturas e
retornos de ações do mundo. Inglês é o padrão para novos perfis; perfis
existentes preservam a língua selecionada. A fonte CJK empacotada acompanha
o catálogo. O chat inclui sintaxe Java em um subconjunto documentado,
sem mudar privilégios da LAN. Veja [COMANDOS.md](COMANDOS.md).
