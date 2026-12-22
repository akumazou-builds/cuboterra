# Mundo Vivo · validação da base 0.1.4

## Rodada com a Vila das Flores

O gerador com a vila coincidiu nos 797 chunks da semente 121126 com raio 16. Os dois motores leem as mesmas casas, 15 ofertas e 15 falas. As rotinas dos moradores, os modelos e o inventário diferem entre os motores. Na edição web, a movimentação dos comerciantes se limita ao posto. Estoque, saldo e edições são temporários.

Repeti em Vulkan as duas vistas da medição original abaixo, com a vila e a fauna ativas. Foram 168 quadros por amostra, após o carregamento, em depuração. A rodada precedeu os ajustes finais de texto e interação.

| Vista | Sombras por raios | FPS | P95 do quadro | Mediana da GPU |
|---|---|---:|---:|---:|
| Clareira | Desligadas | 259,9 | 5,12 ms | 0,91 ms |
| Clareira | Ligadas | 252,9 | 5,41 ms | 1,37 ms |
| Aérea | Desligadas | 265,5 | 4,89 ms | 1,60 ms |
| Aérea | Ligadas | 259,8 | 5,14 ms | 1,82 ms |

A medição é de câmera fixa. A maior parte dos blocos na vista aérea fica além dos 40 blocos de alcance das sombras. A medição na clareira é a referência para o custo desse efeito.

## Verificação da feira e dos idiomas

A sessão gráfica do Godot comprou duas vezes com Iara. A do Edge fez o mesmo com Luma e selecionou as flores com B. Nos dois casos, em espanhol, o saldo passou de dois minérios de cobre para zero e o comerciante liberou a oferta especial. O teste `tools/check_market.gd` cobre também a recusa por falta de saldo e espaço, o último espaço liberado pelo pagamento, a reposição diária e a leitura do estoque após a serialização. O teste de localização passou em 23 verificações e o de idiomas em partida em 22. Os 342 nomes consultados tinham entrada no catálogo.

A busca de funções iguais entre os scripts de jogo comparou corpos completos de quatro ou mais linhas úteis, ignorando comentários de linha e espaços nas margens. Não encontrou repetição literal nesse conjunto. A busca não detecta duas implementações diferentes com o mesmo efeito.

Ao usar uma bancada com o minério inicial na mão, manter o botão direito pressionado podia colocar o bloco na frente da bancada, mudar o alvo e impedir o próximo golpe. A primeira rodada de `tools/check_ai_audio.gd` acusou seis falhas. O controle passou a reservar a interação enquanto o botão fica pressionado. A repetição com as verificações extras de saldo e alvo teve zero falhas, inclusive na abertura da mochila com os alforjes. O teste capturou sinal PCM pelo driver de teste.

## Terreno

O gerador GDScript reproduziu os 797 chunks no disco de raio 16 centrado em (0,0), seed 121126. Comparação por chunk dos bytes de blocos, topo, solo e limite das encostas com a saída do Node. Dezoito amostras de regressão, inclusive outras sementes, estão em `tools/check_living_terrain.gd`. O teste `tools/check_living_volume.gd` cobre 12 alturas de edição, colisão, teto, base, persistência e recarga de iluminação. Para executar, use Godot 4.8 com `--headless --script res://tools/check_living_volume.gd`.

A cena usa 16 chunks ativos. A névoa da web cobre o horizonte a 248 blocos. O gerador de reserva mantém páginas de 256 blocos, inclusive as diagonais para giros, sem preparar milhares de blocos atrás da névoa. O alcance da simulação permanece independente.

## Renderização real no Windows antes da vila

Godot 4.8 em depuração, RX 7600, 1920 × 1080, MSAA 4×, FOV 74°, 16 chunks, shader 2, sem VSync ou limite de FPS, câmera parada após carregar. Perfis descartáveis, janela fora da tela, 168 quadros por amostra. Clareira em (8,5 / 65 / 11,5), voo em (8,5 / 128 / 8,5). O tempo do dia foi congelado em 0,386. A simulação continuou ativa.

| Renderizador | Clareira · FPS | Voo · FPS | Voo · P95 do quadro | Voo · mediana da GPU |
|---|---:|---:|---:|---:|
| OpenGL | 344,6 | 310,8 | 4,19 ms | 1,82 ms |
| Vulkan | 290,3 | 299,3 | 3,72 ms | 1,61 ms |
| Vulkan com sombras solares | 262,1 | 281,5 | 4,25 ms | 1,84 ms |

O efeito de hardware realizou consultas de raio sobre 122 malhas na clareira e 56 durante o voo. Acima de 40 blocos de distância da câmera a contribuição é zero. A medição aérea, portanto, inclui a preparação do efeito com pouco trabalho de interseção. O teste na clareira mostra melhor o custo das sombras.

A comparação isolada dos lotes no terreno anterior usou o mesmo ponto de referência da 0.1.3.9 e FOV 109°. Na vista fixa, 115,2 → 217,2 FPS e 1.229 → 718 chamadas de desenho na mediana. Com giro, 123,3 → 231,3 FPS. Esse cenário usou outra paisagem e outro horizonte.

As medições são curtas. Não demonstram 200 FPS sustentados enquanto o mundo carrega, nem equivalência visual pixel a pixel. As capturas dos quatro locais e da noite foram inspecionadas. A experiência com áudio e a exploração contínua ainda precisam de uma partida humana.
