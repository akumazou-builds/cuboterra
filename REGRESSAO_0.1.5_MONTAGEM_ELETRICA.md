# Regressão 0.1.5 — montagem elétrica

Base: `17a1e1f93ccc6ad66b15f900d2bbef15f0f7fb31` (água/hidrelétrica). Mudanças em branch isolada, sem merge na main.

## Mecânicas Godot e Web

- Corpo eólico dedicado, um bloco com cubo saliente; instala exatamente três pás de moinho (ID 439, receita existente), uma por interação. O moinho tradicional continua com quatro pás. Quarta tentativa não consome item.
- A frente do rotor exige área 7 × 7 desobstruída para funcionar. **Construção e instalação continuam permitidas nessa área**, inclusive quando já há obstáculos. Enquanto houver qualquer bloco no plano, não gira nem produz energia; desobstrução reativa automaticamente com vento e céu livre. Checagem por alterações locais, não varredura universal.
- Hidrelétrica dedicada: roda medieval circular 3 × 3, com 12 palhetas, eixo, aros e raios de madeira; funciona com corrente real, sem obstrução sólida. Água estática não gera eletricidade. Produção: 4 unidades/s em operação, eólica até 5.
- Receitas: eólico = 2 cobre, 2 ferro, 1 tábua; hidro = 4 tábuas, 2 ferro, 1 cobre; lâmpada elétrica = 2 vidro, 1 cobre, 1 ferro (2 × 2). A pá de moinho mantém a receita de 3 tábuas, 1 graveto e 1 cobre. A fiação permanece inalterada. IDs dos novos itens dedicados: 440, 442 e 443; 441 não utilizado.
- Montagens persistem por metadados opcionais. Geradores antigos e farol mantêm comportamento legado; as montagens novas não convertem em outros módulos pelo ciclo de função. Pás pagas podem ser recuperadas sem transformar pás gratuitas em itens.

## Animação hidráulica

A roda gira com água corrente em contato mesmo sem consumidores. O Godot usa a célula e a direção reais do fluxo para filetes e respingos e inverte o sentido quando a corrente o determina. A água agora sobe acompanhando as pás, em faixas translúcidas largas, e escorre depois de chegar ao setor superior. No Godot, até 54 instâncias decorativas por roda molhada; na Web, até 504 instâncias agrupadas em doze rodas próximas num raio de 26 blocos. A opção de animação das pás congela a água carregada e interrompe o gotejamento de desprendimento; os respingos de contato continuam se habilitados. Desligar ondas na água ou configurar shader no nível zero suprime o efeito; desligar a animação de pás congela o rotor sem alterar a geração. Não foram adicionadas opções nem alteradas configurações do mundo.

## Evidência de teste

Godot 4.8, headless, mundos de teste descartáveis:

- `check_energy_assembly.gd`: 265/265, montagem parcial/completa, obstáculos em cada uma das 49 células, colocação com obstáculo preexistente, recuperação, quatro direções, persistência, receitas, hidrelétrica e legado.
- `check_energy_living_bounds.gd`: 18/18, incluindo altura 508 e -252.
- `check_energy_parts_interaction.gd`: 38/38, interação real com inventário e instalação/recuperação.
- `check_energy_world.gd`: 31/31 (circuitos legados, ciclo, bateria e persistência).
- Regressões adicionais: energia/fontes 44/44, rede elétrica 17/17, água/hidrelétrica 111/111, receitas industriais 79/79.
- `check_energy_models.gd`: variantes de 0–3 pás nas quatro faces, quatro orientações hidro, dimensões, animação e estado parado; geometria procedural compartilhada com Web.
- `check_hydro_water_visual.gd`: 32/32, lâminas ascendentes e queda no topo, roda isolada, contato corrente, barragem, retomada, opções de água/shader/pás independentes, avanço de fase e queda vertical.
- Web: 131/131 testes Node, incluindo montagem, contato corrente, roda isolada, configurações independentes, limite e distância de partículas, transformação real da malha instanciada, obstruções, índices locais, persistência, iconografia e arte.

Não houve validação gráfica física em Windows ou Safari iPhone nesta etapa. A prévia dos modelos é render da geometria, não uma captura do jogo. Saves pessoais e sites de produção não foram alterados nesta revisão.
