CUBOTERRA — jogo de sobrevivência e construção em um mundo voxel infinito (Godot 4)
====================================================================================

ESTADO DESTA VERSÃO
- Projeto Godot com configuração de exportação para Windows de 64 bits.
- Testes automatizados no Godot 4.7.2 verificaram o carregamento, as malhas, o clima, a água, o inventário, os controles e a navegação dos zumbis.
- A aparência em uma janela gráfica no Windows ainda precisa ser conferida. Este pacote contém o projeto-fonte.

COMO GERAR O EXECUTÁVEL (Windows 64 bits)
1. Instale a Godot 4.3 ou mais nova (versão "Standard", não a .NET): https://godotengine.org
2. Na Godot: Editor > Gerenciar Templates de Exportação > baixar e instalar (mesma versão do editor).
3. Opção A (um clique): dê um duplo clique em build_windows.bat — ele pergunta o caminho do godot.exe
   (ou use: build_windows.bat "C:\caminho\Godot_v4.x-stable_win64.exe").
   Opção B (editor): abra project.godot, vá em Projeto > Exportar > "Windows Desktop" > Exportar Projeto
   (deixe "Exportar com depuração" desmarcado) e salve em FINAL_GAME\Cuboterra.exe.
4. O resultado fica em FINAL_GAME\Cuboterra.exe (o .pck vem embutido no executável).
   Se a Godot reclamar de recursos não importados na primeira vez, rode o passo 3 duas vezes.

COMO JOGAR
- Abra Cuboterra.exe. Não é preciso ter a Godot instalada.
- Menu: Jogar (último mundo), Criar mundo, Mundos salvos, Configurações, Sair.
- Os mundos são salvos em %APPDATA%\Cuboterra\worlds\ (um diretório por mundo). O jogo funciona 100% offline.

CONTROLES (padrão; as teclas podem ser alteradas em Configurações > Controles)
W A S D andar · Espaço pular (duplo toque no criativo: voar) · Ctrl ativa a corrida até parar · Shift agachar / descer no voo
Botão esquerdo quebrar/atacar (segure) · Botão direito colocar/usar/comer (segure) · E interagir (bancada,
fornalha, baú) ou abrir o inventário · Tab inventário · Q soltar item (Ctrl+Q a pilha toda)
1–9 ou roda do mouse hotbar · Esc pausa · F3 informações de depuração · F5 ou V alterna a câmera
T ou / abre o chat local. Use /ajuda para listar os comandos.

O QUE O JOGO TEM
Mundo gerado por seed (mesma seed = mesmo terreno), 8 biomas, rios, lagos, praias, cavernas, minérios, árvores,
flores e arbustos; blocos destrutíveis/posicionáveis; inventário (hotbar + 27 espaços, arrastar, dividir
pilhas, soltar); ferramentas com durabilidade; fabricação (mão e bancada); fornalha; baú; modos Sobrevivência
(vida, fome, queda, afogamento, morte e reaparecimento) e Criativo (voo, blocos infinitos, quebra instantânea);
ciclo dia/noite, tochas, inimigo noturno; salvamento automático e ao sair; configurações persistentes.
Ovelhas, vacas, bois e cavalos aparecem pelo mundo. O bosque de fungos tem micélio e cogumelos comuns e gigantes.
Diamante, cobre, deborita e platina têm veios subterrâneos. A geração dos novos recursos acontece em terreno recém-gerado.
Os passos, o salto, a mineração e o uso de itens animam o personagem. O item selecionado aparece em primeira
e terceira pessoa. Ferramentas têm modelos 3D presos à mão. A barra rápida tem nove espaços. As texturas originais usam tiles de 32 × 32 pixels.
Chuva leve, chuva forte, tempestades e neve alternam durante a partida. F3 mostra o clima atual.
O salto normal alcança 1,5 bloco em 0,8 s de subida e leva 0,4 s para aterrissar no mesmo nível.
A corrida acelera até 5,00 blocos/s e continua depois de soltar Ctrl, até o jogador parar. O salto com
corrida pode carregar até 5,30 blocos/s. Durante a descida, o impulso horizontal adquirido é mantido.
Zumbis reagem ao jogador por visão ou proximidade, investigam a última posição percebida, contornam obstáculos e saltam degraus.

LIMITAÇÕES CONHECIDAS (registradas honestamente)
- A água se espalha até 7 blocos a partir de uma fonte. A altura diminui a cada passo lateral,
  e a corrente move jogadores, criaturas e itens. A paleta criativa inclui fontes.
- A neve se acumula em até quatro camadas em superfícies expostas dos biomas frios. A mira, a caixa de
  seleção e a colisão acompanham a altura real de cada camada.
- Mato alto de dois blocos aparece em terreno novo com vegetação. Retirar uma metade ou seu apoio
  remove as duas.
