# Cuboterra 0.1.3.9 · revisão geral

Este relatório registra a revisão anterior à otimização gráfica. A [comparação de FPS com a 0.1.2](DESEMPENHO_0.1.3.9.md) documenta a etapa seguinte.

A revisão partiu de [dev/0.1.3.9 em b41b5c9](https://github.com/akumazou-builds/cuboterra/tree/b41b5c9295894ce98929ea93f3804bc7ac9efaf7). O código revisado está no commit local `3e18c1d`, na branch `polish/0.1.3.9`. A versão do jogo permanece 0.1.3.9.

## O que mudou

| Área | Mudança observável |
| --- | --- |
| Jogador | A espada descreve arcos espelhados nas duas mãos. A mão esquerda acompanha a antecipação do golpe e a alimentação em terceira pessoa. A oscilação ao virar decai pelo tempo transcorrido. |
| Água e fauna | A passada perde força na transição para o nado. A cabeça dos animais usa o tempo acumulado entre poses quando os detalhes caem para 15 Hz. |
| Interface | A barra identifica a ação nos quatro idiomas. Trocar de slot ou abrir um menu cancela o progresso. As mensagens têm animações independentes e o F3 se posiciona abaixo da fila. |
| Inventário e controles | Buscar 1 deixa de incluir 10 e 101. Sair da aba de controles encerra a captura de teclas. |
| Chefes | A preparação e o fim do ataque compartilham um único controle de animação no leque e na onda. O pedestal reaparece mesmo quando só o acesso ao selo foi descarregado. |
| Comandos | A leitura de coordenadas mantém a exigência de inteiros absolutos para pontos de surgimento. `/perf` e `/jfr` compartilham o relógio e a gravação, com relatórios independentes. |
| Tradução | O subconjunto chinês foi gerado com `tools/subset_ui_font.py` a partir de Noto Sans CJK SC Regular 2.004, índice 0. O teste de cobertura passou depois da correção. |

## Limpeza do código

Em `scripts/`, 57 arquivos mudaram, com 1.466 linhas adicionadas e 2.620 removidas. A economia líquida foi de 1.154 linhas. Não houve mudança de IDs, versão do manifesto, controles padrão ou formato de chunks.

A comparação de corpos de funções de primeiro nível encontrou 25 grupos repetidos na base e nenhum na revisão. O critério exige ao menos quatro linhas úteis, ignora linhas vazias, comentários em linha própria e espaços nas bordas. Não mede equivalência lógica, métodos de classes internas ou trechos parciais. As ferramentas de teste conservam rotinas independentes, inclusive verificações semelhantes entre cenários.

O ciclo radial atende Ardelume e Odran. O ciclo por fases cronometradas atende Barão, Ferrúm e Vitral. Geometria de dano, sons e regras próprias continuam nos respectivos atores. A área de vigia do Vitral inclui a passagem da Catedral. A leitura do progresso regional aceita apenas chaves de texto canônicas no manifesto.

## Evidência de validação

- Windows x64, Godot Standard 4.8 stable oficial. O motor carregou os 630 arquivos GDScript do projeto e das ferramentas sem falhas de compilação. O verificador estático passou em 257 scripts, excluindo duas tabelas geradas. Os testes numéricos de `tools/selftest_algorithms.py` passaram.
- Ao longo da revisão, 75 testes distintos terminaram com código zero após as correções. Houve reexecução direcionada das áreas alteradas. Não foram executados todos os 318 arquivos `check_*.gd` em uma única rodada final.
- Paleta com 340 IDs, 229 receitas estáticas e 2.847 verificações do contrato de IDs. Os testes de itens nas mãos cobriram 34.682 verificações de modelos e 181 verificações visuais automatizadas.
- Localização 23/23 e idiomas em jogo 22/22. Inventário 20/20 e ações de teclado e mãos 21/21. O teste de partículas usou renderização e conferência de pixels.
- A auditoria do pacote incorporado no EXE passou. O executável iniciou sem janela, com áudio desativado, e terminou após 30 quadros com código zero. SHA-256 do executável local `173B075EA9171252648F425EF74DB604981C0F72668138E6D5B698DC5D79ACD0`.

## Método e limites

Cada cenário usou um perfil descartável. Nos testes com proteção de caminho Linux, uma cópia temporária trocou o prefixo `/tmp/` pelo diretório isolado de QA no Windows. As cópias preservaram a checagem de que `user://` aponta para esse perfil. Os testes de duelo usaram passo fixo de 60 Hz. Testes de falha de gravação e recuperação de backup provocam erros intencionais nos mundos descartáveis.

Durante a revisão, foram corrigidos a chamada antiga de coordenadas, o encerramento da sequência de Ferrúm, a assinatura de `set_block` nos testes e a reutilização de eventos de entrada. O aviso de certificados observado no ambiente restrito não voltou na compilação, exportação e inicialização finais.

Não houve partida humana, aferição de FPS ou escuta do áudio. Os testes locais de LAN cobriram consentimento e cópia do terreno. Não houve teste entre computadores.

## Testes executados em tools/

- `check_ai_audio.gd`
- `check_ardelume_arena_plan.gd`
- `check_ardelume_core.gd`
- `check_ardelume_cue_controller.gd`
- `check_ardelume_lifecycle.gd`
- `check_ardelume_progress.gd`
- `check_ardelume_reward.gd`
- `check_ardelume_visual.gd`
- `check_barao_arena_plan.gd`
- `check_barao_core.gd`
- `check_barao_cue_controller.gd`
- `check_barao_lifecycle.gd`
- `check_barao_progress.gd`
- `check_barao_reward.gd`
- `check_barao_visual.gd`
- `check_block_ids.gd`
- `check_boat_oars.gd`
- `check_boss_ambient.gd`
- `check_boss_eggs.gd`
- `check_command_debug.gd`
- `check_command_forceload.gd`
- `check_command_jfr.gd`
- `check_command_particle.gd`
- `check_command_perf.gd`
- `check_command_sound.gd`
- `check_command_spawn.gd`
- `check_command_spread_players.gd`
- `check_command_summon.gd`
- `check_dona_brota_cue_controller.gd`
- `check_dona_brota_progress.gd`
- `check_dona_brota_reward.gd`
- `check_dona_brota_visual.gd`
- `check_dungeons.gd`
- `check_earth_furnace_visual.gd`
- `check_fauna_motion.gd`
- `check_ferrum_arena_plan.gd`
- `check_ferrum_core.gd`
- `check_ferrum_cue_controller.gd`
- `check_ferrum_lifecycle.gd`
- `check_ferrum_progress.gd`
- `check_ferrum_reward.gd`
- `check_ferrum_visual.gd`
- `check_fps_settings.gd`
- `check_gameplay_locales.gd`
- `check_held_item_models.gd`
- `check_held_priority_visuals.gd`
- `check_hud_actions.gd`
- `check_inventory_scroll.gd`
- `check_java_hands.gd`
- `check_lan_published_terrain_store.gd`
- `check_lan_transfer_consent.gd`
- `check_localization.gd`
- `check_odran_arena_plan.gd`
- `check_odran_core.gd`
- `check_odran_lifecycle.gd`
- `check_odran_progress.gd`
- `check_odran_ritual_progress.gd`
- `check_odran_ritual_scene.gd`
- `check_odran_visual.gd`
- `check_phase2.gd`
- `check_pick_block.gd`
- `check_player_motion.gd`
- `check_polished_audio.gd`
- `check_release.gd`
- `check_save_exit.gd`
- `check_seal_encounters.gd`
- `check_swim.gd`
- `check_vitral_arena_plan.gd`
- `check_vitral_core.gd`
- `check_vitral_cue_controller.gd`
- `check_vitral_lifecycle.gd`
- `check_vitral_progress.gd`
- `check_vitral_reward.gd`
- `check_vitral_visual.gd`
- `check_weather.gd`
