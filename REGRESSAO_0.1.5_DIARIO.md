# Cuboterra 0.1.5 · Diário da Descida

Windows e navegador · 29/12/2026 · branch local `dev/0.1.5`, a partir de `f56fb2696ca74cd359001d6ac1fb48d472764d51`. O manifesto de entrega e o comentário do arquivo de fontes contêm a revisão final.

## Como experimentar

1. Entre no Mundo Vivo em Sobrevivência, seed 121126. Abra **J**, escolha **Diário da Descida** e aperte **Seguir objetivo**. A primeira indicação aponta à boca da mina. A seta gira em relação ao rumo do jogador. A distância em metros vai até o próximo marco.
2. Desça a espiral. Pegue a chave a oeste da galeria e entre na arena do Brocaço. Depois da vitória, volte ao diário antes de coletar o primeiro selo. O retrato com exclamação indica uma recompensa que ainda está no pedestal.
3. Recolha o selo. Siga as curvas até a passagem ao norte. Clique em um retrato para consultar sala, tática e coordenadas. A bússola acompanha a campanha mesmo se você consultar outra página.
4. Com seis registros, use o altar oeste e siga para o leste do Jardim. A vitória contra Odran conclui a página. A bússola se desliga. As conquistas já estão no mundo. Você pode guardar os troféus em outro lugar.
5. Na superfície, abra a primeira aba para visitar o moinho, o farol, o jardim de cristais e a enseada. Se quiser dispensar a seta, use **Ocultar guia**.

## Verificações

Mundos e dados de navegador descartáveis, sem reutilizar o perfil real. As janelas do Godot ficaram fora da tela, com foco desativado e limite externo de 65 s por rodada gráfica. As cópias de teste retiram a captura do mouse. O Edge rodou sem janela por até 50 s por processo. As capturas do Windows são do projeto em execução. A inicialização do executável exportado e o teste do seu pacote foram headless.

| Área | Resultado |
|---|---|
| Mesmo mundo, sete lutas | 92 verificações passaram no teste integrado do Godot. Foram usados atalhos entre os salões e dano acelerado. A chave e os pedestais foram acionados no jogo. A mochila cheia preservou o selo do Brocaço após recarregar. |
| Diário | 43 verificações na rota das lanternas, incluindo os sete retratos, navegação, orientação e resgate único. O diário reconheceu os dois altares, os selos pendentes e o pórtico após recarregar. |
| Modelos | Sete retratos transparentes de 192 × 192, renderizados com as texturas de 64 px a partir dos modelos do jogo. O utilitário fica em `web/tools/descent-portraits.cjs`. |
| Persistência | A captura final do Jardim usa uma cópia do mundo de teste que venceu Odran. A Web usou um perfil de teste com dois selos e a recompensa de Vitral pendente. Abrir o diário, inspecionar outro guardião e salvar preservou essa recompensa. |
| Inventário e fauna | 21/21 controles de inventário, 80 verificações de IA e eventos sonoros, 347 entradas do criativo, 230 receitas estáticas. Regressão da Brisa com 79 verificações. Áudio com driver de teste. |
| Navegador | 47 testes do Node, incluindo os marcos da espiral em biomas de 32 e 64 chunks, ordem dos sete objetivos e retratos. No Edge, as duas abas, os botões de guia, salvamento e recarga funcionaram sem erro de página. |

O teste da campanha aconteceu antes do ajuste de visibilidade e da dica do Criativo. A rota fixa e o teste de janela do diário usaram o projeto com os ajustes finais. O teste exercita estados de campanha, sem substituir uma travessia humana completa. A Web continua com seu próprio combate. O diário não altera o gerador de terreno, o dano, os prêmios ou a serialização dos mundos.

## Mesma rota fixa da Brisa

