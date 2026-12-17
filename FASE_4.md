# Cuboterra 0.1.3.4 · fase 4 de 9

Primeira integração na dev/0.1.3.4 a partir de b517b34. O plano de nove fases permanece em ROADMAP.md. A fase foi encerrada nos fontes. A próxima etapa é a 0.1.3.5, dedicada a cavernas, dungeons e progressão de chefes.

## Personagem

O perfil ativo fica em user://personagem.cfg. A edição usa um rascunho e salva ao aplicar. A imagem de 256 × 256 usa oito peças de 32 × 32 na linha superior, em ordem de rosto, pele, mangas, túnica, calça, botas, cabelo e luvas. Os demais pixels estão reservados. O editor importa PNG de até 1 MiB. A pintura pode ser desfeita em até 24 passos.

A prévia renderiza sob demanda. O jogador mantém uma textura separada do atlas do mundo. A edição atual inclui sete canais de cor, seis cortes contando o raspado, quatro opções de barba contando o rosto liso, luvas de couro, seis peças de tronco e doze estilos. O capacete esconde o cabelo. O perfil não altera atributos nem cria itens.

## Fauna e habitantes

A aparência nasce da semente, espécie e posição inicial quando não há dados salvos. Animais persistentes usam coat e, nos equinos, também mane e markings opcionais. O sorteio de pelagem dos filhotes reserva 45% para cada progenitor e 10% para outra opção quando disponível. A carga continua em cargo. O cache agrupa superfícies por pivô e tipo de material. Na comparação estrutural, o cavalo selado passou de 53 para 13 nós MeshInstance3D, a vaca de 26 para 11 e a ovelha de 20 para 8.

As cores dos guardas derivam da semente e da região. Os detalhes de profissão são incorporados às malhas existentes. Os perfis preservam a sequência de sorteio de atributos.

## Animações · 00924ee

O rosto usa duas imagens auxiliares no atlas local durante o jogo, preparadas ao aplicar a skin. As piscadas trocam malhas compartilhadas, sem recompor a textura por quadro. A pintura nos olhos tem prioridade. A pose usa o quadril como referência e acompanha o assento visual do cavalo, pônei ou barco sem deslocar a origem da mira.

A fauna usa a atualização individual já existente. Até 16 blocos, os detalhes acompanham a física. Entre 16 e 32 blocos, são limitados a 15 Hz. Acima disso, são suspensos, preservando a locomoção. Com as articulações extras, o cavalo selado usa 13 nós de malha, o sem sela usa 12, Ness usa 6 e o esquilo usa 8, incluindo a noz que fica oculta quando não está sendo transportada.

## Crawl e perfis

A rotação do corpo leva o eixo do tronco à horizontal. A cadência responde à velocidade. Os cotovelos e joelhos reutilizam malhas segmentadas com as coordenadas da skin. Em terra, a manga e a calça voltam a usar as peças inteiras. O retrato usa a postura normal. A mira, o deslocamento e a colisão continuam independentes da animação.

A biblioteca em user://perfis_cuboterra.dat guarda até 48 perfis. As alterações na biblioteca são gravadas separadamente do perfil ativo.

## Testes preliminares

Linux, Godot 4.8 stable, headless, diretórios descartáveis. Execute cada script isoladamente com XDG_DATA_HOME apontando para uma nova pasta vazia. Exemplo de comando para a vila da semente 1557406479.

```sh
XDG_DATA_HOME=$(mktemp -d) godot --headless --script tools/check_skins.gd
```

| Script em tools | Resultado |
|---|---|
| check_swim.gd | 13 passaram, incluindo seis pernadas e retorno em terra |
| check_skin_library.gd | 10 passaram |
| check_player_motion.gd | 24 passaram |
| check_fauna_motion.gd | 10 passaram |
| check_skins.gd | 13 verificações passaram |
| check_fauna_appearance.gd | 15 passaram, com 51 variantes em dez formas |
| check_livery.gd | 8 passaram |
| check_ai_audio.gd | 76 passaram |
| check_phase3.gd | 50 passaram |
| check_release.gd | 297 entradas no Criativo e zero falhas |
| check_phase2.gd | 68 passaram e 10 falharam também na base da fase 3 |

## Melhorias adiadas e validações pendentes

Ampliar o catálogo de rosto, cabelo, acessórios e vestuário. Desenvolver ferramentas de grade, zoom e paleta. Revisar movimentos e expressões de jogadores e animais com medições por distância. Conferir a migração em cópias de mundos existentes e investigar as falhas registradas em KNOWN_ISSUES.md.

A engine de destino continua Godot Standard 4.7.2. Falta validação gráfica no i3 com GPU integrada. Repetir tools/bench_render.gd com --village --capture --verify-sides em ambas as revisões e medir também a travessia em duas câmeras. A meta de 300 FPS exige 3,33 ms por quadro completo. Preservar o limite de 4 GB, a distância, a qualidade gráfica e a simulação local.
