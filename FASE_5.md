# Cuboterra 0.1.3.5 · Os Reinos Sob a Terra

Base da branch dev/0.1.3.5 em 36a6faaaf6efdf242d228b745f68f9aa9824a998.
Godot Standard 4.7.2, GDScript e GL Compatibility. Fase 5 de 9 em desenvolvimento.

## Percurso planejado

Entrar por uma galeria, explorar as Grutas das Raízes, minerar e alcançar a
Mina do Sino Partido. Resolver um mecanismo, enfrentar Brocaço, coletar a
recompensa e reabrir o mundo. Validar este percurso antes da expansão.

1. Medir a base, conferir IDs, leitura legada e orçamento de memória.
2. Versionar a geração, conectar salões e medir visibilidade por seção.
3. Integrar biomas, mineração, água e lava. Proteger vilas e rocha-base.
4. Construir ruínas e dungeons com caminhos validados, enigmas e armadilhas.
5. Ativar criaturas, arenas e recompensas por eventos da simulação próxima.
6. Integrar equipamentos, texturas originais de 32 px, iluminação e áudio.
7. Repetir regressão, medir RAM do processo e comparar as câmeras no i3.

Os sete ambientes previstos são Grutas das Raízes, Jardins de Lumélia,
Galerias Ferruginosas, Catedrais de Cristal, Lagos do Silêncio, Fornalhas
da Terra e Jardim Petrificado. Os pares de chefes são Brocaço e Dona Brota,
Barão das Comportas e Vitral, Ferrúm e Ardelume. Seis selos despertam Odran.
A vitória restaura o palácio e permite continuar no mundo.

## Critérios de integração

Executar tools/check_release.gd após cada integração. Conferir a obtenção
e o uso de cada item público. Manter os estados internos fora do Criativo.
Preservar saves, entidades e o campo cargo. Usar um XDG_DATA_HOME temporário
por suíte. Comparar a vila 1557406479, o voo 121126 e comércio na semente 1.
Medir o quadro completo contra 3,33 ms e o processo contra 4 GB no i3.
Resultados headless não validam a imagem, a escuta ou o desempenho gráfico.
## Referência anterior às integrações

Cópia isolada de `36a6faaaf6efdf242d228b745f68f9aa9824a998`, Linux com Godot Standard 4.7.2.stable.official.ed1daf0bf em modo headless. Importação com saída 0 e erros ao abrir o socket TCP do editor no ambiente restrito. O lint verificou 66 scripts com zero erros e seis avisos. Os nove testes de algoritmos em Python passaram.

Cada suíte usou seu próprio diretório temporário de dados XDG, em até três processos simultâneos, sem acelerar os quadros. As contagens correspondem às linhas PASS e FAIL. A auditoria release usa um relatório separado.

| Suíte | PASS | FAIL | Saída |
|---|---:|---:|---:|
| `ai_audio` | 76 | 0 | 0 |
| `demo` | 31 | 0 | 0 |
| `ecology` | 40 | 0 | 0 |
| `expansion` | 35 | 0 | 0 |
| `fauna_appearance` | 15 | 0 | 0 |
| `fauna_motion` | 10 | 0 | 0 |
| `frontier` | 149 | 0 | 0 |
| `lake` | 5 | 1 | 1 |
| `livery` | 8 | 0 | 0 |
| `phase2` | 79 | 0 | 0 |
| `phase3` | 50 | 0 | 0 |
| `player_motion` | 24 | 0 | 0 |
| `release` | — | 0 | 0 |
| `skin_library` | 10 | 0 | 0 |
| `skins` | 13 | 0 | 0 |
| `spawn` | 7 | 0 | 0 |
| `swim` | 13 | 0 | 0 |
| `village_blocks` | 125 | 0 | 0 |
| `weather` | 11 | 0 | 0 |

- Auditoria do Criativo · 297 IDs previstos · 297 slots
- Receitas estáticas testadas 210
- Cuboterra · 297 entradas no Criativo · 0 falhas

- `lake` — release

O Godot apontou objetos ou recursos pendentes ao encerrar `ai_audio`, `fauna_appearance`.
A suíte lake espera 0.1.3.3 e o menu da base mostra 0.1.3.4. As verificações em modo headless não demonstram FPS, consumo no i3, gráficos ou áudio audível.
