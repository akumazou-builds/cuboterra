# /transfer: troca LAN com consentimento (proposta)

Não implementado. Proposta para **visitantes** de uma sessão LAN segura do Cuboterra. Não reproduz o protocolo do Minecraft, não migra personagens ou saves e não permite que um host redirecione automaticamente seus convidados.

## Protótipo validado nos fontes

O caminho experimental roda apenas quando a próxima abertura da sala opta
explicitamente pelo subprotocolo de teste. O fluxo normal do menu não o ativa.
Dois hosts Godot reais e um convidado exercitam a reserva sem alterar o roster,
o convite ou o save, o cancelamento e um único commit autenticado. A admissão
não troca a cena ou o transporte ativo do Cuboterra; faltam essa integração e
a seleção local do vínculo de identidade do destino. Não aparece no chat.

Em paralelo, o protótipo de publicação lê um snapshot CBT1 pequeno
(até 256 chunks salvos e 8 MiB compactados) e instala seus blocos na base RAM
sem criar um save no convidado. O teste cobre parede e abertura em divisa,
inclusive após recarga dos chunks. Não há envio do snapshot pela rede, cópia
aplicada de dados do personagem ao convidado, compartilhamento de entidades interativas,
nem suporte a alterações manuais de bioma neste caminho.

## Estado e sequência

1. **Consentir sem iniciar conexão.** O comando abre uma janela local, sem URL, IP ou convite no histórico de `scripts/ui/command_chat.gd`. O visitante informa o destino LAN/Radmin e o convite recebido por um canal de confiança. A janela exibe o endereço e a porta confirmados e a impressão digital do certificado do convite. Validar formato, porta e política de rede local antes de habilitar a confirmação. Cancelar não toca no transporte, em disco ou em outra máquina.
2. **Pré-admitir sem largar a origem.** Depois da confirmação, criar um segundo transporte temporário, separado do `SceneMultiplayer` ativo usado por `scripts/network/lan_session.gd`. Reutilizar o convite CUB6 e a validação TLS de `scripts/network/lan_tls.gd`; sem conexões legadas sem TLS, redirecionamentos ou fallback. Negociar suporte explícito dos dois lados. No destino, reservar uma vaga curta e validar convite, identidade e moderação sem vinculá-los, publicar presença ou inicializar o save. O pedido normal `_rpc_hello` não serve para essa fase: ele altera o vínculo do convite e o roster antes de `_rpc_offer`.
3. **Confirmar e trocar.** O destino revalida a reserva e só efetiva a admissão quando estiver pronto para entregar a oferta autenticada. `scripts/core/game_manager.gd` coordena a transição única, protege contra callbacks atrasados e fecha a origem apenas depois da oferta validada e da preparação local da cena de destino. `scripts/core/game_world.gd` troca a vinculação do mundo ao transporte. O avanço normal em cada servidor continua sob sua autoridade; nenhum inventário, estado de jogador ou dado do mundo original é enviado ao destino. Se o destino rejeitar, cair ou expirar antes da troca, descartar o transporte temporário e continuar jogando na origem. Após a troca, uma queda no destino segue o tratamento de desconexão normal.

## Identidade e propriedade

A origem mantém seu transporte, perfis e saves. O destino controla reserva, convite, perfil e admissão. O cliente guarda por sessão o destino exato confirmado, o certificado, a reserva e o estado de consentimento; não persiste o convite. Para transferir, usar apenas uma identidade de visitante **estável, já vinculada e explicitamente confirmada pelo anfitrião para aquele destino**, mantida separadamente da origem. Não enviar a identidade global de `_load_or_create_identity()`, criar outra automaticamente nem tratar identidade desconhecida como liberada. Entrada inicial ou troca de chave passa pelo anfitrião e preserva a decisão de moderação do perfil existente, inclusive banimento e lista de permissão. Se não houver um vínculo conhecido e validado, recusar a transferência e orientar a entrada explícita no lobby. Não usar apenas o IP ou o certificado transitório de uma sessão como identidade durável do mundo.

## Matriz mínima de QA

| Cenário | Resultado exigido |
|---|---|
| Abrir, cancelar ou recusar a janela | Zero conexão, save ou alteração de identidade; origem jogável. |
| Confirmar convite válido de destino compatível | TLS com o certificado confirmado; oferta válida antes de fechar a origem; sem transferir dados do mundo. |
| Destino antigo, fora da política de rede, certificado diferente, convite inválido/expirado, sala cheia ou timeout | Falha clara; origem continua jogável, sem reserva órfã. |
| Perfil banido, não permitido, já conectado ou não reconhecido | Recusa mesmo com convite válido; nenhuma identidade automática ou alteração de moderação. |
| Cancelar durante pré-admissão, host fechar, ou chegar resposta tardia | Sem troca de cena, vínculo de convite, roster de destino ou gravação de perfil pela tentativa. |
| Trocas repetidas e tentativa do anfitrião de redirecionar visitantes | Uma troca por consentimento; sessão de destino rejeita reserva antiga e não existe redirecionamento forçado. |
| Digitar, falhar, entrar e sair | Convite e identificadores internos ausentes do chat, histórico, diagnóstico e mensagens dos demais jogadores. |
