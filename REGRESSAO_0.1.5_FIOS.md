# Cuboterra 0.1.5 · Horizonte e fios de cobre

## O que testar

Abra a seed 121126 no Mundo Vivo. Use Alt + L no Criativo do Godot, L na Web ou Viagens → Farol da Sakura no celular. Voe até o lado norte. Na faixa acima do recuo, dois fios de cobre sobem pelos tijolos até a galeria, presos por isoladores de porcelana. A face voltada à escada mostra a subida interna. O trecho junto à alavanca passa pela entrada.

Na altura de (78, 78, 33), quebre o fio. Observe os tijolos sob o vão e a lâmpada superior apagada. Repare usando um módulo elétrico sobre o revestimento, no mesmo ponto. Se retirar a parede também, recoloque o material original antes de usar o módulo. Em Sobrevivência a ação de reparo consome uma unidade. Na bancada, um lingote de cobre sobre vidro e um lingote de ferro sob o vidro rendem dois módulos.

## Evidências da versão final

- As 27 posições de condutor mantêm o ID 254 para o circuito e a mira. Para a malha de terreno, a planta informa o bloco de suporte. A geometria do fio é um lote separado que acompanha o corte e a reposição. Geradores, baterias e luzes continuam sendo aparelhos. A seleção ainda usa o bloco inteiro. Essa montagem especial pertence ao farol.
- Godot 4.8 Standard no Windows. O executável abriu sem janela. As 22 verificações de farol e moinho e as 79 da Brisa passaram no projeto e no pacote exportado. No projeto passaram energia (17 do núcleo, 28 de integração, 22 de fontes), inventário (348 itens e 231 receitas), IA, dano, fauna e eventos sonoros, Brocaço e Rota das Lanternas com recarga. As imagens foram obtidas no projeto de teste e no navegador. Sem avaliação humana do áudio.
- Os 94 testes Node passaram. O teste de uso `node web/tools/check-windmill.cjs <prefixo> --fios` cortou e reparou o fio no Edge e no WebKit. A variante `--farol` validou a alavanca, a parada, a persistência e o retorno do movimento. `check-horizon.cjs` atravessou a mudança de chunk em WebKit, inclusive com alcance de 256. `check-phone.cjs` passou com toque, rotação, inventário e recarga. Perfis descartáveis, sem abrir os saves do usuário.
- [Site do iPhone](https://cuboterra-015-iphone.blackauk8192.chatgpt.site) e [site do PC](https://cuboterra-015-pc.blackauk8192.chatgpt.site) na versão 10 com o mesmo HTML. 7.701.398 bytes e SHA-256 `52d34e7e5a48e4e34467f8ff73e026d7402da606cd7c2bda990b2050ea085451`. Veja também o [antes e depois do horizonte](REGRESSAO_0.1.5_RELEVO.md). A Web implementa o circuito do farol. A rede geral continua no Godot. Sem teste em iPhone físico ou LAN entre duas máquinas.

## Desempenho

Mesma [rota da Brisa](REGRESSAO_0.1.5_VISIBILIDADE.md) na RX 7600, Windows, 1920 × 1080, FOV 74, 16 chunks ativos, 64 px, sem limite de FPS. Até 65 segundos por rodada Godot e 50 no navegador, sem foco. Inverso da mediana de 150 intervalos no Godot ou 120 callbacks de requestAnimationFrame no Edge. Vulkan com ray query confirmada no log. Contagem de intervalos acima de 16,67 ms. Memória em MB decimais da área estática do Godot ou estimativa do heap JS, sem a VRAM. O teste não mede FPS sustentados ou a taxa apresentada no iPhone.

| Motor | Local | FPS mediano | P95 ms | Travadas | Pico ms | MB |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| OpenGL | Clareira | 343,2 | 4,779 | 1 | 31,012 | 753 |
| OpenGL | Campo | 251,6 | 9,243 | 1 | 17,877 | 780 |
| OpenGL | Mina | 322,3 | 6,669 | 1 | 18,001 | 933 |
| Vulkan RT | Clareira | 256,7 | 6,054 | 0 | 12,82 | 778 |
| Vulkan RT | Mina | 260,3 | 8,263 | 1 | 18,457 | 948 |
| Edge | Clareira | 312,5 | 4,40 | 0 | 6,00 | 97,4 |
| Edge | Píer | 322,6 | 5,00 | 0 | 5,70 | 97,4 |
| Edge | Mina | 666,7 | 2,60 | 0 | 3,30 | 97,4 |

A menor mediana desta rodada foi de 251,6 FPS no campo em OpenGL. Os quatro intervalos acima de 16,67 ms ocorreram no Godot. O maior foi de 31,012 ms na clareira. No Edge, as medianas na clareira e no píer foram menores que os 344,8 e 357,1 FPS da versão 8. A contagem de triângulos da vista vertical emulada caiu de 221.942 para 166.360. Na horizontal a 32 chunks passou de 260.448 para 307.110. Esses números variam com a câmera e o passe de reflexão. Nenhuma das amostras curtas garante 200 FPS sustentados.
