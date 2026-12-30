# Cuboterra 0.1.5 · Toque e câmera

30/12/2026 · dev/0.1.5 · base d5e41ffb687ac2692c5ccae6ba659e79ea8e1a03. O manifesto no pacote identifica a revisão dos fontes e o SHA-256 das páginas. O jogo continua com o subtítulo **O que espreita abaixo de nós?**

## Como experimentar no celular

1. No Safari, abra o site em uma origem HTTP ou HTTPS que sirva a nova página. A build local produz index.html e iphone.html com o mesmo conteúdo. Cada um funciona sozinho. Esta entrega ficou no PC, sem abrir acesso pela rede.
2. Toque em **Jogar**. Ande pelo caminho da vila com o controle esquerdo e empurre até a borda para correr. Com a outra mão, arraste a paisagem e toque em **Pular**. Parar solta a corrida.
3. Abra **Pausa → Vídeo**. Compare uma corrida com o balanço padrão de 70% e outra com 0%. O intervalo é de 0 a 100% em passos de 5%. O balanço precisa da animação das mãos em primeira pessoa, como no Godot.
4. Em **Mundo → Viagens**, visite a enseada. Gire o aparelho e mire nas tartarugas. Na barra, toque na picareta e abra a mochila para encantar. Na Galeria Perdida, segure **Atacar** para quebrar blocos e use **Diário da Descida → Guia da vila** para voltar.
5. Altere o FOV, salve, recarregue a mesma página e confira as preferências. Para aplicar uma nova resolução ou qualidade no celular, toque em **Salvar e reabrir**. Se o salvamento falhar, o jogo mantém a tela aberta.

## Paridade e adaptações

| Área | Funcionamento observado ou implementado |
|---|---|
| Site e iPhone | Uma aplicação Three.js e WebGL 2, com detecção de toque e de iOS. O mesmo jogador, ações, inventário, campanha, mundos e gerador atendem aos dois modos. A base visual dos controles veio da página de iPhone de 27/12. |
| Câmera | A fase avança 3,1 radianos por bloco de movimento horizontal no chão. O peso da passada varia até 7 por segundo. O giro máximo é 0,009 radiano a 100%. O giro é restaurado após desenhar a cena para manter a mira central e a física. O FOV vai de 50° a 110°. |
| Mundo | Seed 121126, biomas de 32 ou 64 chunks e dia de 2 a 60 minutos. A tabela regional exportada pelo Godot cobre 17 × 17 regiões de 2.048 blocos e 64 períodos de 2 dias. Repete fora dessa faixa. As partículas de chuva e neve são visuais, sem acúmulo. Mundos antigos podem omitir weatherDays. O gerador Web continua independente do Godot. |
| Vídeo | Raio ativo de 2 a 16 chunks, horizonte de 32 a 256, cache de 24 a 4.096 MiB, três ritmos, três níveis de qualidade e três opções de shader. Sem limite ou 30, 45, 60, 90, 120 e 144 FPS, com economia opcional fora da janela. A taxa efetiva depende do navegador. |
| Perfis | Toque começa em raio 6 e cache 64 MiB. Computador começa em 16 e 512 MiB. O cache limita os dados dos chunks no gerador, sem cobrir malhas, GPU ou toda a RAM. O raio 16 exige 797 chunks ativos. Comece com 6 no telefone. |
| Resolução e texturas | Resolução interna automática ou alvo de 1280 × 720 a 2560 × 1440 ajustado à proporção e à qualidade. O WebKit manteve o desenho ao girar depois de fixar o buffer e ajustar a projeção. Atlas de 16, 32 ou 64 px e importação de PNG 512 × 512 de até 3 MiB, sujeita ao espaço local. |
| Efeitos | Mais FPS, Padrão, Mais detalhes e ajustes individuais de folhas, luz, insetos, animais, água, reflexos, vento, nuvens, partículas, horizonte, lanternas, moinho, mãos e itens. A animação de itens cobre os objetos de recompensa da Web. |
| Controles | Sensibilidade do toque e do mouse, eixo vertical, pulo em degraus, corrida até parar e teclas físicas das ações Web. O joystick tem zona morta e usa a borda para correr. A Web ainda não tem os comandos nativos de chat, descarte de item e desmontagem de montaria. |
| Interface | Português, inglês, espanhol e chinês simplificado. A escala vai de 75 a 150% e afeta textos, guia e controles. Botões respeitam limites de espaço. A mão prioritária espelha a vista em primeira pessoa. A troca de itens da outra mão continua separada. |
| Áudio | Volume geral, efeitos, sons da natureza e música de um arquivo local opcional por sessão. O arquivo escolhido permanece no aparelho. A saída de áudio segue o sistema. |
| Recursos do sistema | A seleção de monitor, as bordas da janela e o VSync ficam com o sistema e o navegador. A opção de tela cheia só aparece quando a página pode solicitá-la. A água usa reflexos planares com as limitações de visibilidade do WebGL. O ray tracing da GPU via Vulkan continua exclusivo do Windows. |
| Armazenamento | Opções pessoais fora do manifesto do mundo. Os perfis de toque e computador têm preferências próprias. Horizonte, efeitos, idioma e texturas usam chaves comuns na mesma origem. Não há envio de saves entre dispositivos ou importação automática de um HTML avulso para um domínio. |

