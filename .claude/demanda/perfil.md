# Perfil — Funances 2 (app novo em lib/novo)

contexto:
  - .claude/demanda/checklist.md
  - docs/funances2/etapas-3-a-6.md   # visão das telas e regras do app novo
specs: docs/funances2/specs; índice: nenhum; modelo: padrão da skill
checklist: .claude/demanda/checklist.md

repositorios:
  - nome: funances (raiz)
    papel: app Flutter único (celular + web + macOS); backend em functions/ (Node 22, TypeScript)
    build: flutter analyze lib/novo test/novo
    teste: flutter test   # a suíte inteira: test/design_hygiene_test.dart vale para lib/novo também; um arquivo: flutter test test/novo/<x>_test.dart
    base: main (commits direto no main; publicação só por tag v*)
    referencias:
      regra pura (sem Flutter, testável): lib/novo/regras/cenario.dart + test/novo/cenario_test.dart
      bloco da tela inicial: lib/novo/telas/cenario.dart (BlocoDoComprometimento, BlocoDasPendencias)
      folha de detalhe: abrirFolha em lib/novo/telas/cenario.dart (_DetalheDoComprometimento)
      tema/cores/textos: lib/novo/tema/tema_novo.dart; peças: lib/novo/telas/pecas.dart

diff_ignorar: [pubspec.lock, functions/package-lock.json, "**/*.freezed.dart", "**/*.g.dart", build/, .claude/worktrees/]

sinais_porte:
  M: [consulta Firestore nova (exige índice em firebase/firestore.indexes.json), campo novo em documento]
  G: [mexe em functions/ ou em dado existente de produção]

qa: emuladores locais (preview "emuladores" + semente functions/lib/scripts/semear_emulador.js) e web com --dart-define=EMULADORES=true (preview "app-novo", porta 8123). NÃO existe ambiente de testes publicado; funances2-testes é PRODUÇÃO.
release: tag vX.Y.Z no main publica em produção (CI deploy-testes.yml). Fora do escopo da demanda; só com ok do dono.
