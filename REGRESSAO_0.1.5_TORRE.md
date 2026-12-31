# Cuboterra 0.1.5 · Moinho das Flores

30/12/2026 · revisão de 37ce94a em dev/0.1.5. SHA da entrega no manifesto do pacote. Não foram publicados commits no GitHub.

## Como reproduzir

1. Em um mundo solo de teste, use a bancada com quatro tábuas nos cantos, um lingote de ferro no centro e quatro gravetos nos demais espaços. O Criativo também oferece o moinho.
2. Prepare uma área de 9 × 9 com chão plano, 17 camadas livres acima e a fachada desobstruída. A faixa que as pás atravessam fica um bloco à frente e chega a 13 blocos de largura. O espaço de giro protege 121 posições.
3. Mire no meio da borda mais próxima. A torre se estende oito blocos para trás e quatro para cada lado. Use o botão direito no PC ou **Usar** no celular. Entre para usar a bancada.
4. Reabra o mundo e quebre uma peça do kit em Sobrevivência. A torre inteira deve sair e devolver um único moinho. Reabra novamente e confirme a remoção. A torre natural da vila é parte do terreno, independente do kit.

## Correspondência com a 121126

A planta é extraída pelo gerador da Rota das Lanternas e compartilhada em assets/living/windmill.json. A soleira de referência fica em (−9, 64, 25) e o eixo em (−9, 73, 25). Os 602 blocos incluem a fundação, o piso de pedra, as vigas, o telhado, as janelas e a bancada. As pás usam o modelo e a escala da torre original. A horta e os postes externos pertencem ao entorno da vila. O item na mão é uma miniatura. Instalações antigas mantêm o tamanho anterior até serem recolocadas para evitar cobrir uma construção vizinha.

No gerador clássico do Godot, o moinho de vila conserva camas, baú e escada. A primeira verificação encontrou um patamar sem ligação. O piso do andar superior foi ajustado um bloco abaixo da viga. Os oito percursos passaram após a correção. A Web usa a Vila das Flores do Mundo Vivo.

## Resultados automatizados

| Ambiente | Verificação | Resultado |
| --- | --- | --- |
| Godot 4.8, Windows, perfis temporários | check_windmills, receita, espaço ocupado, montagem, interior, recarga e desmontagem | 0 falhas nas fontes e no pacote exportado |
| Godot | check_village_blocks, construção, navegação e uso de blocos | 127 verificações passaram |
| Godot | check_release, Criativo e bancada | 348 itens e 231 receitas, 0 falhas |
| Godot | check_brisa, incluindo peixes, filhotes e equipamentos | 79 verificações passaram nas fontes e no pacote |
| Godot | check_ai_audio, ataque, fauna, montarias e inventário. check_lantern_trail, percurso e persistência | 0 falhas |
| Godot | check_brocaco_core, armadura, arena e investida | 41 passaram. Quatro expectativas usavam a redução anterior a 0ce4ea8. Teste corrigido para 9 pontos aplicados em um golpe de 12. Nenhuma alteração no combate |
| Windows | executável exportado em modo sem janela e testes sobre o pacote via Godot | três saídas com código 0 |
| OpenGL, RX 7600 | captura com o projeto em cópia descartável, captura do mouse desativada, janela sem foco, limite de 65 s | torre original e kit montado, frente, lateral, entrada e bancada |
| Web | 86 testes Node, incluindo comparação dos 602 blocos com o terreno da seed, quatro fachadas, rotação, proteção da casa vizinha e remoção | 86 passaram |
| Edge e WebKit emulado | teste com teclado e toque, duas tortas, moinho, consumo, gravação, recarga, aba do Criativo e rotação da tela | passaram em perfis descartáveis |
| Sites | versão 6 nos dois endereços | HTML de 7.681.598 bytes idêntico nos dois pacotes enviados e nas duas saídas locais |

SHA-256 do HTML `b46b910f4e159846100f7643146efd8b86b631b07b37fbbcc4fb9430d5e99fe3`.

## Desempenho e limites

A captura OpenGL usou 1920 × 1080, FOV 74, 16 chunks, 64 px, FPS livre e seed 121126. A ação de montagem no teste sem imagem custou 105 ms nas fontes e 130 ms com o pacote. São duas observações isoladas com mundo de teste de seis chunks. Pode ocorrer uma pausa ao colocar o kit. A Web agrupa as alterações em uma mensagem para o worker.

Não houve nova comparação de rota com a Brisa, medição de mediana, P95, travadas ou memória em OpenGL, Vulkan RT e WebGL. Os testes não comprovam 200 FPS. Não houve avaliação de áudio audível, partida em Safari físico ou LAN entre dois PCs. A colocação do kit em LAN permanece desabilitada. Os testes usaram mundos separados dos saves pessoais.
