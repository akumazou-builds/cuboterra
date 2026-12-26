# Cuboterra 0.1.4 · Enseada · 26/12/2026

**Ordem de execução** — comece por I01, I02, C01 e V01. Em seguida, execute J01, M01 e M02. Reserve D01 para uma sessão estável.

Este suplemento aplica o [roteiro semanal](chatgpt-conversation://6b2f4100-0088-83ac-8464-5f7a6e55a473) a uma revisão local mais recente que a 0.1.3.9. O [roteiro da Rota das Lanternas](REGRESSAO_0.1.4.md) registra as referências do GitHub e outros cenários. A base imediata foi `d0657f9`. A primeira etapa está em `4ca3b77` e a candidata jogável em `3aff46701756d093974a50ae2428a392b6b00444`, para `dev/0.1.4` e `web/mundo-vivo-0.1.4`. Os [registros](CHANGELOG.md) e as [pendências](KNOWN_ISSUES.md) desta distribuição identificam o escopo local.

## Ambiente e resultados

Windows, Godot Standard 4.8, RX 7600, OpenGL Compatibility e Microsoft Edge com Three.js e WebGL 2. Perfis descartáveis, seed 121126 salvo indicação. A verificação usou eventos simulados, inspeção visual de capturas e testes automatizados. Os ensaios headless não medem FPS nem comprovam áudio audível.

| Verificação | Observado |
| --- | --- |
| Corrida, histórico, Tab, baú, fornalha, divisão e fabricação | Antes, 19 falhas em 25 verificações. O pacote final passou nas 35 verificações ampliadas de `tools/check_input_014.gd`. |
| Auditoria do pacote | 340 entradas do Criativo, 229 receitas estáticas, zero falhas. Os modelos na mão passaram por 34.682 verificações sem alerta obrigatório. |
| Texturas e terreno | 357 células ocupadas mantidas nas seis mudanças de densidade. A comparação de 23 amostras de terreno entre os motores não encontrou diferenças. |
| Janelas | Antes, 5 falhas em 9 verificações nos três monitores. Depois, 45 de 45 na matriz de três monitores. O pacote final passou nas 18 verificações com um monitor, incluindo troca de textura. |
| Preferências | 15 de 15 em vídeo e efeitos, 23 de 23 em localização. Recarregar 16, 32 e 64 px preservou a escolha. Valor inválido de 48 px voltou a 32. |
| Movimento | 11 de 11 em bordas, corrida, remapeamento, câmera e Esc. O teste antigo de nado encontrou duas células de pedra. Uma piscina controlada na mesma posição validou subida, descida, superfície, Ctrl parado e tecla R. |
| Web | 23 testes Node aprovados. No Edge, gestos na mochila, divisão de 12 em 6 e 6, baú, fundição e reabertura dos recipientes passaram. Concluídas três observações e recarregados progresso e 64 px. |
| Vila e jornada | Três moradores, pagamento com lingotes, diário e resgate único. O pacote preservou as observações e os 12 lingotes de ferro da rota ao reabrir. |
| Rede | 78 verificações locais em cinco processos ao longo de duas etapas. Detecção do adaptador Radmin aprovada. Partida em dois PCs pendente. |

Os ensaios de janela usaram `tools/check_window.gd` com um perfil `cuboterra-window-*` descartável. Em testes herdados que exigiam diretórios de Linux, a cópia de execução reconheceu o diretório de QA do Windows. Os cenários novos usam `tools/check_texture_sizes.gd` e `tools/check_input_014.gd`. No diretório web, execute `node --test tests/*.test.mjs` e `node build.mjs`.

## Retestes reproduzíveis

Crie um mundo descartável em Sobrevivência ou uma cópia isolada para cada teste. Nos dois motores, use saves separados. Em falhas, guarde o log, a versão, uma captura antes e depois e a sequência de teclas. Não registre senhas, convites ou IPs nos relatórios compartilhados.

### I01 · P0 · Conservação de pilhas

Origem em inventário e recipientes. Um erro pode perder ou duplicar itens.

1. Coloque 9 pedras no baú. Clique com o direito na pilha. Verifique 5 na mão e 4 no baú.
2. Deposite uma unidade por clique. Arraste com o direito por três espaços e passe duas vezes pelo primeiro.
3. Transfira o restante com Shift + clique. Repita no sentido contrário, com uma pilha de 62 e uma vazia. Depois deixe apenas três vagas numa pilha e tente enviar nove.
4. Feche e reabra o mundo. Confira o saldo e repita com uma ferramenta desgastada.

A soma deve ser constante. O arraste distribui uma unidade por espaço diferente. Só o volume que cabe é transferido. Registre os índices, quantidades, durabilidade e atributos da ferramenta.

### I02 · P0 · Fabricação e fornalha

Origem na retirada do resultado e na mudança da moeda da vila.

1. No Godot, use Shift + clique em um ingrediente na grade de mão e na bancada. Três troncos devem retornar intactos.
2. Reponha três troncos e retire o resultado com Shift. Espere 12 tábuas. Com espaço apenas para cinco, espere quatro tábuas e dois troncos restantes.
3. Envie cobre e carvão para a fornalha. Tente enviar um diamante para a saída. No Godot, espere o ciclo. Na web, clique na receita de cobre.
4. Reabra o mundo e retire a saída, o combustível e a entrada por Shift. Tente negociar com minério e depois com um lingote.

A saída recusa depósitos. Cada fundição consome um minério, produz um lingote e respeita o combustível de cada motor. O morador aceita apenas o lingote como moeda. Registre o conteúdo dos três espaços e a oferta escolhida.

### C01 · P1 · Corrida, comandos e nado

1. No Godot, toque Ctrl parado e caminhe sem Ctrl. Segure Ctrl + W e solte W. Repita com W e S simultâneos e ao abrir a mochila.
2. Ligue **Manter corrida até parar**. Solte Ctrl em movimento, pare e volte a andar sem Ctrl.
3. No chat solo, digite `/ti`, use as setas para consultar o histórico e voltar ao rascunho. Pressione Tab sucessivamente e Shift + Tab para voltar.
4. Na piscina, use Ctrl + W olhando para cima e para baixo, depois Ctrl sozinho. Remapeie a corrida e repita.

Sem direção, não deve haver corrida nem aumento permanente do campo de visão. A opção mantém o ritmo só até parar. Tab percorre os comandos disponíveis e o rascunho é recuperado. Registre o FOV, o modo, os atalhos e a posição.

### V01 · P1 · Monitores e texturas

1. No Windows, mova a janela para cada monitor. Redimensione à mão e altere som, água, efeitos e texturas.
2. Alterne janela, maximizada, sem bordas e tela cheia. Troque o monitor explicitamente, salve e reabra. Repita com monitor salvo indisponível.
3. Alterne 16, 32 e 64 px com a mochila, a sakura e a água em vista. Confira os ícones e o horizonte. Verifique também 1024 × 600 com interface de 150%.

Opções alheias à janela preservam monitor, posição, modo e dimensões. A janela decorada cabe na área útil. Sem monitor salvo, o jogo escolhe a tela principal. Registre resolução, posição e DPI de cada monitor e as dimensões internas e externas. A indisponibilidade foi simulada por uma origem inexistente. A desconexão física e o DPI misto seguem pendentes.

### J01 · P1 · Diário e enseada

1. Em um mundo Criativo, use Alt+P no Godot ou P na web. Mire separadamente nas três tartarugas. Acompanhe o diário com J.
2. Salve após duas observações, reabra, registre a terceira e volte à noite com Alt+N ou N.
3. Desative os efeitos da enseada, reative-os e consulte o diário.

O progresso não deve retroceder nem contar o mesmo animal duas vezes. As lanternas aparecem após três observações à noite com o efeito ativo. A recompensa da rota não deve se repetir. Registre diário, horário e configurações.

### M01 e M02 · P0 · Persistência LAN

1. M01 na mesma máquina. O anfitrião abre um mundo descartável. O convidado entra e faz uma alteração permitida no modo da sala.
2. O convidado sai e retorna. O anfitrião encerra a sala, reabre o mundo e convida o mesmo participante. Um participante novo entra com outro perfil.
3. M02 em dois PCs. Confirme o mesmo Radmin e a mesma revisão. O anfitrião seleciona o próprio endereço do adaptador. O convidado usa esse endereço, a porta e o convite individual. Repita a reconexão.

Verifique sincronização das alterações permitidas e isolamento dos perfis. Registre logs dos dois lados e horário da divergência. A validação de adaptador não comprova conectividade entre PCs.

### D01 · P1 · Desempenho pendente

1. Compare `d0657f9` e a candidata no mesmo PC, em 32 px, 16 chunks, 1920 × 1080, FOV 74, sem limite e sem VSync, com as demais opções iguais. Use o mesmo motor, a clareira, a costa e o mesmo trajeto aéreo.
2. Em cada versão espere a estabilização dos chunks. Aqueça 30 segundos e faça três passagens de 60 segundos por trecho, alternando a ordem. Repita na candidata com 16 e 64 px.
3. Anote FPS mediano, tempo de quadro p95 e p99, travadas acima de 50 ms, RAM e VRAM antes e depois. Interrompa se o sistema ficar instável.

A meta do jogador é ultrapassar 200 FPS nas vistas abertas e aéreas. Como sugestão de investigação, sinalize perda superior a 5% na mediana, aumento do p99 superior a 10% em relação à referência ou aumento persistente de memória entre passagens. Não há números de FPS desta rodada.

## Ficha de resultado

Revisão · motor · caso · máquina e monitor · seed · configurações · passos · esperado · observado · evidência · aprovado, falhou ou bloqueado.

Bloqueiam a entrega pública perda de pilhas ou progresso, duplicação de recompensa, travamento reproduzível e divergência persistente no escopo de rede suportado. Antes da publicação, conclua M02 e D01.
