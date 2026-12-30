# Cuboterra 0.1.5 · Forno e Moinho

30/12/2026 · Windows, site e iPhone · Base local cc1d5d5 · Seed de demonstração 121126

## Como conferir

No Criativo, equipe a torta de maçã e a tortinha silvestre. No navegador, os dois atalhos ficam na mochila. O molde da massa, a treliça e os frutos usam cores amostradas nos próprios ícones. A pose de servir foi ajustada para deixar o recheio voltado para a câmera. O pão tem cortes oblíquos e o ensopado tem tigela de cerâmica. As laterais dos objetos chanfrados agora usam a ordem correta das faces.

Para fazer o moinho em Sobrevivência, use a bancada.

| | | |
|---|---|---|
| Tábuas | Graveto | Tábuas |
| Graveto | Lingote de ferro | Graveto |
| Tábuas | Graveto | Tábuas |

O item 439 rende uma torre compacta. Coloque sobre um piso sólido com 3 × 3 × 3 de folga. A base funciona como bancada. Quebrá-la devolve o item em Sobrevivência. A parte de cima é visual e a torre não processa grãos automaticamente. Há um limite de 64 unidades instaladas por mundo solo. O giro respeita a opção **Pás do moinho**.

Na Vila das Flores, a geração do moinho antes limpava blocos até X −6 e apagava a parede e parte do telhado. O corte agora respeita o limite da casa em X −7 e Z 28. O eixo foi recuado um bloco e a cobertura da entrada foi ajustada. A torre grande tem uma bancada interna e a horta foi preservada. Chunks gravados anteriormente não são reconstruídos. No gerador clássico de vilas humanas do Godot, o moinho tem lote reservado, bancada e rotor voltado para a fachada. À distância, a silhueta usa pás estáticas. A Web usa a planta do Mundo Vivo.

## Verificações desta revisão

| Rodada | Resultado |
|---|---|
| Godot 4.8.stable.official.6b1d9928d | 348 entradas do Criativo, 231 receitas estáticas e 2.883 verificações de IDs sem falhas. |
| Modelos nas mãos | 35.498 verificações automáticas de malhas e poses. As caixas de teste das duas mãos e câmeras não indicaram itens fora de tela, sobreposição ou empunhadura solta. A inspeção visual concentrou-se nos alimentos e na torre. |
| Sobrevivência | O teste da bancada consumiu nove ingredientes. Um obstáculo impediu a montagem sem consumir o item. A colocação normal, a recarga, a queda única e a segunda recarga após desmontagem passaram. |
| Vila clássica | O teste antigo procurava os móveis da vila clássica no mapa do Mundo Vivo. A preparação do teste agora cria a topologia correta em um perfil descartável. Passaram o rotor gerado na fachada, a bancada, o acesso em quatro orientações e dois estilos, as camas, o armazenamento e a recarga. |
| Demais regressões | Brisa 79 verificações, Impulso 53, IA e áudio e Rota das Lanternas sem falhas. |
| Windows exportado | Executável com dados embutidos iniciado sem janela por 55 ciclos, saída zero. O motor carregou o pacote exportado e passou nos testes de moinho e Brisa. As capturas são de uma cópia de teste em OpenGL na RX 7600 a 1920 × 1080, 16 chunks, FOV 74, 64 px, sem capturar o mouse e com parada em 65 s. |
| Web | 86 testes Node passaram. A envoltória das pás foi testada em quatro combinações de seed e escala. A planta foi comparada com os blocos da casa. O teste dos blocos de bancada, fornalha e baú confere os índices de textura do topo e das laterais. |
| Computador e toque | Edge e WebKit emulado com inventário preparado. Seleção das duas tortas e do moinho, montagem, consumo de uma unidade, recarga e atalho do Criativo conferidos no HTML final. O teste de toque cobriu também criação, corrida, balanço, giro de tela, mochila e salvamento. |

A revisão não mediu novamente a meta de FPS, a LAN em dois computadores nem o Safari em aparelho físico. A instalação de moinhos pessoais fica no jogo solo. Os testes usam perfis descartáveis. Nenhuma publicação no GitHub.

## Sites publicados

Publicação 5 nos endereços originais do [iPhone](https://cuboterra-015-iphone.blackauk8192.chatgpt.site) e do [PC](https://cuboterra-015-pc.blackauk8192.chatgpt.site), com os públicos existentes. Ambos os serviços confirmaram sucesso. O HTML de cada arquivo de publicação confere com a compilação conjunta local, de 7.671.366 bytes e SHA-256 `c388b52366f3155a291be94d0d92648cc88654c1397f69c0f3c5a82dcc38b90b`. Cada endereço mantém seu próprio armazenamento do navegador.

O pacote inclui as fontes do commit indicado em MANIFESTO.txt, imagens de partida e os registros dos testes. Para repetir a verificação visual, use a seed 121126 e a [receita e o guia de jogo](README.md).
