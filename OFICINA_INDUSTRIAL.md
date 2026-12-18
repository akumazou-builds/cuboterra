# Oficina industrial do Cuboterra

Expansão experimental da fase 7 para mundos **solo**. Nada é produzido
ou movido em chunks inativos. Os kits são itens 408–421; o formato de
chunk não muda. Até 64 peças industriais e 128 módulos elétricos por mundo.

## Energia e comando

- Gerador, bateria e máquinas se conectam por faces com o **Módulo Elétrico**
  em modo Condutor. As máquinas gastam carga já armazenada. O módulo
  não transmite comandos.
- **Fio de Comando** passa sinal entre as faces, sem transmitir energia.
  A saída do controle aponta para o primeiro fio. Os atuadores leem
  o fio ou o controle imediatamente atrás deles. Nos repetidores e
  inversores, o encaixe atrás é entrada e a seta do topo aponta para
  a saída na frente. O painel das máquinas mostra a carga disponível.
- A alavanca alterna ligado/desligado. O botão dá um pulso de 0,75 s.
  A placa reage ao jogador no chão. O repetidor transporta as duas
  bordas, com atraso de 1, 2 ou 4 s, mesmo se o pulso for mais curto.
  O inversor troca ligado e desligado.
- Clique direito para usar. Shift + clique direito com mão vazia abre as
  configurações de alavanca e botão. Com o novo kit na mão, agache para
  instalar ao lado de outra máquina. A frente pode ser girada no painel.

## Produção

Baú de insumos **acima de um funil** → funil apontando para a bancada
automática → outro funil **debaixo da bancada**, apontando para o baú de
saída. Configure uma receita na bancada. Prensa e triturador têm receitas
próprias. A trituração pedregulho → cascalho → areia é 1:1.

Funis movem um item de cada vez, sem usar bateria. O buffer aceita até
quatro tipos e 16 unidades por tipo (ou menos, se a pilha já for menor),
sem pintura, encantamento ou desgaste. A saída cheia pausa sem gastar
insumos nem carga. O dispensador solta um item por pulso, não lança
projéteis. Para depositar pelo painel, deixe o ingrediente na mão. Se um
tipo não cabe no baú, o funil tenta transportar outro. O painel também
retira apenas o que cabe na mochila, sem perder o restante.

## Porta 2×2

Em cada fileira, da esquerda para a direita: fio, pistão aderente,
painel guardado, duas células de passagem, painel guardado, pistão
aderente, fio. Use duas fileiras iguais. Os pistões das pontas apontam
para o vão. Ligue os dois lados pela fiação de comando por cima e fora
do plano da porta, para não bloquear painel ou passagem. Uma alavanca
comanda os quatro. Conecte os atuadores também à rede elétrica por
outro lado. Cada pistão custa duas unidades por movimento. As cabeças
são visuais; os painéis movimentados são blocos com colisão.

## Porta 3×3

Instale o **Guincho** no meio da verga. Fechado, o painel de nove blocos
está a quatro, cinco e seis blocos abaixo do guincho. Os três primeiros
níveis abaixo dele precisam ficar livres para guardar o painel quando
aberto. Alinhe a frente. No painel do guincho, use **Girar manivela**
três vezes para abrir ou fechar sem bateria. Se o curso estiver bloqueado,
as duas primeiras voltas ficam guardadas. Quando liberar a passagem,
gire mais uma vez. A posição da porta e as voltas são salvas.

Para automatizar, ligue a bateria por uma face e o comando atrás.
Um movimento elétrico custa seis unidades. Sinal alto tem prioridade
sobre a manivela; desligue-o antes de girar. O guincho não move se o
painel estiver incompleto, se o curso estiver bloqueado ou se um chunk
necessário estiver inativo. Em vez de ficar no fundo do vão, o painel
inteiro sobe. Carregar ou descarregar a região da alavanca, por si só,
não move o painel. Ao voltar, alterne o comando para pedir outro
movimento. Um movimento solicitado antes de salvar continua pendente
se faltava carga ou se havia um bloqueio.

Referência de pesquisa: [demonstração do extensor vertical em uma porta de pistões](https://www.youtube.com/watch?v=pZhJRU44Jys).
A oficina usa uma solução própria, sem importar mapa, código ou assets.

A validação deste recorte é no Godot 4.7.2 headless, não em janela
do Windows. Não habilita a oficina nas sessões LAN.
