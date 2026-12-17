# Cuboterra 0.1.3.3 · fase 3 em validação

## Transição para a fase 4

O plano do ROADMAP reserva a 0.1.3.4 para aparência de jogadores e animais e personalização de skins. Continuar a partir da última revisão de dev/0.1.3.3. Os dados de validação e os testes que ainda dependem do notebook estão em PROJECT_STATE.md e KNOWN_ISSUES.md. A 0.1.3.3 permanece sem exportação ou release.

O inventário agora preserva a pilha retirada de um recipiente durante o salvamento com a mochila cheia, incluindo as propriedades do escudo pintado. A quebra fecha apenas a grade do recipiente atingido. O contrato dos saves permanece o mesmo.

## Revisão de fluidez e ferraria

A vila da semente 1557406479 entrou no teste gráfico da fase 3. A opção `--village` de `tools/bench_render.gd` mede a vista parada depois de carregar o horizonte. O teste de voo segue separado. A divisão da geometria por direção ocorre nos workers, com reativação por posição da câmera e pela máscara dos chunks que já têm malha.

A branch de trabalho continua em dev/0.1.3.3. O ferreiro usa o ID de tesoura existente e o estoque individual da vila. O inventário segue com 297 entradas públicas e 210 receitas. Os passos de uso e os preços estão no README.

No voo, a prioridade é manter a paisagem contínua enquanto as malhas finais ficam prontas. A cobertura de uma região, o detalhe por distância e a presença de blocos simulados são medidas diferentes. Os testes, os tempos e os limites de reprodução estão em PROJECT_STATE.md. A validação em hardware integrado continua aberta.

## Conclusão nos fontes

O escopo implementado e as receitas estão no README. O catálogo chegou a 297 itens e 210 receitas estáticas após a ampliação de construção, tingimento, embarcações e comércio. A seção de transição abaixo documenta a base da fase 2. As doze suítes incluem `expansion` para os novos materiais e controles e `phase2` para comércio, persistência e guarda. Consulte PROJECT_STATE.md para medições e KNOWN_ISSUES.md para os testes humanos pendentes.

## Primeiro incremento · água

A etapa de diagnóstico começou após aprovação do plano. A lista de testes abaixo inclui agora `phase3` e `spawn`. A escala de luz foi revisada a pedido do jogador. O nível 2 de luar permite nascimento sem iluminação artificial. A nova suíte usa chunks descartáveis e chama o processamento de lotes diretamente. As escolhas finais estão no README.

## Registro original da transição

A fase 2 foi encerrada nos fontes da dev/0.1.3.2. O último commit de código é 9e53fbb2a116af663ffb4319186dbcd6219da740, seguido pela documentação e esta transição. A versão publicada em main e release/0.1.2 continua 0.1.2. A fase 3 ainda não teve implementação.

## Início da sessão

Use o repositório privado akumazou-builds/cuboterra e Godot Standard 4.7.2. Consulte as pontas remotas e preserve alterações mais recentes. Continue em dev/0.1.3.3. Se a branch estiver ausente, crie-a a partir da ponta de dev/0.1.3.2. Não faça reset nem force push. Se houver divergência entre as branches, apresente o histórico antes de decidir como integrar.

Leia AGENTS.md e PROJECT_STATE.md primeiro. Depois consulte FASE_3.md, README.md, CHANGELOG.md, KNOWN_ISSUES.md, ROADMAP.md, CHECKLIST_DE_BUILD.md e os testes relacionados. FASE_2.md é histórico. Apresente diagnóstico, riscos e plano técnico curto. Aguarde aprovação antes de implementar.

## Escopo do ROADMAP

Água, construção, armários, estantes e vilas. As propostas abaixo servem para discussão antes da implementação.

1. Reproduzir a água atual em mundo descartável. Inspecionar em scripts/voxel/voxel_world.gd as funções water_contains, water_current, _queue_water_edit e _update_water_cell. Medir o tamanho e o esvaziamento da fila limitada. Preservar fonte 23 e fluxos internos 34–41. Cobrir queda, retirada da fonte, correnteza, nado, cimento, margens, coordenadas negativas, fronteira de chunk, reativação, salvamento e reabertura.
2. Definir com o jogador a interação de armários e estantes antes de escolher capacidade, peças e receitas. Revisar mira, colisão, orientação, suporte e quebra. Considerar o contrato STORAGE e as entidades tipo 3 de game_world.gd. Preservar recipientes vazios e a arte opcional das pilhas. Evitar duplicação de itens ao quebrar ou reabrir.
3. Integrar o mobiliário nas plantas medievais e no horizonte sem bloquear acessos, portas, escadas, quartos, ruas e locais de trabalho. Não sobrescrever construções de mundos antigos. Repetir os testes de sono, fuga, tarefas, entregas, iluminação e colisões. Semente 1 para fazenda e apiário. Semente 121126 para vila inicial, horizonte e rota de referência.
4. Comparar a fluidez com as medições da fase 2. Manter horizonte em RAM separado da simulação próxima, 4 GiB gerenciados sob demanda, índices locais, sinais e filas limitadas. Sem varreduras globais recorrentes. Revisar inteiros, divisões, coordenadas negativas, física, clima, IA e animações. Preservar pt-BR, arte voxel, humanos caricatos e as fases 4 a 9 do ROADMAP.

## Base de validação

192 slots reais do Criativo e 109 receitas. O escudo 371 é o último item público desta fase. Conferir os IDs livres antes de reservar novos. Preservar noz 366, ovos, escudo com quinto campo de pintura, montarias com cargo, quadro tipo 7, metadados de lavoura e dificuldade. A fase 2 adicionou a suíte phase2. O teste lake verifica a versão do menu e deve acompanhar a versão do projeto.

Executar a partir da raiz com diretório de dados descartável. Repetir cada suíte no ritmo normal. Reservar --fixed-fps 60 para bench_route.gd.

```bash
set -e
export XDG_DATA_HOME="$(mktemp -d)"
godot --version
godot --headless --editor --import --quit
python3 tools/lint_gd.py
python3 tools/selftest_algorithms.py
for suite in release demo lake ecology ai_audio weather village_blocks frontier phase2 phase3 spawn expansion; do
    godot --headless --script "res://tools/check_${suite}.gd"
done
```

Adicionar cobertura específica da fase 3. Conferir cada item novo e antigo, slots visíveis, registro, nome, IDs duplicados, ícones, malhas aplicáveis, funcionalidade, obtenção e receitas. Atualizar o contrato independente de check_release. Validar compatibilidade com mundos antigos e revisar os logs. Não declarar gráficos, som audível ou FPS no Windows com base em headless.

Faça commits descritivos na branch de desenvolvimento e atualize os documentos. Não publique na main, não exporte, não gere ZIP, tag ou release sem solicitação explícita.
