# Transporte solo · Cuboterra 0.1.3.7

**Barco.** A e D comandam os remos; A+D avança reto. W/S não remam. Empurre o
casco contra a criatura, ou empurre a criatura na direção do casco. Uma vaga
é do piloto e outra do passageiro. O contato aceita fauna terrestre comum,
zumbi e esqueleto, mas não inclui chefes, moradores, criaturas voadoras ou
aquáticas. Agache e clique direito no barco com a mão vazia para liberar o
passageiro num espaço livre. O casco pode continuar navegando com passageiro
e piloto; não atravessa um teto que não comporte o passageiro. A associação
fica gravada no save do barco. Se o teto bloquear a volta de um passageiro,
a vaga fica reservada; mova o barco para um trecho livre. A sela e a carga
continuam salvas.

**Carrinho de mina.** No Criativo, procure em Utilidades. Na Sobrevivência,
use a bancada: trilhos saem em lotes de oito com ferro e um graveto; o
carrinho usa ferro e tábua. Clique com o botão direito na face de cima de
um piso firme para instalar cada trilho. Peças adjacentes formam reta ou
curva plana. Mire no trilho e clique com o carrinho; então clique nele para
montar. W avança, S inverte, Shift desembarca. Andar contra um carrinho vazio
também o empurra. Agache e clique direito com mão vazia para desmontar trilho
ou recolher o carrinho. Suporte quebrado derruba o trilho.

Não há rampas, cruzamentos, trilhos elétricos, acoplamento ou sincronização
LAN neste primeiro recorte. O carrinho para no fim da linha e antes de
chunks inativos. Ocupado, o carrinho também para antes de um teto baixo. A ferrovia é salva em um registro aditivo; nenhum byte
de bloco foi reutilizado. O carrinho reaparece parado, sem um jogador já
montado. No Godot 4.8 headless, o ensaio `tools/check_transport_solo.gd`
cobre colocação, curva entre chunks, embarque, contato por empurrão e a
reabertura com carrinho, trilho e passageiro.
