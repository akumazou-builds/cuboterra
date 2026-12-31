# Regressão 0.1.5 — montagem elétrica

Base: `17a1e1f93ccc6ad66b15f900d2bbef15f0f7fb31` (água/hidrelétrica). Mudanças em branch isolada, sem merge na main.

## Mecânicas Godot e Web

- Corpo eólico dedicado, um bloco com cubo saliente; instala exatamente três pás de moinho (ID 439, receita existente), uma por interação. O moinho tradicional continua com quatro pás. Quarta tentativa não consome item.
- A frente do rotor exige área 7 × 7 desobstruída para funcionar. **Construção e instalação continuam permitidas nessa área**, inclusive quando já há obstáculos. Enquanto houver qualquer bloco no plano, não gira nem produz energia; desobstrução reativa automaticamente com vento e céu livre. Checagem por alterações locais, não varredura universal.
- Hidrelétrica dedicada: roda medieval circular 3 × 3, com 12 palhetas, eixo, aros e raios de madeira; funciona com corrente real, sem obstrução sólida. Água estática não gera eletricidade. Produção: 4 unidades/s em operação, eólica até 5.
- Receitas: eólico = 2 cobre, 2 ferro, 1 tábua; hidro = 4 tábuas, 2 ferro, 1 cobre; lâmpada elétrica = 2 vidro, 1 cobre, 1 ferro (2 × 2). A pá de moinho mantém a receita de 3 tábuas, 1 graveto e 1 cobre. A fiação permanece inalterada. IDs dos novos itens dedicados: 440, 442 e 443; 441 não utilizado.
- Montagens persistem por metadados opcionais. Geradores antigos e farol mantêm comportamento legado; as montagens novas não convertem em outros módulos pelo ciclo de função. Pás pagas podem ser recuperadas sem transformar pás gratuitas em itens.

## Animação hidráulica — roda de correnteza na margem

A montagem nova segue o modelo histórico undershot/stream wheel, com a corrente horizontal abaixo do eixo e transversal à face do corpo. O sentido do giro acompanha o escoamento; a água continua para jusante. A roda não bombeia água para o topo, não cria fontes nem transporta blocos. Filetes, espuma e gotejo junto às pás inferiores são somente efeitos visuais. A faixa molhada acompanha brevemente a pá que emerge a jusante (até 0,58 bloco acima da água local), desaparece antes do eixo e pinga de volta no rio. Desligar ondas na água ou configurar shader no nível zero suprime o efeito; a configuração de animação de pás controla a rotação visível, sem alterar geração.

Referência: [A review on non-conventional hydropower turbines and their selection for ultra-low-head applications, Fig. 4a/b](https://pmc.ncbi.nlm.nih.gov/articles/PMC10336523/pdf/#page=6). O motor não inventa direção para lagos e corpos d'água gerados como fontes estáticas: nesses locais, conduza água realmente corrente por uma canaleta sob a roda. Geradores legados conservam comportamento anterior.

## Evidência de teste

Godot 4.8, headless, mundos de teste descartáveis:

- `check_energy_assembly.gd`: 271/271, montagem parcial/completa, obstáculos em cada uma das 49 células, colocação com obstáculo preexistente, recuperação, quatro direções, persistência, receitas, hidrelétrica e legado.
- `check_energy_living_bounds.gd`: 18/18, incluindo altura 508 e -252.
- `check_energy_parts_interaction.gd`: 38/38, interação real com inventário e instalação/recuperação.
- `check_energy_world.gd`: 31/31 (circuitos legados, ciclo, bateria e persistência).
- Regressões adicionais: energia/fontes 44/44, rede elétrica 17/17, água/hidrelétrica 111/111, receitas industriais 79/79.
- `check_energy_models.gd`: variantes de 0–3 pás nas quatro faces, quatro orientações hidro, dimensões, animação e estado parado; geometria procedural compartilhada com Web.
- `check_hydro_water_visual.gd`: 88/88, faixa molhada breve, corrente lateral inferior e retorno a jusante, roda isolada, fontes realmente alimentadas, reversão, canal com fluido simulado, barragem, retomada, opções gráficas independentes, ausência de corrente axial/superior/vertical e rejeição de escada órfã.
- `check_undershot_core.gd`: 80/80, quatro orientações, reversão, altura, bloqueio, fonte curva e retirada imediata a montante.
- Web: 129/129 testes Node, incluindo montagem, contato corrente, roda isolada, configurações independentes, limite e distância de partículas, transformação real da malha instanciada, obstruções, índices locais, persistência, iconografia e arte.

Não houve validação gráfica física em Windows ou Safari iPhone nesta etapa. A prévia dos modelos é render da geometria, não uma captura do jogo. Saves pessoais e sites de produção não foram alterados nesta revisão.
