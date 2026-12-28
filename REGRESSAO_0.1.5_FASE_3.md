# Cuboterra · O que espreita abaixo de nós?

## Fase 3 · Jogador, armaduras e itens na mão · 28/12/2026

Revisão local sobre `9409c76f2693a2efabbdb9091397c4d4bd8cf0ee`. O manifesto do pacote identifica o commit desta entrega e os hashes dos arquivos. Não houve publicação, alteração de saves pessoais nem servidor aberto.

### Como conferir em jogo

Crie um mundo comum no Criativo com a seed **121126**. Abra **E**, equipe uma peça de cada vez e troque a câmera com **F5**. Compare as cristas de ferro e tulameenita, a coroa do ouro e os chifres de deborita. Tire o peitoral para ver o lenço, a alça da bolsa e o capuz. Coloque o escudo na outra mão com **K** e alterne entre a picareta, o machado, a pá e o arco de freixo. Experimente segurar o elmo e um ovo de tartaruga. No Windows, **Alt+P** leva ao píer e **Alt+G** à mina. Na Web, use **P** e **G**.

### Arte e integração

- O avatar do Godot mantém os encaixes dos membros, o perfil do editor e a pintura. As novas peças são agrupadas por articulação. Rosto, franja, barba, mãos, botas e roupa aparecem na câmera externa e nos retratos. O acabamento dos punhos muda com o peitoral.
- As 28 peças vestíveis usam 7 famílias de materiais. O elmo, o peitoral, as pernas e as botas na mão reutilizam a malha vestida em escala reduzida. As ombreiras acompanham os braços. As faces pintadas da armadura preservam a grade própria de 32 px. As texturas de itens do atlas usam 64, 32 ou 16 px.
- Os 21 machados, pás e picaretas usam perfis chanfrados, com cabos, rebites e encaixes. O arco mantém as articulações e o escudo mantém a pintura. As espadas de diamante e deborita ficaram 21 e 20 mm mais curtas no modelo, respectivamente. Atributos e alcance de combate estão intactos.
- Blocos têm bordas chanfradas. Frascos, alimentos, lingotes, flecha e tocha usam peças em volume. Nos objetos menores sem modelo específico, o relevo é calculado a partir dos contornos opacos. Ovos preservam os rostinhos. Há reaproveitamento de malhas por material e ID.
- A Web usa 74 IDs do seu catálogo, 94 malhas compartilhadas e 51 nós exportados pelo Godot, com duas mãos, corpo articulado, ferro e quatro poses do arco. A câmera externa evita obstáculos e mantém o alvo calculado nos olhos. A pele é a padrão. Editor, pintura do escudo e outros seis conjuntos continuam exclusivos do Godot. Não houve mudança de geração, colisão ou protocolo de rede.

### Verificações

Testes automatizados locais em perfis descartáveis. A execução gráfica ficou fora da área de trabalho, sem capturar o foco. Cada processo gráfico teve limite de 65 segundos no Godot e 50 segundos no Edge. As capturas são quadros reais. As aproximações de catálogo usam câmera de inspeção na mesma cena e a prancha usa recortes. As imagens F5Front, F5Back, Tora e as de desempenho usam a câmera de jogo. As janelas de captura rodaram em cópias do projeto com a captura do mouse desativada.

| Verificação | Resultado |
|---|---|
| Criativo e receitas | 347 entradas, 230 receitas estáticas, zero falhas |
| Ambas as mãos e três câmeras | 35.396 verificações em 347 IDs, sem alertas, sem objeto plano ou inteiramente fora da tela |
| Aparência e armadura | 44/44 na armadura, perfil e 12 estilos, editor, mochila, pausa, trança, luvas e nado aprovados |
| Arco, espada de deborita, barcos e escudo pintado | 181 verificações aprovadas. Durante o golpe a espada sai parcialmente da borda em 12 amostras por mão. Nenhuma perda total ou obstrução do raio central nessas amostras |
| Inventário, interação e combate | 21/21 na troca de mãos, testes de bancada, baú, fornalha, golpe, alforje, montaria e recarga aprovados |
| Galerias | 70 verificações, incluindo vitória, reabertura após Odran e pórtico persistente |
| Brisa e fauna | 78/78 no projeto e no conteúdo do executável, incluindo ovos, peixes, balão e salvamento |
| Texturas | 366 células ocupadas em 16, 32 e 64 px. Reduções da matriz verificadas |
| Web | 41/41 no Node. Edge com ferro, duas mãos, F5, itens, salvamento e recarga sem erro de página ou de console |
| Windows | Exportação release, abertura headless do EXE e leitura do pacote com o Godot 4.8 aprovadas |

