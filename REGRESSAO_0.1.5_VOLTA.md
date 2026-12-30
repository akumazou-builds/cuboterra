# Cuboterra 0.1.5 · Caminho de Volta

Windows e Web, 29/12/2026. A base desta entrega é `22739b0a9dd41e060413e1c3b5edf6fea4ca123a` em `dev/0.1.5`. O manifesto contém o SHA da revisão e os hashes das entregas.

## Uma volta pela mina

1. Entre no Mundo Vivo em Sobrevivência, seed **121126**. Abra **J → Diário da Descida → Seguir objetivo**. Na espiral, siga a seta até a próxima curva. Na Galeria Perdida, procure a chave do Sino Partido.
2. Em **J**, selecione **Guia da vila**. A casinha e a seta verde indicam o caminho de volta. Ao chegar à coluna no pé da espiral, acompanhe os degraus laterais. Com o pulo automático desligado, pule para subir.
3. Na clareira, atravesse o caminho das flores. A orientação termina ao entrar na praça. Também é possível selecionar **Ocultar volta** ou trocar diretamente para o objetivo pelo diário.
4. Depois de vencer o Brocaço, experimente o atalho que contorna a arena. Vindo do Jardim, o guia passa pelas Fornalhas e pelas Galerias Ferruginosas, contorna o lago pela margem oeste e segue até o atalho. Depois de Odran, a volta continua disponível.

Para visitar a galeria direto, use **Alt+G** no Godot ou **G** no navegador. Para o píer, use **Alt+P** ou **P**, respectivamente. Os atalhos servem para inspeção.

## Testes do Mundo Vivo

| Verificação | Resultado observado |
|---|---|
| Godot 4.8 · `check_gallery_route` | 5 verificações. A caminhada da clareira até o alcance da chave percorreu 166,75 blocos. A volta até o raio da praça percorreu 210,06. A chave ficou no lugar. O botão do diário ativou o retorno e o guia se apagou na praça. |
| Godot · `check_living_realms` | 94 verificações. O teste integrado usa deslocamentos entre salas e dano acelerado durante a preparação. Após vencer Odran, recarregou o Jardim restaurado e percorreu a pé 562,17 blocos até a praça, com os seis selos. Essa volta foi contínua. |
| Godot · outros testes | Brisa 79, Impulso 53, inventário 21, IA e áudio 80, Rota das Lanternas 43. O teste de entrega conferiu 347 entradas do Criativo e 230 receitas estáticas. |
| Windows exportado | O executável iniciou com `--headless`. O Godot carregou o pacote embutido com `--main-pack` e passou nos testes Brisa, Impulso e da rota da galeria. Os roteiros ficam fora do executável. |
| Web · Node | 54 testes passaram. O jogador Web percorreu a ida à chave e as voltas da chave e do Jardim nas escalas 32 e 64. A volta passou pelo atalho e pela margem seca. Em 32 também alcançou cada altar e os cinco pedestais de salão a partir do Jardim. |
| Web · Edge | Dois perfis descartáveis. O primeiro usou um selo pendente, alternou a direção, salvou e reabriu. No segundo, com o estado final preparado, o objetivo estava desativado e o guia da vila disponível. A caminhada com W apagou a seta ao entrar na praça e preservou o progresso. Sem erros no console. |

O roteiro do Godot aciona o movimento em passos de 1/60 s e corrige a direção a cada 12 passos. A distância soma o deslocamento do personagem em 3D, incluindo os saltos. A Web usa os blocos gerados e a função de movimento do jogador com subida de um bloco. Os trajetos são orientados pelos mesmos pontos. As câmeras das capturas foram posicionadas separadamente para conferir a interface e o cenário.

## Campanha do gerador antigo

A falha de descida em (−157,699, 46,001, 340,5) vinha do uso de coordenadas antigas em um mundo com o mapa atual. O roteiro cria um mundo descartável compatível com o percurso da seed **1557406479**. Essa preparação existe só no teste. O código de geração e os mundos do jogador permanecem intactos.

Em Normal, a primeira tentativa já passou da descida e de Brocaço. A execução terminou durante Dona Brota. No Pacífico, o piloto precisou aprender a mirar no cristal aceso de Vitral, voltar à margem durante a ressaca do Barão e acertar o núcleo de Ferrúm. A vida e o dano dos guardiões continuam os mesmos. O roteiro de Ardelume reserva um sopro para medir a esquiva e tenta interromper os seguintes. O de Odran segue as ordens de distância e salto.