- Areia e cascalho caem célula a célula quando perdem o apoio. As atualizações têm um orçamento por passo.
- A Distância ativa define os chunks com colisão, entidades, mineração, água, queda de blocos e fornalhas.
- Além da área ativa, o terreno é visual e texturizado, em degraus. Regiões distantes usam malhas agrupadas,
  retornam ao cache em RAM ao sair da vista e têm alcance maior em altitudes mais altas. A faixa visual próxima
  usa amostras de 4 blocos, materiais separados nas encostas e copas simplificadas. As alterações locais
  de um mundo salvo aparecem quando seus chunks entram na área ativa.
- Os trabalhos de geração e montagem, a fila de upload por seção e as regiões do horizonte usam prioridades
  de 1 a 6. Os chunks imediatamente vizinhos têm nível 6. A posição mundial do jogador nos últimos 60 s
  favorece a direção da viagem e, nas seções verticais, a subida ou a descida. F3 mostra o deslocamento X/Y/Z.
- Cache visual em RAM define o orçamento para retenção de malhas que saíram da vista (192 MB por padrão).
  O jogo reduz esse cache descartável quando a memória rastreada pelo Godot passa de 440 MiB. F3 mostra as regiões
  distantes exibidas e a memória dos arrays de geometria mantidos pelo cache.
- Cada fornalha guarda seus próprios slots de entrada, combustível e saída. A fundição demora 10 segundos por item e avança enquanto o chunk estiver carregado.
- Em Configurações > Vídeo, Ritmo de carregamento ajusta o orçamento de trabalhadores e o número de superfícies enviadas por quadro. A distância continua em seu controle separado.
- O inventário usa uma grade 2 × 2 e a bancada usa uma grade 3 × 3.
- Colisão do jogador por varredura AABB contra os voxels (CharacterBody3D sem formas de colisão da física).
- Chunks de 16x16 com altura 128, malhados em seções de 16x16x16.

FABRICAÇÃO
Coloque ingredientes nos espaços da grade e retire o resultado. O botão direito coloca uma unidade por vez.
Tronco = tábuas. Duas tábuas em coluna = gravetos. Quatro tábuas em quadrado = bancada.
Carvão acima de um graveto = tochas. Oito pedras ao redor do centro vazio = fornalha; oito tábuas = baú.
Picareta: três materiais no topo, dois gravetos no centro abaixo.
Machado: duas peças no topo, uma material e um graveto abaixo, outro graveto na mesma coluna de baixo.
Pá: um material acima de dois gravetos. Espada: dois materiais acima de um graveto.
Bloco de madeira: três tábuas em uma fileira e outra sob uma das pontas, na bancada.

FERRAMENTAS DE VERIFICAÇÃO E GERAÇÃO
- tools/gen_assets.py gera as texturas (atlas), ícones e sons 100% originais (nenhum recurso de terceiros).
- tools/gen_geometry.py valida sentido horário das faces e UVs sem espelhamento; tools/selftest_algorithms.py testa
  em Python as mesmas fórmulas do mesher (índices, culling de faces, AO) e da colisão AABB: todos passam.
- tools/lint_gd.py faz uma análise estática complementar.

ESTRUTURA
project.godot · export_presets.cfg · scenes/ · scripts/{core,voxel,player,systems,audio,ui}/ · assets/ ·
tools/ (geradores e verificadores) · FINAL_GAME/ (saída da exportação) · build_windows.bat / build_windows.sh


EXPANSÃO DE JOGABILIDADE

K alterna entre a mão direita e a esquerda. A mão preferida pode ser escolhida em
Configurações > Interface. As peças de armadura têm espaços próprios no inventário.
A queda livre acelera com arrasto vertical. O pulo atinge aproximadamente 1,25 bloco em 0,30 segundo.

Use / para abrir o chat de comandos e Enter para enviar e fechar.
Use /raio ou /raio X Z para lançar um raio. Na tempestade, descargas no solo são raras.
A neve é uma condição climática temporária que pode ocorrer em qualquer bioma.

Dois minérios iguais de cobre ou platina na vertical formam um lingote.
Um lingote de cada metal e um de ferro formam tulameenita. Uma deborita minerada
e um lingote de platina formam o lingote usado nos equipamentos de deborita.
Combine carvão e lingote de ouro para criar uma runa. Combine a runa com uma
peça de armadura para aumentar o nível de Proteção em um, até o nível quatro.

Alimente dois cavalos adultos próximos com maçãs para nascer um pônei. Cavalos
adultos e pôneis anões aceitam cela. Clique com o botão direito para montar.
Use A e D para virar o barco, W e S para avançar e recuar, E ou agachar para sair.
Ness pode aparecer ao entrar em um lago depois de oito horas no mesmo mundo.

O menu de pausa tem estatísticas e a seção Visual permite escolher efeitos e
importar um atlas PNG de 512 x 512. Use assets/textures/atlas.png como base.
Na criação de mundo, escolha a escala dos biomas e o modo Hunger Games. A primeira
morte nesse modo muda o jogador para espectador e libera os comandos.

O checklist de publicação está em CHECKLIST_DE_BUILD.md.
