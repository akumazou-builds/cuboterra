# Cuboterra 0.1.5 · Farol da Sakura e pás individuais

31/12/2026 · Branch local dev/0.1.5 sobre 3de3f4c. O manifesto do pacote traz a revisão final e os hashes. Testes automatizados em perfis temporários na seed 121126.

## Como reproduzir

1. Crie um mundo de teste no Mundo Vivo. No Criativo, use Alt + L no Windows ou L na Web. No celular, abra Viagens e escolha Farol da Sakura. Passe pelas duas turbinas e procure a alavanca do lado esquerdo da entrada. A escada de madeira sobe pela parte central da torre.
2. Acione a chave. A linha tem 34 módulos. A energia das duas turbinas passa por duas baterias de 12 unidades e pela chave até as três lâmpadas. A lâmpada da lente também alimenta o motor. Uma volta leva 12 segundos. A luz pode chegar a 66 blocos. Pilares e paredes interrompem o facho enquanto a lente passa por eles. A chave aberta separa a reserva das luzes.
3. Para interromper só o topo, retire o cabo em (78, 73, 33). Confira a luz da entrada e a lente. Reponha um módulo no vão. A bancada produz dois módulos com um lingote de cobre, vidro e um lingote de ferro, de cima para baixo no Godot.
4. Para obter **uma** pá na bancada do Godot, coloque duas tábuas na linha de cima, um graveto e outra tábua na segunda linha e um lingote de cobre sob o graveto. A Web usa os mesmos ingredientes pela lista de receitas. O item 439 tem pilha de oito.
5. Use a face lateral de um bloco alto, por exemplo (8, 77, 7) voltado para +Z na área de teste. Reserve o disco de giro no plano imediatamente à frente. Clique ou toque uma vez por pá. Feche com três, reabra e instale a quarta. Tente uma quinta e confira o inventário. Retire uma com a mão vazia usando agachar e botão direito no Godot ou Usar na Web. Verifique se o apoio permanece intacto.

## Resultados

