# Fase 8 · 0.1.3.8

Objetivo: melhorar as configurações e validar uma rota curta do Cuboterra
para portfólio. Base: 0.1.3.7, Godot Standard 4.8 e Compatibility. Não altera
a campanha nem introduz migração de saves.

## Primeiro incremento

- Menu Gráficos: limite configurável de FPS (sem limite, 30, 45, 60, 90, 120
  ou 144). O padrão anterior é preservado.
- Economia fora de foco, opcional: limita a 15 FPS ao sair da janela e
  restaura o limite escolhido ao voltar. Não pausa o jogo nem reduz horizonte.
- Configurações ficam no perfil local, sem interferir com a pasta dos mundos.
- A travessia com barco foi jogada em teste automatizado na seed 121126. Reduzimos a guinada ao passar de um remo para dois e a deriva ao soltar os remos, para facilitar a chegada à margem.

## Próxima validação de portfólio

1. Abrir a build da Godot 4.8 no Windows com um mundo descartável.
2. Usar uma rota curta: nascer, caminhar até água, colocar barco, embarcar,
   remar, desembarcar em margem e reabrir o mundo. A seed 121126 tem uma
   travessia no Bosque de Cerejeiras.
3. Separar jogabilidade das métricas: no i3, observar picos com o jogador
   parado e em movimento, com a mesma seed e configuração entre revisões.
   Gravar a demonstração só depois, para a captura não contaminar a análise.
4. Registrar qualquer bloqueio de entrada, água, controles ou reabertura.
   Não considerar o jogo pronto para portfólio só por testes headless.

## Rodada integrada em Godot 4.8

Foram executados 600 cenários automatizados na base de transporte da fase 7,
com seis agentes e perfis descartáveis: 100 de inventário, 100 de indústria,
100 de chefes/cavernas, 100 de movimento/água/clima, 100 de terreno/horizonte
e 100 de saves/perfis. As seis baterias passaram. Ensaios adicionais de
transporte encontraram dois casos não cobertos pelas matrizes: carrinho
ocupado entrando sob teto baixo, e um passageiro pendente perdendo a vaga
quando outro mob embarcava. Ambos foram corrigidos e passaram em retestes
específicos; a matriz completa não foi reexecutada depois dessas correções.

A rota natural da seed `121126` no Bosque de Cerejeiras foi jogada no motor
com interação de colocar e embarcar, A+D por 28,5 blocos, desembarque e
chegada à outra margem. No carrinho, a prova percorreu uma curva entre chunks
e reabriu trilhos, carrinho e passageiro de barco no mesmo save. A prova
de teto verificou que o carrinho não enterra o jogador na pedra. A prova
do barco preservou um cavalo com sela e todos os sete itens de carga.

Isso é evidência de uma boa **demonstração curta**, não de um lançamento final.
Ainda falta uma rodada gráfica em Windows: imagem, fluidez, áudio, arranque
no computador de referência e sensação de jogar com mouse e teclado. Não
houve 600 campanhas completas nem teste humano nesta rodada.
