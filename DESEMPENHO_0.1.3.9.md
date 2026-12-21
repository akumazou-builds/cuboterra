# Cuboterra 0.1.3.9 · desempenho e efeitos

## Vista aérea e caminho do jogador

Em `perf/vista-aerea`, o deslocamento dos últimos 125 ms orienta a fila, inclusive ao andar de lado ou de costas. A amostra fecha no primeiro quadro que alcança esse intervalo. Ao parar, a câmera ajuda a ordenar os pedidos. O salto por teletransporte zera o rumo. O histórico de 60 segundos do F3 continua separado.

O centro e os vizinhos imediatos mantêm a prioridade. Na superfície distante e durante o sobrevoo, a primeira seção é a do topo ocupado. Perto do jogador, a fila começa na altura dos pés e leva em conta a subida ou descida. Cada quadro escolhe no máximo tantos chunks quantas seções pode enviar. A paisagem provisória cobre cada coluna até que todas as seções necessárias estejam prontas.

### Testes de CPU

Godot 4.8 no Windows, sem janela, raio de 16 chunks. Os tempos abaixo medem operações isoladas em filas sintéticas. A renderização e a criação de recursos de GPU ficaram fora do cronômetro.

| Cenário | Antes | Depois |
| --- | ---: | ---: |
| Inverter o rumo após 20 s andando a 5 blocos/s | 21 s | 0,125 s |
| Escolher e retirar 10 seções de 419 chunks, mediana de 51 iterações | 19,76 ms | 3,42 ms |
| Mesmo teste, percentil 95 | 21,36 ms | 4,27 ms |
| Retestar a fila em 160 passos de giro, mediana | 2,07 ms | 0,25 ms |
| Mesmo giro, percentil 95 | 2,31 ms | 0,62 ms |

Os dois primeiros cenários partem de `1d76f0e`. A fila contém três seções por coluna e o teste repõe os pedidos antes de cada iteração. O giro compara `863e02f` com `402d889`, com os mesmos 501 pedidos iniciais e 466 restantes. O teste em `tools/check_phase3.gd` também compara a seleção com o campo de visão completo em 48 posições, incluindo meia-volta, FOV de 76° e 109°, entrada de malha e cancelamento por edição LAN.

### Rodada gráfica curta

Na RX 7600, a revisão `863e02f` carregou as 365 regiões da cena de teste. O mundo descartável usou a semente 121126, posição (8,5 × 94 × 8,5), FOV 109°, 1920 × 1080, qualidade alta, shader Bonito, MSAA 4×, 16 chunks, VSync desligado e FPS sem limite. Houve 80 quadros de aquecimento, 240 com a câmera parada e 240 durante um giro de ±0,12 radiano.

| Vista | FPS médio | Mediana do quadro | Percentil 95 | Percentil 99 |
| --- | ---: | ---: | ---: | ---: |
| Aérea fixa | 121,7 | 8,14 ms | 11,61 ms | 15,77 ms |
| Aérea em giro | 101,3 | 8,31 ms | 11,99 ms | 27,26 ms |

Com a simulação pausada, a imagem ficou idêntica pixel a pixel nos dois ângulos testados ao alternar o descarte das bases e a otimização da máscara. No primeiro ângulo o número de primitivas caiu de 1.055.654 para 1.045.366. No segundo, de 1.051.054 para 1.041.378.

Uma rodada anterior foi interrompida por um desligamento do computador de causa desconhecida. A rodada curta posterior teve duração diferente da comparação histórica abaixo. Ela não estabelece um ganho sustentado nem confirma 200 FPS.

### Diagnóstico de CPU e GPU com a fila final

Na revisão `402d889`, com a mesma cena, a RX 7600 usou OpenGL Compatibility. Após 60 quadros de aquecimento, o teste mediu dois intervalos de 2,4 s nos fontes, em janela fora da tela. O jogo manteve os 16 chunks, o FOV de 109°, os efeitos no padrão e o limite de FPS desligado. Os números abaixo são medianas por quadro, exceto a média de FPS e a contagem de quadros.

| Vista | Quadros | FPS médio | Quadro | CPU de renderização | GPU | Chamadas de desenho |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Aérea fixa | 276 | 114,6 | 8,83 ms | 3,28 ms | 6,34 ms | 1.232 |
| Aérea em giro | 248 | 117,0 | 8,41 ms | 3,22 ms | 6,11 ms | 1.230 |

O contador 3D do Windows para o processo do jogo marcou 26,7%, 35,0%, 35,4% e 34,0%. A thread mais ocupada consumiu de 73% a 89% do tempo de um processador lógico nas janelas acumuladas. As amostras do Windows têm intervalos próprios e podem incluir o início ou o fim da captura.

Os tempos da janela principal vêm de [RenderingServer no Godot](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu). CPU e GPU podem trabalhar simultaneamente. Os tempos medidos pelo motor e a ocupação 3D do processo no Windows descrevem aspectos diferentes. O diagnóstico não isolou esperas do driver nem mediu os clocks da placa.

Para sustentar 200 FPS, cada quadro dispõe de 5 ms. O tempo de GPU já ultrapassa esse valor. Em um teste de isolamento anterior, pausar a simulação passou de 114,8 para 116,2 FPS e ocultar o horizonte com a simulação parada chegou a 231,4 FPS. A versão jogável mantém todo o horizonte. A próxima comparação deve medir o agrupamento de superfícies opacas e a quantidade de geometria sobreposta, preservando a ordenação de água e vidro. Ainda falta medir o executável em partida prolongada.

A exportação Windows x64 inclui o código de `402d889`. Passaram as 72 verificações de `check_phase3.gd`, as 31 de malhas CBT1/CBT2 e a auditoria do pacote. O executável encerrou com código zero após 30 quadros sem janela. Nos testes locais isolados, o Godot registrou erro de leitura de certificados do Windows. A auditoria do pacote e a inicialização fora desse ambiente terminaram sem esse aviso.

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
