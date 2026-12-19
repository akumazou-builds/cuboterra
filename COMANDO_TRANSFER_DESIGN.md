# /transfer: troca LAN com consentimento

Disponível para visitantes de uma sessão LAN segura do Cuboterra. Entre primeiro
na sala de destino pelo acesso normal com seu convite individual e depois saia.
Já como visitante na sala de origem, digite apenas `/transfer` e confirme o endereço,
a porta e o convite original na janela privada. Esc cancela enquanto a troca estiver pendente. Os dois servidores precisam ter
a versão compatível. O anfitrião não pode redirecionar convidados.

## Fluxo e privacidade

1. Abrir desde o chat não conecta nem altera saves. A janela mascara o convite.
   Endereço e convite não entram no histórico, nas mensagens ou no save.
2. Depois do consentimento, o cliente reutiliza a identidade **já usada pelo
   acesso LAN normal**, sem criar outro perfil nem enviá-la à sala de origem.
   O convite autentica o servidor de destino no TLS; o perfil deve já estar
   vinculado ao convite nesse destino e passar pela lista de acesso e banimentos.
3. A reserva temporária ocupa só uma vaga pendente. O destino não vincula outro
   perfil nem publica a presença durante a reserva. A sala de origem continua
   ativa enquanto o cliente prepara a cena de destino.
4. Após a oferta final válida, o cliente reaproveita a mesma conexão já aceita
   e abre a cena nova. Não reconecta nem reenvia o convite. Uma recusa antes
   da adoção mantém a sala antiga. A origem não envia ao destino itens nem
   estado do mundo. Os hosts ainda podem reconhecer o perfil normal de LAN
   como em um acesso manual; este fluxo não oferece anonimato entre servidores.

## Escopo

Não é o protocolo do Minecraft. Não permite transferir hóspedes remotamente,
pular o primeiro acesso manual, entrar com convite ainda sem vínculo ou mover
inventário e progresso. Use o mesmo convite enquanto a sala de destino estiver
ativa. Fechar a sala pode exigir novo convite e novo primeiro acesso manual.

A sala criada por `/publish` não participa de `/transfer`. O cliente entra
com convite pela tela LAN normal. Recebe configurações de geração e chunks CBT1,
sem receber o manifesto bruto, o inventário, os dados do jogador ou as entidades.
O conjunto é limitado e não suporta alterações manuais de bioma.

## Matriz mínima de QA

| Cenário | Resultado exigido |
|---|---|
| Abrir, cancelar ou recusar antes de Autorizar | Zero conexão, save ou alteração de identidade; origem jogável. |
| Confirmar convite válido de destino compatível | TLS com o certificado confirmado; oferta válida antes de fechar a origem; sem transferir dados do mundo. |
| Destino antigo, fora da política de rede, certificado diferente, convite inválido/expirado, sala cheia ou timeout | Falha clara; origem continua jogável, sem reserva órfã. |
| Perfil banido, não permitido, já conectado ou não reconhecido | Recusa mesmo com convite válido; nenhuma identidade automática ou alteração de moderação. |
| Origem fechar durante pré-admissão, destino expirar ou chegar resposta tardia | Sem troca de cena, vínculo de convite, roster de destino ou gravação de perfil pela tentativa. |
| Trocas repetidas e tentativa do anfitrião de redirecionar visitantes | Uma troca por consentimento; sessão de destino rejeita reserva antiga e não existe redirecionamento forçado. |
| Digitar, falhar, entrar e sair | Convite e identificadores internos ausentes do chat, histórico, diagnóstico e mensagens dos demais jogadores. |