## Verificações locais

Somente perfis e mundos descartáveis. As capturas são de execuções do jogo no Windows. As rodadas gráficas foram curtas, sequenciais, sem janela de jogo em primeiro plano. O teste integrado usa servidor temporário restrito ao próprio PC e fecha o WebKit em até 50 segundos após abrir o navegador.

| Ambiente | Resultado |
|---|---|
| Node | 59 testes passaram, incluindo toque, corrida e voo, balão, inventário, combate, diário, trajetos, fauna do píer, opções e previsão de clima. |
| WebKit emulado · 844 × 390 e 390 × 740 | O perfil começou com 113 chunks e FOV 74°. Uma amostra em corrida registrou −0,002037 radiano de inclinação. Com intensidade 0%, o giro foi zero na corrida. Após ajustar o raio para 4 havia 49 chunks, FOV 86°. A troca de predefinição mudou nuvens e recorte de folhas. |
| WebKit · jogo e recarga | Encantar a picareta deixou um lingote de cobre. Viagem à enseada, giro da tela, Galeria Perdida e Guia da vila responderam. Após salvar e recarregar, foram conferidos local, cobre, balanço, FOV, raio, efeitos sonoros em 35%, eixo invertido e mão esquerda. Sem erros de página nessa rodada. |
| WebKit · ações e telas pequenas | Arco de 12 para 11 flechas, defesa, mineração de dois blocos, voo, troca de resolução e importação e restauração de atlas. Inspeção adicional do jogo, mochila e pausa em tela de 568 × 320 e na orientação vertical. |
| Edge · toque emulado | Três contatos simultâneos para correr, mirar e pular. A posição estabilizou após soltar. Criou o segundo mundo de 64 e reabriu o de 32. Remapeamento de teclado verificado. |
| Godot 4.8 headless | check_ai_audio, check_brisa com 79 verificações e check_release com 347 entradas no Criativo e 230 receitas estáticas. Nenhuma falha. Áudio de teste sem saída audível. |
| Compilação | index.html e iphone.html idênticos, 7.108.460 bytes cada. SHA-256 6dff07a87204d92a8d9ee8e07287cca901a379f3914a6a946a8778a7f46e0b08. |

## Desempenho do site no computador

Edge com ANGLE D3D11 na Radeon RX 7600. Seed 121126, 1920 × 1080, FOV 74°, 16 chunks ativos de raio, horizonte 32, texturas 64 px e sem limite de FPS. Três séries de 120 quadros por vista com interface, 797 chunks. A tabela mostra a referência histórica da [Brisa](REGRESSAO_0.1.5_VOLTA.md) e esta rodada. FPS e P95 são medianas das três séries. Somam-se os quadros acima de 16,667 ms. O pico é o maior tempo observado. A vista antiga da mina usa a câmera de comparação.

| Vista | FPS Brisa → atual | P95 em ms | Quadros acima de 16,667 ms | Pico em ms |
|---|---:|---:|---:|---:|
| Clareira | 366,6 → 345,4 | 3,60 → 3,60 | 0 → 0 | 4,90 → 6,40 |
| Píer | 358,9 → 358,7 | 3,70 → 4,00 | 0 → 0 | 5,90 → 7,30 |
| Mina antiga | 798,4 → 803,2 | 1,60 → 1,40 | 0 → 0 | 2,30 → 2,60 |
| Galeria Perdida | — → 824,2 | — → 1,30 | — → 0 | — → 1,70 |

O navegador informou 97,4 MB de heap JavaScript nas amostras. A leitura não inclui toda a memória do processo, do gerador ou da GPU. A clareira teve redução de cerca de 5,8% em relação à referência histórica. As quatro vistas passaram de 200 FPS no PC. A amostra curta não mede aquecimento ou sessões longas.

**Godot OpenGL e Vulkan RT** continuam com [medições separadas da rodada anterior](REGRESSAO_0.1.5_VOLTA.md). Nesta revisão, a ferramenta nativa exporta dados para o site. O renderizador Windows permaneceu igual e não foi medido novamente.

**Pendências** incluem desempenho e áudio no Safari de um iPhone físico, uso prolongado, teste humano de combate e LAN entre dois PCs. Não houve publicação, push nem abertura de Wi-Fi.
