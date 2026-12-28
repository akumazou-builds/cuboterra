# Cuboterra · O que espreita abaixo de nós?

## Horizonte, aldeia e queimador · 28/12/2026

Revisão local sobre `0ce4ea85ae0108a9b62bca7540493b8704a98b9d`. O manifesto do pacote identifica o novo commit e os arquivos verificados.

### Como conferir

Abra **Criar mundo** ou **Configurações → Gráficos → Alcance do horizonte** e selecione **Estendido · 64 chunks**. O alcance visual vai até 1.024 blocos. O padrão é Normal. A opção pertence ao computador e funciona durante a partida no Mundo Vivo. A distância ativa de 2 a 16 chunks continua controlando os blocos próximos. O modo de biomas expandidos do HG tem outra finalidade.

Na Web, marque **Estendido · 64 chunks** e pressione V. O worker usa a função de altura da seed a cada oito blocos. O navegador mantém 797 chunks próximos e acrescenta uma malha de relevo, com menos vegetação que o Godot. A verificação no Edge alternou 1.024, 248 e 1.024 blocos e recarregou em 1.024. Foram 255 chamadas de desenho com o horizonte e 254 sem ele nessa vista. O Godot completou 58 de 58 regiões solicitadas na vista aérea.

- O balão consome um carvão ao inflar. Na gôndola, olhe para baixo à direita. O fogo apaga a zero e a segunda pedra indica mais de 30 segundos restantes. Com carvão equipado, clique com o botão direito ou pressione Q no navegador. Cada unidade dá 30 segundos até o limite de 60. A mochila só fornece outra unidade por ação do jogador. Espaço acelera, Shift desce. A sustentação cessa ao fim da carga e a velocidade muda gradualmente. O Criativo segue a mesma regra. Desligue o voo livre antes de inflar.
- Os coelhos usam os 14 volumes, as cores por face e as duas pelagens da Web. A arte original utiliza cor por peça. No Godot continuam a física, os filhotes e as colisões nativas.
- A face lateral orienta troncos, tábuas, blocos de madeira e vigas. O Godot cobre 12 IDs. A Web cobre os cinco disponíveis em seu catálogo. O save mantém o ID anterior e guarda o eixo das peças horizontais separadamente. Quebrar limpa essa orientação.
- Raul trabalha perto de 4, 65, 29. Aceita três pinheiros por cobre e fornece carvalho, pinheiro, vigas e cerejeira. A última troca requer duas vendas ou compras. O navegador aceita tanto a vila anterior com três moradores quanto a nova com quatro.

### Verificações

Windows x64 e Godot 4.8. Cenários descartáveis. Executável iniciado em headless, saída 0. O pacote embutido passou nas 78 verificações de criação, inventário, controle do balão, orientação, configuração persistida, fauna e leitura de dados gravados. O roteiro do mercado passou com quatro moradores. Também passaram 38 verificações de controles, IA e eventos de áudio e o roteiro dos sete encontros com recarga do pórtico. O combate após o Brocaço usa dano acelerado. O áudio usou driver Dummy.

Web com 39 testes em Node. No HTML distribuído, um perfil de teste do Criativo começou com três carvões e três comerciantes. A ignição e a recarga consumiram duas unidades. A terceira tentativa manteve o carvão da mochila. A gravação incluiu quatro vendedores. Os testes de orientação verificaram a textura nas seis faces e a recarga dos eixos.

Rodadas gráficas isoladas, fora da tela, sem capturar o mouse, com limite de 65 segundos no Godot e 50 no Edge. As capturas da bancada de teste usam câmera e posicionamento preparados. A foto do balão apagado usa tempo de carga acelerado. O teste de pouso confirma o retorno ao chão. A LAN entre dois PCs e uma campanha manual completa não foram testadas.

### Desempenho com horizonte estendido

Seed 121126, RX 7600, 1920 × 1080, FOV 74, área ativa de 16 chunks, texturas 64 px, sem VSync ou limite de FPS. Godot com MSAA 2×, Edge com ANGLE D3D11. Três séries de 240 quadros por vista no Godot ou 120 no Edge. FPS e P95 são medianas das séries. Travadas somam quadros acima de 16,667 ms. O pico é o maior tempo de quadro. A [referência da Brisa](REGRESSAO_0.1.5_FASE_2.md) é histórica, com as mesmas câmeras e o horizonte anterior.

| Vista | FPS Brisa | FPS 64 | P95 64 em ms | Travadas | Pico em ms |
|---|---:|---:|---:|---:|---:|
| OpenGL · Sakura | 321,9 | 220,0 | 6,950 | 6 | 203,091 |
| OpenGL · Clareira | 270,3 | 220,9 | 7,495 | 4 | 39,963 |
| OpenGL · Campo | 232,4 | 195,9 | 8,388 | 2 | 28,494 |
| Vulkan RT · píer | 224,4 | 155,4 | 9,596 | 6 | 45,868 |
| Edge · clareira | 366,6 | 197,1 | 6,50 | 0 | 8,30 |
| Edge · píer | 358,9 | 212,6 | 7,80 | 0 | 11,60 |
| Edge · mina anterior | 798,4 | 613,8 | 2,60 | 0 | 6,60 |
| Edge · Galeria Perdida | — | 531,7 | 2,90 | 3 | 18,80 |

Memória estática Godot em MB decimais na Brisa e com 64 chunks, respectivamente. OpenGL 837,60 e 863,32. Vulkan 803,02 e 826,99. Heap JS 76,6 e 86,4. As leituras excluem VRAM e parte da memória do processo. A comparação de sessões distintas não isola o custo do horizonte. A meta sustentada de 200 FPS segue aberta.

A medição antecedeu a centralização do parâmetro de névoa e o ajuste da opção de efeitos desligados. O teste visual dos menus em português e a verificação do pacote usaram a revisão final. O alcance de ray tracing no Vulkan continua limitado ao terreno próximo. [Detalhes do RT e das lutas](REGRESSAO_0.1.5_INTEGRADA.md).
