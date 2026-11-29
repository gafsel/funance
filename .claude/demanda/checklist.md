# Checklist — Funances 2

- Texto da interface em português do Brasil, frase curta, sem jargão contábil; o app fala com a pessoa ("você").
- Valores sempre em centavos (int) e formatados com `reais()` de regras/formatos.dart; nunca double para dinheiro.
- Regra de cálculo nova mora em lib/novo/regras/ (Dart puro, sem Flutter) e ganha teste em test/novo/.
- Cores e tamanhos só pelo tema (`Cores.de`, `Textos`, `Espacos`, `Raios`); nada de Color(0x...) solto na tela.
- Toda tela tem versão celular e web (`ehMesa`, `ehTelaLarga`): arejada no celular, densa na web.
- Consulta Firestore nova sai com índice em firebase/firestore.indexes.json (origem: HUD vazio em produção, 2026-09).
- Repositório é público: nada de nome de espaço, valor ou descrição de lançamento real em código, teste ou commit.
- Comentários explicam o porquê, em português, no tom dos existentes.
- Não mexer em lib/features/ nem lib/core/ (app antigo).
- Um mesmo rótulo de valor ("Faltam", "Sobram") na mesma tela vem da mesma regra; duas contas diferentes com o mesmo nome confundem (origem: QA da v2.3, livre × comprometimento).
