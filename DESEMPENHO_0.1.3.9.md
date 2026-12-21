# Cuboterra 0.1.3.9 · desempenho e efeitos

## Configurações → Efeitos

A aba está no menu inicial e na pausa. **Mais FPS** desliga os oito efeitos. **Padrão** conserva a aparência anterior, com folhas opacas. **Mais detalhes** liga todos. Um perfil fica destacado enquanto os controles coincidirem com ele. Qualquer combinação pode ser salva individualmente. Os perfis preservam a distância ativa, a resolução, o FOV, a qualidade, o VSync e o limite de FPS.

| Controle | O que muda |
| --- | --- |
| Folhas com transparência | Recortes de dois texels revelam troncos e chão. O efeito diminui entre 12 e 28 blocos para evitar cintilação à distância. |
| Horizonte detalhado | Ativa a malha de maior resolução no horizonte próximo. Ao desligar, o passo mínimo do horizonte passa de um para quatro blocos. |
| Nuvens | Mostra as nuvens em movimento. O dia e a noite continuam. |
| Partículas de chuva e neve | Controla a emissão e a atualização das partículas. O clima e o acúmulo de neve continuam. |
| Ondas na água | Controla a variação de brilho nos shaders Padrão e Bonito. |
| Mãos em primeira pessoa | Alterna os gestos e o balanço. O escudo, a mira e os tempos das ações continuam funcionando. |
| Gestos dos animais | Alterna detalhes de repouso, como movimentos de cabeça, cauda e orelhas. |
| Giro e flutuação dos itens | Alterna a animação dos itens no chão. A atração e a coleta continuam. |

## Comparação no Windows

Godot Standard 4.8, OpenGL Compatibility, Radeon RX 7600, 1920 × 1080, MSAA 4×, qualidade alta, shader Bonito, distância ativa de 16 chunks, carregamento rápido, FOV 109°, VSync desligado e FPS sem limite. A 0.1.2 usou o mesmo motor para isolar o código. Seu projeto original indicava Godot 4.7.2.

Os testes usaram os fontes com renderização real em janela fora da tela, sem áudio e com a captura do mouse desativada nas cópias de teste. Mundos novos no formato comum às duas versões, mesma semente, câmera e hora inicial por cena. As versões geram alguns elementos diferentes. A simulação permaneceu ativa e o relógio do céu ficou parado. Após carregar, foram descartados 300 quadros iniciais e 45 antes de cada amostra. A coluna fixa traz a mediana de três médias de 480 quadros. O giro oscilou 0,12 radiano para cada lado durante 720 quadros.

| Versão | Vila fixa | Vila em giro | Vista aérea fixa | Vista aérea em giro |
| --- | ---: | ---: | ---: | ---: |
| 0.1.2 · `0ef837b` | 94,6 | 88,5 | 105,8 | 110,3 |
| 0.1.3.9 antes da otimização · `e05974f` | 96,7 | 98,1 | 103,0 | 106,0 |
| 0.1.3.9 com efeitos no padrão | 236,8 | 215,0 | 104,9 | 105,0 |

Os resultados são em FPS. A máquina reiniciou entre os testes das bases e a última rodada. Antes da reinicialização, uma versão intermediária já alcançou 218,7 FPS na vila e 178,8 no giro. Não foi possível reproduzir mais de 200 FPS na 0.1.2 nessas condições. Há variação entre execuções e as medições não garantem o mesmo resultado numa partida longa em tela cheia.

## Validação

O terreno sólido próximo passa a ocultar objetos encobertos. A malha de oclusão acompanha a seção editada. O jogo dispensa o teste em voo alto, quando o ganho foi pequeno e o custo superou a economia. Pequenos giros reaproveitam a margem de envio dos chunks enquanto a projeção e a fila permitirem.

A primeira tentativa de oclusão produziu diferenças em até 28 pixels na vila. Excluir as copas resolveu as diferenças nos seis ângulos verificados com a cena parada. Um teste em voo encontrou três pixels diferentes antes da suspensão automática em altitude. Trocar o atlas por um pacote com transparências diferentes suspendeu a oclusão e restaurar o anterior a reativou.

Os testes verificaram os perfis e a persistência, traduções, nado, mãos, fauna, clima, iluminação, alforjes e coleta. O teste de áudio com tempo simulado registrou pico de 1,0005. Repetido em tempo real, passou com pico de 0,5437. Não houve escuta humana. A validação gráfica usou mundos descartáveis. O executável recebeu auditoria do pacote e inicialização sem janela separadas das medições de FPS.


## Custo dos perfis

Alternar entre os três perfis preservou 16 chunks, MSAA 4× e o limite desligado. Ao testar os perfis no ar, Mais FPS reduziu as primitivas de cerca de 1,06 milhão para 990 mil. As amostras curtas de 240 quadros não mostraram ganho constante de FPS. Nessa vista, Mais FPS marcou 90,3 FPS e Padrão marcou 106,0 e 95,8 FPS antes e depois da sequência. Na vila com uma parede de folhas de teste, Mais FPS marcou 202,1 FPS e Padrão marcou 187,8 e 205,9 FPS. Essas trocas rápidas incluem variações da simulação e da carga da máquina.

O teste de partículas passou de 155 para zero e depois para 185 partículas enquanto a intensidade da chuva continuava mudando. Os 15 testes do painel de vídeo e dos perfis e os 23 de localização passaram, incluindo a cobertura de 1.151 caracteres chineses.
