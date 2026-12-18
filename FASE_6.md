# Cuboterra 0.1.3.6 · multiplayer local

Base: `15f61e7fb8121377464077c05693bc7e5f98d67b` em
`dev/0.1.3.5`. Godot Standard 4.7.2. A fase 6 começa na
`dev/0.1.3.6`; nenhuma alteração na `main` ou exportação.

## Primeiro recorte: explorar juntos

O menu **Multiplayer local** abre uma sessão LAN de dois jogadores
(um anfitrião e um convidado) em um mundo novo e separado. Num
mesmo computador, duas instâncias podem se conectar a
`127.0.0.1`; para dois computadores, usem o IPv4 privado exibido
ao hospedar e a mesma porta (padrão 24570 UDP). A semente vem do
anfitrião. Não é tela dividida, descoberta de servidores, serviço
público ou multiplayer pela internet. Não habilite redirecionamento de
portas no roteador.

Neste recorte, apenas a posição e a orientação dos avatares são
compartilhadas. O terreno-base usa a mesma geração. Não há edição
cooperativa, combate, contêiner compartilhado, sincronização de mobs
nem progresso persistente dos participantes. O convidado não envia
inventário, dano, comandos ou dados de save. O anfitrião valida o
protocolo e as poses antes de retransmiti-las. Os avatares remotos
são representações visuais, sem contato físico ou interação.
Uma sessão aberta não lê nem regrava os mundos comuns ou trials CBT2.
O perfil local guarda apenas o sandbox isolado em CBT1. O modo não
limpa automaticamente as pastas descartáveis ao sair. A iluminação
e o relógio no céu não são sincronizados. No jogo, **Esc** aparece
como menu local e não pausa o outro participante; o anfitrião pode
consultar ali o IP e a porta.

## Repetir a verificação no Linux

Use Godot 4.7.2, Python 3 e Bash. Primeiro importe o projeto com
`godot --headless --editor --import` e depois rode
`GODOT=/caminho/para/godot bash tools/check_lan_loopback.sh`.
O teste usa UDP em 127.0.0.1, dois processos e dois perfis descartáveis.
Confere a lista de mundos, as poses produzidas com os controles,
a reentrada, a saída do anfitrião e os hashes de saves normais.
Isso não substitui o teste em máquinas distintas, ou em janela
com áudio e GPU, nem confirma recuperação após uma queda abrupta.

## Resultado do primeiro recorte

- **Loopback: 45/45**. Anfitrião e convidado, em processos e
  perfis diferentes, moveram seus jogadores pelos controles e
  receberam posição e orientação do outro. A saída removeu o
  avatar, a reentrada não duplicou o nó e fechar o anfitrião
  devolveu o cliente ao menu. Os quatro arquivos de cada mundo
  solo testemunha ficaram byte a byte iguais.
- **Solo: 8/8** no gate de fontes da fase 5, 303 IDs no Criativo
  e 210 receitas, sem novos IDs ou migração.
- **Protocolos diferentes:** em um ensaio de transporte separado,
  um cliente incompatível foi recusado e o anfitrião aceitou
  outro compatível no mesmo endereço e porta.

## Próximos recortes

- Ações de bloco propostas pelo convidado e aplicadas pelo
  anfitrião, com validação de distância e edição no mundo correto.
- Estado inicial e deltas de chunks editados, com retomada e
  resolução de desconexão sem perder alterações do anfitrião.
- Inventário, combate e criaturas sob autoridade do anfitrião,
  só depois da sincronização de terreno e de uma prova de regressão.
- Teste gráfico em duas máquinas reais na mesma LAN e nas duas
  câmeras; não inferir rede física, desempenho ou Firewall do Windows
  a partir de um ensaio de loopback em Linux.
