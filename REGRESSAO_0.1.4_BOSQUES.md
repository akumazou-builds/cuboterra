# Cuboterra 0.1.4 · Bosques e Forja

Rodada local em 26/12/2026. Referência anterior `8cecec9`, edição Enseada. Validação automatizada e inspeção de capturas no Windows com Godot 4.8, Three.js e Edge. Perfis e mundos descartáveis.

## Como conferir em cinco minutos

1. Crie um mundo de teste no Criativo com seed `121126`. Abra **E**, use os atalhos de picareta, elmo e coelho. Confira 23 ferramentas, 38 peças de combate e 20 ovos. Busque `388` e confira o frasco de leite. Teste clique, clique direito e uma tecla de 1 a 9 sobre a miniatura.
2. Alterne 64, 32 e 16 px nas opções. Confira a pá com alça, as pontas da picareta, o gume largo do machado e a guarda da espada. Troque de mão e câmera. Observe a quantidade depois de enviar um item à barra.
3. Em **Alt+G**, selecione uma posição vazia. Vire à esquerda, siga para X negativo ao longo de Z −12. Em torno de X −60, examine a mata e os filões. Colha um cogumelo vermelho para observar a luz local. Na web use **G**.
4. Desça pela espiral da mina. Procure minério nos ramais fechados. Platina e deborita devem permanecer em profundidade. Guarde minérios no baú, salve em um slot de teste e confira ao reabrir.
5. Para medir desempenho, compare três passagens de 60 s por cenário após estabilizar os chunks, com a mesma resolução, seed, posição e opções. Registre FPS, p95 e p99 do tempo de quadro, quadros acima de 33 ms e memória. Para rede, repita a seção de LAN do [roteiro anterior](REGRESSAO_0.1.4_ENSEADA.md).

## Resultados

| Área | Evidência |
|---|---|
| Pacote Windows | O motor abriu o pacote exportado. Os testes de lançamento, texturas, terreno, entrada, mercado e Rota das Lanternas terminaram sem falhas. Foram auditados 340 slots do Criativo e 229 receitas. O roteiro incluiu 35 testes de entrada, entrega única e reabertura. |
| Arte | 358 células preenchidas em cada densidade. Reduções verificadas contra as duas matrizes de 64 px pelo teste Python. A maior correlação dos sete minérios em cinza ficou em 0,319 a 32 px e 0,364 a 16 px. É um indicador de diferença gráfica, sem teste cego de reconhecimento. |
| Equipamento | 34.682 verificações nos 340 itens, zero alertas obrigatórios. Mais 181 verificações visuais automatizadas, 44 de vestimenta e 52 de armadura alquímica. Os quatro scripts originais exigem /tmp. Cópias temporárias validaram o caminho isolado de Windows, mantendo as verificações de diretório do usuário. |
| Terra e vegetação | Comparação byte a byte de 23 amostras de blocos, alturas e pisos entre os motores, sem diferenças. Teste de caminho em degraus até Y −225, exposição dos sete minérios e travessia dos patamares em 121126, 42 e 90817. |
| Navegador | 24 testes Node passaram. Edge abriu o HTML, alternou e persistiu texturas, visitou a mina, completou as três observações da enseada, dividiu e transferiu pilhas, fundiu e reabriu fornalha e baú. |
| Cena gráfica | RX 7600, OpenGL 3, 1920×1080, MSAA 2×, 16 chunks, 64 px, janela fora da área visível, sem VSync ou limite. Amostra estática de 450 quadros no bosque com a mão vazia, 325 FPS médios arredondados. A amostra antecede o acabamento final do metal e da pose das ferramentas. |

Em 36 chunks da seed 121126 (X de −6 a −1, Z de −4 a 1, alturas −248 a 47), a contagem de blocos de ar caiu de 96.634 para 92.941. A amostra ganhou 44 cogumelos luminosos, 50 blocos de tronco e 37 blocos de haste de fungo. O teste de separação verifica uma faixa de rocha entre câmaras. A descida em espiral foi conservada.

## Limites desta rodada

A medição curta de cena isolada não garante FPS em exploração, monitor visível ou outras configurações. Sem nova sessão prolongada, áudio audível, Radmin entre dois PCs ou comparação de desempenho entre motores. Antes de usar um mundo antigo, faça uma cópia. A forma da rocha gerada mudou. As texturas-base e o terreno são compartilhados, enquanto os modelos em mão, o painel do Criativo e o catálogo completo são do Godot. Os acabamentos especiais dos personagens, pinturas externas e pacotes pessoais têm fluxos próprios.

## Reproduzir a arte

No clone, configure a variável de ambiente `GODOT` para o executável Godot 4.8 ou coloque `godot` no PATH. Use Python com NumPy e Pillow. Execute `python tools/gen_assets.py --atlas-only`, depois `python tools/check_art.py`. O gerador compõe os moldes auxiliares em perfil temporário e grava as duas páginas com reduções por área e alfa pré-multiplicado. O atlas PNG público de 512 px continua sendo a primeira página de referência para pacotes externos. Em `web`, execute `node --test tests/*.test.mjs` e `node build.mjs` para recriar o HTML.

Arte procedural original do Cuboterra em `tools/medieval.py`, `geodes.py`, `workshop.py`, `familiars.py`, `pantry.py`, `materials.py` e `gen_assets.py`. Nenhuma textura de terceiros foi importada.
