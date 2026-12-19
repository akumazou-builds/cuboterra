# Cuboterra 0.1.3.6 · multiplayer local

Base: fase anterior `15f61e7fb8121377464077c05693bc7e5f98d67b`.
Engine: Godot Standard 4.7.2. Trabalho na `dev/0.1.3.6`, sem
alterar `main` ou publicar executáveis.

## Criar uma sessão e voltar depois

1. Abra **Multiplayer local → Criar**. Escolha **Novo mundo LAN**
   ou um mundo LAN já salvo. A lotação conta o anfitrião: padrão
   de sete, configurável de 2 a 24. Acima de sete é experimental.
2. Para jogar na mesma rede, use o IPv4 privado que o Cuboterra
   mostra ao hospedar. Para jogar pelo Radmin VPN, todos entram
   na mesma rede privada e com senha no Radmin VPN. O anfitrião
   digita seu próprio IP `26.x.x.x` em **Criar**. Não é preciso
   instalar Radmin Server. [Ajuda oficial do Radmin VPN](https://www.radmin-vpn.com/br/help/).
3. Dentro do mundo, abra **Esc → Copiar convite individual**.
   Gere um convite separado para cada pessoa. Envie o código
   privadamente junto com o IPv4 e a porta **24570 TCP** (ou a
   porta escolhida). Cada pessoa cola o código em **Entrar**.
   Use a mesma versão de jogo em todos os computadores.

Se o firewall do Windows bloquear, permita apenas o jogo e a porta
TCP escolhida na interface/rede privada usada. Não desative o
firewall, não redirecione portas e não use uma sala Radmin pública.

## Construção e dados salvos

- Botão direito coloca uma tábua. Botão esquerdo recolhe tábuas
  colocadas nessa sala, sem minerar blocos naturais. Cada jogador
  começa com 64 tábuas. Só o host aceita ou recusa alterações,
  considerando distância, apoio, espaço e estoque. O alcance usa
  a última pose recebida e não equivale a física autoritativa.
- Só o anfitrião grava o mundo. A semente gera os chunks e o
  arquivo LAN aplica até 2.048 tábuas sobre o terreno. Uma
  transação atômica guarda a edição e o estoque juntos, antes
  de confirmar a ação. Os chunks sem edição são regenerados.
- O host guarda posições e estoques dos perfis. Na saída normal
  grava a posição recente; ao voltar, tenta usar a posição salva
  se estiver livre. Sessão abruptamente encerrada pode perder
  movimento após a última gravação. O convidado não recebe nem
  grava o save completo: guarda só sua identidade de convidado,
  necessária para voltar com o mesmo perfil.
- Não há inventário de Sobrevivência, combate, baús, crafting,
  criaturas sincronizadas nem serviço dedicado. Relógio e
  clima não são compartilhados. **Esc** não pausa os outros.
  Mundos solo e experimentos CBT2 continuam separados.

## Segurança e privacidade

A sessão jogável usa WebSocket sobre TLS (WSS). O convite inclui
o certificado público de confiança da sessão e um segredo
aleatório individual. Ele se vincula ao primeiro perfil que o
usa; outro perfil não pode reaproveitá-lo. A mesma pessoa pode
reentrar com ele até o host reabrir a sessão. O Cuboterra não
aceita conexão jogável sem convite nem faz downgrade para UDP.
O código não deve ser postado em público.

Não há conexão direta entre convidados nem distribuição de seus
IPs pelo jogo. A conexão direta usa o endereço do host, e o
host recebe o endereço de conexão de cada usuário. A lista da
VPN é externa ao jogo. TLS protege o tráfego em trânsito; não
protege de host malicioso ou computador comprometido. Use entre
pessoas de confiança. A porta de rede atende só o endereço
escolhido; não há escuta curinga, descoberta ou exposição pública.

## Verificação de regressão

Requer Linux, Godot 4.7.2, Bash e Python 3. Importe o projeto com
`godot --headless --editor --import`. Use perfis descartáveis e
não aponte as ferramentas para saves pessoais:

- `GODOT=/caminho/godot bash tools/check_lan_loopback.sh`:
  regressão do protótipo de dois processos, somente loopback.
- `OUT_DIR=$(mktemp -d /tmp/cuboterra-lan-seven.XXXXXX) GODOT=/caminho/godot bash tools/check_lan_seven.sh all`:
  regressão do protótipo em sete processos, somente loopback.
- `GODOT=/caminho/godot bash tools/check_lan_persistence.sh`:
  sessão WSS, construção, saída e reabertura.

## Resultados locais

- **WSS com sete jogadores: 175/175**, com 42 observações
  direcionais de movimento e orientação. Um convidado saiu e
  voltou sem duplicar avatares. Apenas o host teve um save
  LAN; os sete saves solo testemunha ficaram intactos.
  Repita o teste de sete acima com `SECURE_LAN=1`.
- **Persistência WSS: 78/78**. Os mesmos participantes retomaram
  construções, posição e estoque de tábuas após reiniciar o
  anfitrião. Um perfil novo entrou sem herdar o estado de outro.
- Um certificado que não correspondia ao convite foi recusado.
  Um segundo perfil também foi recusado quando tentou usar um
  convite que já pertencia a outro convidado.
- **Solo: 8/8** suítes. Catálogo estável com 303 itens
  Criativos e 210 receitas; nenhum ID nem save solo foi migrado.

Falta testar Radmin em dois Windows físicos, desempenho acima
de sete, falhas abruptas e latência em rede real. Testes headless
não validam imagem, áudio audível ou GPU.

## Administração local na fase 9

O anfitrião pode abrir o console local com T ou / e usar `/list` e `/kick <ID>`. IDs são temporários e não contêm endereços ou chaves. Uma expulsão mantém o perfil salvo e não revoga o convite; se não puder gravar a posição recente, mantém a conexão. Sem autoridade para convidados, novos RPCs ou mudança de protocolo. Validado em TLS loopback no Godot 4.8 Linux; não em Radmin ou Windows.

O anfitrião também pode usar `/stop` para salvar e fechar a sala. Mundos LAN persistentes com convite oferecem `/ban <ID>`, `/banlist` e `/pardon <código>`, vinculados a perfis autenticados no mundo, sem IP. O banimento e o perdão são comprometidos em armazenamento antes de alterar a conexão ou a admissão. Nunca apagam inventário ou posição. A gravação recusada não encerra a sessão nem desconecta pelo comando.

Como controle temporário, o anfitrião de uma sala segura pode usar `/ban-ip <IPv4>` e `/pardon-ip <IPv4>` com um endereço já conhecido. O jogo não o mostra no chat, no histórico ou em listagens. O bloqueio vale só até a sala fechar e pode afetar vários visitantes no mesmo endereço. Não substitui a moderação persistente por perfil.

Clientes compatíveis podem usar `/msg` (ou `/tell` e `/w`) por um subprotocolo TLS opcional. O anfitrião retransmite o texto; não é sigilo de ponta a ponta entre convidados. Clientes antigos que não negociam o subprotocolo mantêm o acesso original sem mensagens. O anfitrião pode usar `/setidletimeout` para desconectar convidados inativos após checkpoint nativo; padrão 0 (desligado) e volta ao padrão ao reabrir. Movimentos, giros horizontais e construções confirmadas reiniciam o temporizador; heartbeats e texto não. Se não salvar, o jogador fica conectado, sem tentativas repetidas.
