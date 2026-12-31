# Horizonte em blocos · Web e iPhone

Base de7f521. A foto mostrava a montanha virando uma rampa sem textura além dos chunks ativos. Reproduzido no WebKit com a posição (102.5, 61.62, 19.5), rotação (−0.61, 0.085), seed 121126 e horizonte de 32 chunks. A edição Web da Brisa foi aberta no Edge com essa mesma vista e os 797 chunks originais. O WebKit usou 113 chunks. Os testes não abriram perfis reais do jogador.

## Resultado

O terreno próximo continua com a geração da seed. O worker substituiu o plano inclinado por retângulos horizontais e verticais, com textura de cada bloco, degraus nas laterais e árvores nas coordenadas da floresta. Os topos coplanares são unidos. As faces são instanciadas, com 16 bytes de dados por face. A câmera e o reflexo descartam setores fora da vista. O horizonte é visual e não ativa simulação, física ou salvamento extra.

O WebKit emulado na vista vertical passou de 221.942 triângulos na versão 8 para 166.358. A primeira tentativa em voxels antes do descarte por setor usou 412.380. Na horizontal, com 32 chunks de horizonte, o custo passou de 260.448 para 307.108. Com 256 passou de 520.464 para 451.722. Esses contadores são do quadro amostrado e incluem o jogo todo. O reflexo da água é atualizado em intervalos e pode alterar as contagens.

## Verificações

- `node web/build.mjs` gerou dois HTML idênticos de 7.673.993 bytes. SHA-256 1cfd7e85c5cd79b7bcea75c3cc6ad1ca69cba9a546c662382ffedb62e3b6d0fa.
- `node --test web/tests/*.test.mjs` passou nos 93 testes. A amostra de 2.397 colunas da encosta foi conferida contra a altura e o tipo de superfície. O chunk do cume foi conferido com duas origens em biomas de 32 e 64 chunks. Veios na rocha só aparecem ao carregar o chunk completo. O teste de alcance e memória das faces cobre a distância de 256 chunks na seed de demonstração.
- `node web/tools/check-horizon.cjs <prefixo>` em WebKit e com `--desktop` no Edge. A travessia com direcional e teclado cruzou X=112. Conferidos 32 e 256 chunks, manutenção do item, número de chunks e ausência de erros de página e shader. `check-phone.cjs` passou em retrato e paisagem com inventário, preferências, recarga e guia.
- `check-visibility.cjs` no Edge com RX 7600, 1920 × 1080, FOV 74, 16 chunks ativos, 64 px, sem limite, janelas ocultas com até 50 segundos por execução. Cada ponto tem 120 intervalos de requestAnimationFrame. F3 + A passou. A referência Brisa é a [rota alinhada](REGRESSAO_0.1.5_VISIBILIDADE.md). Sem mudança no Godot nesta etapa.

| Ponto | Brisa FPS | v8 FPS | Horizonte FPS | P95 ms | Pico ms | Acima de 16,67 ms | Heap MB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Clareira | 384,6 | 344,8 | 322,6 | 4,40 | 5,40 | 0 | 97,4 |
| Píer | 384,6 | 357,1 | 322,6 | 4,10 | 5,70 | 0 | 97,4 |
| Mina | 1000,0 | 833,3 | 833,3 | 1,30 | 1,90 | 0 | 97,4 |

Os FPS são calculados pelo intervalo mediano entre callbacks. A nova geometria custou tempo no Edge na clareira e no píer. São medidas curtas. O heap estimado exclui a VRAM. Sem medição de Safari físico. As copas e a largura dos degraus à distância são simplificadas.