RX 7600, Windows, Godot 4.8, Edge ANGLE D3D11, seed 121126, 1920 × 1080, FOV 74, 16 chunks ativos, alcance atual 32, texturas 64 px, sem limite de FPS. MSAA 2× no Godot. Três séries de 240 quadros por vista no Godot sem mãos e sem HUD. Três de 120 no Edge com interface. As colunas de FPS e P95 mostram as medianas das séries. Travadas são os quadros acima de 16,667 ms somados. O pico é o pior quadro. A referência histórica está na [regressão anterior](REGRESSAO_0.1.5_HORIZONTE_ARCO.md). A câmera antiga da mina foi reproduzida na cópia de teste da Web.

| Vista | FPS Brisa → atual | P95 ms Brisa → atual | Travadas Brisa → atual | Pico ms Brisa → atual |
|---|---|---|---|---|
| OpenGL · Sakura | 321,9 → 295,4 | 4,87 → 5,232 | 5 → 0 | 35,59 → 11,885 |
| OpenGL · Clareira | 270,3 → 279,7 | 6,64 → 5,840 | 4 → 1 | 68,60 → 21,293 |
| OpenGL · Campo | 232,4 → 237,9 | 6,82 → 6,151 | 3 → 2 | 52,21 → 28,341 |
| Vulkan RT · Píer | 224,4 → 198,1 | 6,92 → 7,493 | 3 → 3 | 32,05 → 20,608 |
| Edge · Clareira | 366,6 → 356,2 | 3,60 → 4,20 | 0 → 0 | 4,90 → 6,60 |
| Edge · Píer | 358,9 → 342,4 | 3,70 → 4,50 | 0 → 0 | 5,90 → 6,40 |
| Edge · Mina antiga | 798,4 → 758,5 | 1,60 → 1,70 | 0 → 0 | 2,30 → 2,80 |
| Edge · Galeria Perdida | — → 690,4 | — → 2,20 | — → 0 | — → 2,90 |

O Vulkan registrou consultas de raios na RX 7600 para sol, luzes e água, com 184 malhas. No OpenGL, a memória estática final do Godot foi de 837,60 MB para 848,75 MB. No Vulkan, de 803,02 MB para 818,01 MB. O heap JS passou de 76,6 para 91,7 MB, com 797 chunks no Edge. Medidas em MB decimais. Não incluem VRAM nem a memória total do processo.

## Giros em movimento · OpenGL com 256 chunks

Comparação adicional de três voltas de 360 quadros no mundo Estendido. A câmera descreveu uma elipse de raios 12 e 14 blocos ao redor de X 5,5 e Z 3,5 na altura 80. O rumo variou de −1,65 a 1,45 radianos. A posição avançou por quadro, inclusive sobre as bordas X e Z zero. É um teste de carga com rotação rápida. A velocidade em blocos por segundo varia conforme o FPS.

| Etapa | FPS por volta | P95 mediano em ms | Travadas | Pico em ms | Memória final em MB |
|---|---|---|---|---|---|
| A · Diário e horizonte anterior | 58,2 / 80,4 / 86,9 | 24,895 | 260 | 227,004 | 1.018,00 |
| B · Margem e seleção | 63,2 / 78,3 / 90,4 | 25,287 | 208 | 239,468 | 1.038,08 |
| C · Lotes distantes conservados | 59,8 / 82,2 / 97,3 | 26,120 | 209 | 252,017 | 1.053,46 |

Na última volta, a fila ficou em dia em 335 dos 360 quadros na versão C, contra 95 na A. O tempo acumulado da seleção caiu de 237,737 para 195,335 ms e o da programação de páginas caiu de 323,085 para 44,325 ms nessa volta. A primeira amostra dos contadores internos inclui o aquecimento, por isso só a última volta foi usada para essa comparação.

A versão C reduziu a contagem total de travadas e aumentou a memória em 35,46 MB. O P95 e o pior pico subiram. Uma passagem por configuração é insuficiente para atribuir a variação de cada pico ao código. A meta de 200 FPS sustentados segue em aberto. Não houve teste entre dois PCs, sessão humana contínua, avaliação auditiva ou ensaio em iPhone.
