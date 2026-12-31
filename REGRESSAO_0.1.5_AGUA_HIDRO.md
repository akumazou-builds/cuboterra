# Cuboterra 0.1.5 · Água corrente e geração hidráulica

Base: `1ae8669f4c7b1b15e8987ddd68333e073ea5e807`, Eletricidade, 31/12/2026. A correção mantém a main, o mundo real e a UI sem mudanças.

## Regras

- Duas fontes reais no mesmo nível, com suporte sólido ou de fonte sob o vazio, permitem regenerar uma fonte. Somente corrente ou queda não conta como fonte. Uma fonte isolada mantém a corrente finita; sua retirada permite drenar a corrente não promovida.
- Na água profunda a coluna de fonte também sustenta a corrente lateral. Chunks e índices de retomada são mantidos; não se implanta varredura global.
- Hidrelétrica: 4 unidades/s quando a tomada adjacente recebe corrente real; zero se água parada, órfã, distante ou fora da região ativa. Barragem e reabertura provocam atualização por evento, inclusive quando o ID da água da tomada não mudou. Rodas preferem a face horizontal alimentada.

## Godot 4.8 headless (Linux)

Comparação do mesmo teste `tools/check_water_hydro_regression.gd`, perfis temporários, sem arquivos pessoais. Base: 91/111 verificações. Candidata: 111/111. Os 20 erros da base ocorreram na recuperação da água profunda, regeneração de fontes, retomada de fonte, corrente da tomada, ID órfão e persistência. São verificados mundo clássico e Mundo Vivo nas alturas 64, -12 e 160, divisa x=0, corrente de sete níveis, barreira/reabertura, drenagem, ativação/desativação, geração e gravação/reabertura dos chunks em disco.

- `tools/check_water_rivers.gd`: 329/329; aviso de ObjectDB ao sair, sem falha nas verificações.
- `tools/check_silent_lake_water.gd`: 15/15. A abertura de controle exige fonte plena se duas fontes a sustentam; exige corrente parcial se não. A contenção continua sendo testada.

- Fontes elétricas: 44/44, incluindo roda orientada, queda alimentada, corte por barragem antes da drenagem e ausência de timer ocioso.
- Núcleo elétrico: 17/17; integração elétrica: 31/31; moinho e farol: 22 verificações sem falha.

## Web / iPhone (Node e build local)

- 112/112 testes Node aprovados, incluindo 12 novos casos de rio: seed 121126, buraco em divisa de chunk, sólido preservado, fontes duplas, corrente de fonte única, recolhimento e drenagem, recuperação de edição antiga, queda sem suporte, reativação, fila de mais de 200 edições, fonte móvel acionando a roda e fluxo órfão temporariamente retido que não aciona energia.
- Atualização acionada por eventos de bloco/chunk; índices locais e fila limitada a 96 edições por passagem. O navegador conserva 24 fontes artificiais, 768 células correntes e 768 raízes naturais/promovidas ativas. A presença do campo opcional roots continua compatível com saves antigos que não o incluem; uma edição local antiga de ar/água é reavaliada uma vez ao carregar.
- A corrente e as fontes guardam a aparência comum da água na Web. O fluxo visualmente retido em divisa não pode gerar enquanto sua origem está descarregada. A tomada usa leitura distinta daquela usada pelo balde.
- Build PC e iPhone: HTML idêntico, 7.866.712 bytes, SHA-256 7c04d38987d305ae6107f487f927ed6c64e6cdd16b7611a3b67504f656db423b. A abertura gráfica em Chromium não foi possível no ambiente; não houve teste em Safari físico nem publicação dos Sites nesta rodada.

## Limites

A confirmação gráfica e de desempenho em Windows, o Safari físico e a LAN entre PCs permanecem pendentes. Não atribuir a todos os rios naturais uma vazão física: água de fonte em equilíbrio permanece parada, mesmo que esteja num rio. A rede elétrica continua de mundo solo.
