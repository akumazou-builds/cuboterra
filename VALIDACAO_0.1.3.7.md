# Cuboterra 0.1.3.7 · bateria de 600 cenários

O teste usou Godot Standard 4.7.2 no Linux, em modo headless, com mundos e
perfis descartáveis. Foram seis frentes de cem cenários com apoio de seis
agentes e coordenação e integração separadas. As condições foram variadas
nas matrizes. Não contamos assertivas individuais ou repetições como novos
cenários. São ensaios automatizados de partes do jogo, **não 600 campanhas
nem 600 sessões manuais**.

| Frente | Cenários | O que foi exercitado |
| --- | ---: | --- |
| Inventário | 100 | 50 eventos de roda sobre itens da lista, 25 transferências com clique esquerdo, 25 divisões de pilha com clique direito |
| Movimento, água e clima | 100 | 25 de locomoção, 25 de salto, 25 de nado/margem e 25 de clima em regiões e sementes distintas |
| Energia e oficina | 100 | 56 lotes de produção, 24 débitos de energia com bancos variados e 20 fabricações/transmutações |
| Saves e perfis | 100 | 24 criações/reaberturas, 16 manifestos/backups, 28 registros de LAN, 16 chunks CBT1/CBT2 e 16 perfis |
| Terreno e horizonte | 100 | 40 gerações em ordem inversa, 24 comparações de horizonte, 32 gravações/reaberturas e 4 rotas de streaming em cena |
| Chefes e cavernas | 100 | 84 confrontos controlados, 15 rotas/ensaios em cena, geração ou reabertura e um teste de colocação de bloco no corpo de chefe |

Na primeira passagem, 548 cenários passaram e 52 reproduziram três defeitos.
Os casos que falharam passaram nos retestes após as correções; os 600 não foram
reexecutados juntos no mesmo commit.

Separadamente, passaram dois cenários LAN em loopback: UDP com dois processos
e WSS com persistência após reiniciar o anfitrião. Isso não valida Radmin nem
dois computadores físicos.

## Falhas reproduzidas e corrigidas

1. **A roda do mouse pegava itens no Criativo.** O slot tratava a roda como
   clique e a lista nem rolava. Os 50 cenários de roda falhavam na base e
   passaram após a correção. Os botões esquerdo e direito mantiveram o
   comportamento anterior.
2. **Uma configuração de luvas com tipo incorreto interrompia a leitura do
   perfil.** Agora o valor inválido usa o padrão sem apagar o restante.
3. **Era possível colocar pedra no corpo da Dona Brota invocada.** Agora um
   chefe vivo bloqueia a colocação, preservando a troca intencional do chefe
   de treino por outro ovo.

## Acabamento dos ovos

Os sete ovos reutilizam a grade lógica dos ovos antigos: blocos de 2×2 px,
mesma silhueta, contorno e sombreado lateral, com cores e marcas internas
próprias. IDs 422–428 e regras de invocação não foram alterados. O teste
compara cada pixel do recorte, checa os ícones e a malha usada na mão.

## Regressões na árvore

Use um perfil descartável em `/tmp` para rodar os testes de Godot abaixo
(`XDG_DATA_HOME` e `XDG_CONFIG_HOME`). Não rode com seus saves normais.

- `tools/check_inventory_scroll.gd`: roda e cliques na interface real.
- `tools/check_boss_egg_style.gd`: recorte, contraste e grade dos sete ovos.
- `tools/check_boss_eggs.gd`: invocação por clique, combate, bloqueio de
  construção no corpo e isolamento da campanha.
- `tools/check_skins.gd`: perfil válido e leitura segura de valor inválido.

Os ensaios não garantem ausência de bugs e não medem renderização, áudio,
FPS, scroll físico de trackpad nem jogabilidade manual em Windows.