A auditoria de malha mede as dimensões após a escala de apresentação e lê a textura vestida para as miniaturas. Ela mede o encaixe em repouso. Durante o desenvolvimento, o teste detectou que arco e escudo entravam na forja e que a espada largada havia perdido a malha leve. As duas rotas foram corrigidas e os testes foram repetidos. A primeira inspeção Web mostrou cores erradas por diferença no número de linhas do atlas. A exportação agora gera páginas compactas específicas para os equipamentos.

### Desempenho na Radeon RX 7600

Windows, Godot 4.8 estável, Edge com ANGLE D3D11. Seed 121126, 1920 × 1080, FOV 74, 16 chunks ativos, horizonte normal, texturas 64 px, sem limite de FPS, MSAA 2× no Godot e antisserrilhamento WebGL. A rota repete posições fixas. Cada vista usa três séries de 240 quadros no Godot ou 120 no navegador. FPS e P95 são as medianas das três séries. As travadas somam os quadros acima de 16,667 ms e o pico representa o pior quadro.

A referência da Brisa vem da [regressão anterior](REGRESSAO_0.1.5_INTEGRADA.md) na mesma máquina. A primeira passagem do Godot segue o protocolo sem mãos e sem HUD. A segunda mantém o machado de deborita e o conjunto completo. A Web mostra a mão na versão atual. O jogo Brisa no navegador ainda não mostrava esse modelo. A mina antiga é a câmera anterior reproduzida pelo teste. A Galeria Perdida usa o novo destino da tecla G.

| Vista | FPS Brisa → atual | P95 em ms | Travadas | Pico em ms |
|---|---|---|---|---|
| OpenGL · Sakura | 321,9 → 290,0 | 4,87 → 5,697 | 5 → 3 | 35,59 → 83,548 |
| OpenGL · Clareira | 270,3 → 266,1 | 6,64 → 5,894 | 4 → 1 | 68,60 → 25,967 |
| OpenGL · Campo | 232,4 → 231,7 | 6,82 → 7,116 | 3 → 2 | 52,21 → 48,207 |
| Vulkan RT · píer | 224,4 → 215,3 | 6,92 → 7,081 | 3 → 1 | 32,05 → 17,700 |
| Edge · clareira | 366,6 → 340,5 | 3,60 → 3,90 | 0 → 0 | 4,90 → 7,70 |
| Edge · píer | 358,9 → 356,2 | 3,70 → 4,30 | 0 → 0 | 5,90 → 6,10 |
| Edge · mina antiga | 798,4 → 682,2 | 1,60 → 2,20 | 0 → 0 | 2,30 → 3,10 |
| Edge · Galeria Perdida | — → 797,3 | — → 1,60 | — → 0 | — → 4,00 |

| Com equipamento visível no Godot | FPS | P95 em ms | Travadas | Pico em ms |
|---|---|---|---|---|
| OpenGL · Sakura | 273,0 | 6,209 | 2 | 26,201 |
| OpenGL · Clareira | 264,7 | 6,243 | 2 | 29,669 |
| OpenGL · Campo | 220,1 | 8,142 | 2 | 25,729 |
| Vulkan RT · píer | 215,6 | 6,788 | 2 | 31,614 |

O log Vulkan confirma consultas de raios na RX 7600 com 184 malhas para sol, luzes e água. Memória em MB decimais medida ao fim de cada passagem. No OpenGL, a memória estática do Godot foi de 837,60 na Brisa, 839,76 sem mãos e 839,91 com equipamento. No Vulkan, 803,02, 816,86 e 816,87, respectivamente. O heap JS informado pelo Edge foi de 76,6 para 91,7 MB, com 797 chunks. Essas métricas excluem VRAM e o total do processo.

**A meta de 200 FPS sustentados continua aberta.** No Campo, a primeira série com equipamento marcou 186,7 FPS, seguida de 220,1 e 237,1. A variação entre rodadas impede atribuir a diferença inteira às mãos. A rota não mede travessia prolongada, combate contínuo ou o horizonte estendido. Não houve partida humana, avaliação auditiva, teste em iPhone ou LAN entre dois PCs nesta entrega.
