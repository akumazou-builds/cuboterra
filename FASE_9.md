# Fase 9 · Idiomas · 0.1.3.9

Base: `3b8f0d334c4d00f4abc945792fd2c33f54ada96f` (fase 8), Godot Standard 4.8,
renderer Compatibility. A fase começa pelos menus de entrada e configuração.

## Primeiro incremento

- Inglês em perfis novos ou antigos sem preferência. Em **Settings → Interface
  → Language**, escolha English, Español, Português (Brasil) ou 简体中文.
- Menu inicial, criação, lista e detalhes de mundos, configurações e pausa
  principal alternam sem reiniciar. A preferência é local; não é sincronizada
  via LAN e não muda IDs, atalhos, nomes de mundos nem dados do save.
- Textos ausentes no catálogo mantêm o português original. Inventário, itens,
  receitas, HUD, quests, chat, diálogos de LAN e editor de personagem ainda
  precisam de um passe próprio.
- O catálogo UTF-8 fica em `assets/i18n/front_end.tsv`. Traduza a frase antes da
  interpolação, preserve os parâmetros e não traduza nomes escritos pelo
  jogador, IDs ou comandos. Há uma variante integrada de Noto Sans CJK SC com
  os caracteres do catálogo atual; amplie-a quando o catálogo ganhar glifos.
  Texto livre continua recorrendo às fontes instaladas para glifos não inclusos.
  A fonte original é do [projeto Noto CJK](https://github.com/notofonts/noto-cjk);
  o subconjunto renomeado é distribuído com a licença OFL 1.1 ao lado.

## Validação

- `tools/check_localization.gd`: 23 verificações com a cena principal e a
  pausa reais, incluindo os quatro idiomas, interpolação, nomes literais,
  fallback e 311 glifos chineses do catálogo. Segunda execução com
  `-- reopen`: 2 verificações sobre a escolha persistida, tecla e limite de FPS.
  Para rodar, use um perfil descartável em `XDG_DATA_HOME` sob /tmp.
- Export-pack do preset Windows incluiu o catálogo, a licença e a fonte.
  O PCK abriu em Godot 4.8 headless; não houve teste gráfico no Windows.
  Houve um aviso no encerramento headless sobre dois objetos de áudio WAV;
  não é uma verificação de reprodução audível.
- Auditoria dos fontes: 339 itens criativos e 228 receitas, sem falhas.
- Pendente: conferir cortes, glifos e encadeamento de telas em janela no
  Windows em 1280×720 e nas escalas de UI permitidas; passar pelas telas de
  idioma incompletas antes de considerar a fase fechada.