- Godot 4.8 Standard, Windows. Importação e exportação sem erros. As 19 verificações de moinho e farol passaram. A bancada entregou uma pá. Uma obstrução não consumiu o item. Três pás ficaram paradas após reabrir e a quarta iniciou o giro. A quinta foi recusada. Remover uma pá e romper o suporte liberaram a área. A posição da chave persistiu. Cortar o condutor apagou só o alto e recolocá-lo religou o refletor.
- O Windows exportado abriu em modo sem janela. Os scripts de moinho e farol e da Brisa rodaram novamente sobre o pacote embutido no executável e passaram nas 19 e 79 verificações, respectivamente. As capturas são das cópias gráficas de teste do projeto e dos navegadores.
- Energia passou em 17 verificações do núcleo, 28 de integração e 22 de fontes. A regressão da Brisa passou em 79 casos. Catálogo com 348 itens e 231 receitas. Brocaço passou em 41 casos. IA, ataques, fauna, montarias e eventos de som passaram em 80 verificações. A Rota das Lanternas passou em 44, incluindo recarga. Sem escuta humana do áudio.
- A Web passou nos 90 testes Node. A geração foi conferida em biomas de 32 e 64 chunks, com obstrução das turbinas, esgotamento das baterias, corte do fio e reconexão. Foram testadas as quatro faces horizontais do suporte, devolução, peças do Criativo e registros antigos. A casa da Vila das Flores passou na regressão da Web.
- Edge e WebKit emulado passaram na montagem, recarga com três pás, quinto uso, retirada, reposição, alavanca, imobilização do motor, persistência e religamento. Os dois registraram alcance de 66 blocos entre pilares. O teste de toque geral passou em retrato e paisagem. No Edge, F3 + A preservou a localização e o item.
- Arquivos testados por `node web/build.mjs`, `node --test web/tests/*.test.mjs`, `node web/tools/check-windmill.cjs <prefixo>`, a mesma chamada com `--farol` depois do prefixo, `check-phone.cjs` e `check-visibility.cjs`. Os testes Godot usam perfis temporários com APPDATA e LOCALAPPDATA próprios e os scripts `tools/check_*.gd`.
- Os sites [iPhone](https://cuboterra-015-iphone.blackauk8192.chatgpt.site) e [PC](https://cuboterra-015-pc.blackauk8192.chatgpt.site) receberam a versão 8. O HTML dentro dos dois pacotes publicados confere com as duas páginas locais. São 7.670.701 bytes e SHA-256 `d2c209a90127a12f513e8116fa3fa8a49285f28f17d70978cc436357d241f133`.

## Desempenho

Windows, RX 7600, resolução 1920 × 1080, FOV 74, raio de 16 chunks, texturas de 64 px e sem limite de quadros. Sessões gráficas separadas, ocultas e sem foco. Limite de 65 s no Godot e 50 s por navegador. A referência Brisa foi tomada dos registros da [mesma rota de visibilidade](REGRESSAO_0.1.5_VISIBILIDADE.md). A geometria das duas versões difere. A rota mede o jogo e não isola o custo da torre.

No Godot, 150 intervalos por ponto, MSAA 2× e captura do mouse desativada na cópia de teste. A clareira e o campo compartilham as coordenadas (8.5, 65.001, 11.5) com orientações distintas. A mina fica em (−52.5, 32.001, −11.5). Vulkan fez a rota curta com ray query de hardware confirmada no log. O cone da lanterna é um efeito de transparência com iluminação do terreno e teste de obstrução no eixo. No Edge, 120 intervalos de requestAnimationFrame por ponto, na ordem R, P e G. Os intervalos do navegador medem callbacks, sem confirmar FPS no monitor.

FPS é o inverso do intervalo mediano. P95 e pico em milissegundos. Travadas contam intervalos acima de 16,67 ms. Memória em MB decimais, estática do motor ou heap JavaScript estimado, sem medir toda a RAM do processo ou a VRAM.

| Motor | Versão | Ponto | FPS mediano | P95 | Travadas | Pico | MB |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| OpenGL | Brisa | Clareira | 288,9 | 6,191 | 0 | 11,908 | 751 |
| OpenGL | Farol | Clareira | 335,9 | 5,175 | 0 | 13,602 | 753 |
| OpenGL | Brisa | Campo | 172,9 | 10,434 | 2 | 29,775 | 765 |
| OpenGL | Farol | Campo | 254,1 | 8,832 | 1 | 20,605 | 780 |
| OpenGL | Brisa | Mina | 328,4 | 7,209 | 1 | 20,594 | 916 |
| OpenGL | Farol | Mina | 325,8 | 5,899 | 0 | 16,638 | 932 |
| Vulkan RT | Brisa | Clareira | 266,4 | 5,539 | 0 | 14,657 | 764 |
| Vulkan RT | Farol | Clareira | 257,7 | 5,718 | 0 | 12,964 | 778 |
| Vulkan RT | Brisa | Mina | 270,1 | 6,599 | 0 | 14,631 | 919 |
| Vulkan RT | Farol | Mina | 252,0 | 7,358 | 1 | 30,384 | 948 |
| Edge | Brisa | Clareira | 384,6 | 3,80 | 0 | 4,80 | 81,4 |
| Edge | Farol | Clareira | 344,8 | 3,90 | 0 | 4,80 | 97,4 |
| Edge | Brisa | Píer | 384,6 | 3,90 | 0 | 4,50 | 81,4 |
| Edge | Farol | Píer | 357,1 | 4,20 | 0 | 5,80 | 97,4 |
| Edge | Brisa | Mina | 1000,0 | 1,10 | 0 | 1,40 | 81,4 |
| Edge | Farol | Mina | 833,3 | 1,30 | 0 | 1,90 | 97,4 |

Todas as medianas ficaram acima de 200 nesta amostra curta. Houve duas travadas no Godot. A mina em Vulkan ficou abaixo da Brisa, com pico de 30,384 ms. No Edge a mediana caiu nos três pontos e o heap medido cresceu 16 MB. Não há garantia de 200 FPS sustentados.

## Limites

O Godot usa a rede elétrica solo, com clima regional. A Web simula a planta elétrica da torre e suas conexões, com produção de 3 ou 5 por turbina descoberta. Não há editor de redes gerais no navegador. A oclusão no eixo do feixe pode deixar passar luz pelas bordas. A simulação depende da região carregada. Chunks antigos persistidos pelo Godot não recebem a torre nova automaticamente. O ID 439 solto passa a ser uma pá. O limite é de 64 instalações por mundo. Sem LAN em dois PCs, Safari físico ou sessão longa de campanha nesta entrega.