A rodada final com `check_phase5_full_journey.gd -- --pacifico` passou nas **129 verificações** em 303,867 s. Foram sete vitórias, seis selos, zero mortes, quatro deslocamentos programados entre regiões e duas ligações percorridas pelos controles. Na primeira, o personagem andou da mina até as raízes. Na segunda, das Galerias Ferruginosas às Fornalhas. O registro de Ardelume mostrou 77 avanços do sopro fora do jogador. Odran caiu após 12 golpes registrados. O teste fechou o mundo pelo menu e reabriu o mesmo save com a posição, os seis selos, as vitórias, o ritual e um único pórtico restaurado. A campanha completa em dificuldade Normal continua pendente.

## Desempenho

Windows, Radeon RX 7600, Godot 4.8 e Edge com ANGLE D3D11. Seed 121126, 1920 × 1080, FOV 74, 16 chunks ativos, horizonte 32, texturas de 64 px, sem limite de FPS. A referência histórica vem do [registro da Brisa](REGRESSAO_0.1.5_DIARIO.md). Cada par mostra a Brisa e a medição atual na mesma vista. A Galeria Perdida só tem referência na 0.1.5.

Foram três séries de 240 quadros no Godot com MSAA 2×, HUD e mãos ocultos, e três de 120 no Edge com interface. A cópia de medição da Web posiciona a câmera na vista antiga da mina para a comparação. As colunas de FPS e P95 usam a mediana das séries. Travadas são quadros acima de 16,667 ms nas três séries somadas. O pico é o maior tempo de quadro.

| Vista | FPS | P95 em ms | Travadas | Pico em ms |
|---|---:|---:|---:|---:|
| OpenGL · Sakura | 321,9 → 323,4 | 4,87 → 4,803 | 5 → 1 | 35,59 → 26,702 |
| OpenGL · Clareira | 270,3 → 288,0 | 6,64 → 5,733 | 4 → 3 | 68,60 → 24,525 |
| OpenGL · Campo | 232,4 → 245,8 | 6,82 → 6,458 | 3 → 1 | 52,21 → 26,323 |
| Vulkan RT · Píer | 224,4 → 206,7 | 6,92 → 7,635 | 3 → 2 | 32,05 → 46,083 |
| Edge · Clareira | 366,6 → 351,0 | 3,60 → 4,00 | 0 → 0 | 4,90 → 6,10 |
| Edge · Píer | 358,9 → 358,1 | 3,70 → 4,00 | 0 → 0 | 5,90 → 5,80 |
| Edge · Mina antiga | 798,4 → 761,9 | 1,60 → 1,50 | 0 → 0 | 2,30 → 2,50 |
| Edge · Galeria Perdida | — → 802,7 | — → 1,40 | — → 0 | — → 2,40 |

O log do Vulkan confirma ray query na RX 7600 para sol, luzes e água, com 184 malhas. No píer, as séries marcaram 206,7, 216,3 e 193,1 FPS. A mediana superou 200, com queda em relação à Brisa e um pico de 46,083 ms. Os dados são de vistas fixas. A travessia em movimento, os giros com horizonte 256 e o custo isolado do guia ainda precisam de medição.

Memória estática ao final em MB decimais, da Brisa para esta versão. OpenGL passou de 837,60 para 848,95 e Vulkan de 803,02 para 818,25. O heap JavaScript foi de 76,6 para 97,4 com 797 chunks. As métricas excluem a VRAM e o restante do processo.

## Arquivos da entrega

O ZIP inclui executável, HTML, fontes, 28 capturas em resolução original e registros em `testes/`. Em `diagnostico/` ficam as tentativas anteriores, incluindo a queda junto à coluna, o ensaio em Normal e os ajustes de combate. Esses registros permitem reproduzir as falhas anteriores.

## Limites

- Rodadas gráficas sequenciais em segundo plano, com limite externo de 65 s no Godot e até 50 s no Edge. Perfis separados, áudio de teste sem saída para os alto-falantes e mundos descartáveis.
- A orientação usa o caminho original do Mundo Vivo. Uma construção pode tapar a passagem. A casinha indica a próxima curva e a distância até ela.
- Testes locais automatizados. Ficam pendentes a travessia humana completa, LAN entre dois PCs, Safari em aparelho físico e escuta dos efeitos.
