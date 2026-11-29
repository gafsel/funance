import 'package:flutter_test/flutter_test.dart';
import 'package:funances/novo/modelo/modelos.dart';
import 'package:funances/novo/regras/cenario.dart';
import 'package:funances/novo/regras/faturas.dart';
import 'package:funances/novo/regras/livre.dart';
import 'package:funances/novo/regras/organizacao.dart';

const hoje = '2026-11-16';

Lancamento l(String id, String tipo, int centavos, String data, {bool pago = true, String conta = 'cc', String? destino}) => Lancamento(
      id: id,
      tipo: tipo,
      descricao: id,
      previstoCentavos: pago ? null : centavos,
      realizadoCentavos: pago ? centavos : null,
      data: data,
      dataEfetiva: pago ? data : null,
      situacao: pago ? 'efetivado' : 'previsto',
      contaId: conta,
      contaDestinoId: destino,
    );

Categoria cat(String id, {int? limite, String? grupo = 'conforto'}) =>
    Categoria(id: id, nome: id[0].toUpperCase() + id.substring(1), tipo: 'saida', limiteMensalCentavos: limite, grupo: grupo);

ResumoMes resumo(Map<String, int> gastos, {String mes = '2026-11'}) => ResumoMes(
      mes: mes,
      deltaPorConta: const {},
      categorias: {for (final e in gastos.entries) e.key: (0, e.value)},
    );

void main() {
  group('comprometimento do mês', () {
    const contas = {
      'cc': Conta(id: 'cc', nome: 'Conta', tipo: 'corrente'),
      'cartao': Conta(id: 'cartao', nome: 'Cartão', tipo: 'cartao'),
    };
    final fatura = SituacaoDaFatura(
      const Fatura(id: 'f', contaId: 'cartao', vencimento: '2026-11-10', fechamento: '2026-11-04', inicio: '2026-10-04', fim: '2026-11-03', totalCentavos: 100000, pagoCentavos: 100000),
      20000,
      hoje,
    );

    test('soma o que sai das contas e as faturas que vencem no mês; compra no cartão e transferência ficam de fora', () {
      final c = calcularComprometimento(
        mes: '2026-11',
        contas: contas,
        faturas: [fatura],
        lancamentos: [
          l('salario', 'entrada', 700000, '2026-11-05'),
          l('freela', 'entrada', 70000, '2026-11-21', pago: false),
          l('aluguel', 'saida', 210000, '2026-11-06'),
          l('luz', 'saida', 18000, '2026-11-18', pago: false),
          l('mercado no cartão', 'saida', 40000, '2026-11-08', conta: 'cartao'),
          l('pagamento da fatura', 'transferencia', 100000, '2026-11-10', destino: 'cartao'),
          l('do mês passado', 'saida', 5000, '2026-10-30'),
        ],
      );
      expect(c.entraCentavos, 770000);
      expect(c.contasCentavos, 228000);
      // A fatura conta pelo devido: as compras mais o que veio da anterior.
      expect(c.faturasCentavos, 120000);
      expect(c.sobraCentavos, 422000);
      expect(c.percentual, 45);
    });

    test('sem entrada não há percentual', () {
      expect(calcularComprometimento(mes: '2026-11', contas: contas, faturas: const [], lancamentos: const []).percentual, isNull);
    });

    test('no déficit, a barra vai até o comprometido e o marco fica no que entra', () {
      final c = calcularComprometimento(
        mes: '2026-11',
        contas: contas,
        faturas: [fatura],
        lancamentos: [
          l('salario', 'entrada', 300000, '2026-11-05'),
          l('aluguel', 'saida', 210000, '2026-11-06'),
        ],
      );
      // Entra 3 mil; tem destino 2.100 das contas mais 1.200 da fatura.
      expect(c.comprometidoCentavos, 330000);
      expect(c.excessoCentavos, 30000);
      expect(c.baseCentavos, 330000);
      expect(c.marco, closeTo(300000 / 330000, 1e-9));
      expect(c.semRenda, isFalse);
    });

    test('com sobra, o marco é o fim da barra e não há excesso', () {
      final c = calcularComprometimento(
        mes: '2026-11',
        contas: contas,
        faturas: const [],
        lancamentos: [l('salario', 'entrada', 300000, '2026-11-05'), l('aluguel', 'saida', 210000, '2026-11-06')],
      );
      expect(c.excessoCentavos, 0);
      expect(c.baseCentavos, 300000);
      expect(c.marco, 1.0);
    });

    test('a fatura aberta fica separada das fechadas', () {
      // Fecha no dia 20: em 16/11 ainda recebe compras.
      final aberta = SituacaoDaFatura(
        const Fatura(id: 'g', contaId: 'cartao', vencimento: '2026-11-28', fechamento: '2026-11-20', inicio: '2026-10-20', fim: '2026-11-19', totalCentavos: 45000),
        0,
        hoje,
      );
      final c = calcularComprometimento(mes: '2026-11', contas: contas, faturas: [fatura, aberta], lancamentos: const []);
      expect(c.faturasCentavos, 165000);
      expect(c.faturaAbertaCentavos, 45000);
      expect(c.faturasFechadasCentavos, 120000);
    });

    test('na fatura aberta, o que veio da anterior não conta como ajustável', () {
      Fatura aberta(int total) => Fatura(id: 'g', contaId: 'cartao', vencimento: '2026-11-28', fechamento: '2026-11-20', inicio: '2026-10-20', fim: '2026-11-19', totalCentavos: total);
      // Rotativo de 30 mil da anterior: só as compras do ciclo dá para segurar.
      final rotativo = calcularComprometimento(mes: '2026-11', contas: contas, faturas: [SituacaoDaFatura(aberta(45000), 30000, hoje)], lancamentos: const []);
      expect(rotativo.faturasCentavos, 75000);
      expect(rotativo.faturaAbertaCentavos, 45000);
      expect(rotativo.faturasFechadasCentavos, 30000);
      // Crédito de 10 mil da anterior: o ajustável é o próprio devido.
      final credito = calcularComprometimento(mes: '2026-11', contas: contas, faturas: [SituacaoDaFatura(aberta(45000), -10000, hoje)], lancamentos: const []);
      expect(credito.faturasCentavos, 35000);
      expect(credito.faturaAbertaCentavos, 35000);
      expect(credito.faturasFechadasCentavos, 0);
    });

    test('sem renda, vale o total comprometido e não há marco', () {
      final c = calcularComprometimento(
        mes: '2026-11',
        contas: contas,
        faturas: [fatura],
        lancamentos: [l('aluguel', 'saida', 210000, '2026-11-06')],
      );
      expect(c.semRenda, isTrue);
      expect(c.comprometidoCentavos, 330000);
      expect(c.marco, isNull);
      expect(c.percentual, isNull);
    });
  });

  group('quanto ainda dá', () {
    final categorias = [cat('restaurantes', limite: 50000), cat('lazer', limite: 30000), cat('mercado', limite: 90000, grupo: 'essencial'), cat('compras'), cat('assinaturas')];
    final gasto = resumo({'restaurantes': 56000, 'lazer': 25500, 'mercado': 48000, 'compras': 12000, 'assinaturas': 6000});

    test('só entra quem tem limite, do mais crítico para o mais folgado', () {
      final restos = restosPorCategoria(gasto, categorias);
      expect(restos.map((r) => r.categoriaId), ['restaurantes', 'lazer', 'mercado']);
      expect(restos[0].passou, isTrue);
      expect(restos[0].restaCentavos, -6000);
      expect(restos[1].perto, isTrue);
      expect(restos[2].perto, isFalse);
    });

    test('o resto do estilo de vida usa o teto do grupo menos os limites já dados', () {
      // Teto de 150 mil; restaurantes e lazer já têm 80 mil: sobram 70 mil para as sem limite.
      final resto = restoDoEstiloDeVida(gasto, categorias, 150000)!;
      expect(resto.limiteCentavos, 70000);
      expect(resto.gastoCentavos, 18000);
      expect(resto.restaCentavos, 52000);
      expect(restoDoEstiloDeVida(gasto, categorias, null), isNull);
      expect(restoDoEstiloDeVida(gasto, [cat('lazer', limite: 30000)], 150000), isNull);
    });

    test('o ajuste do mês entra somado ao limite', () {
      final restos = restosPorCategoria(gasto, categorias, ajustes: {'restaurantes': 10000, 'mercado': -10000});
      final porId = {for (final r in restos) r.categoriaId: r};
      expect(porId['restaurantes']!.limiteCentavos, 60000);
      expect(porId['restaurantes']!.passou, isFalse);
      expect(porId['mercado']!.limiteCentavos, 80000);
      expect(porId['lazer']!.limiteCentavos, 30000);
      // Com o reforço, restaurantes sai do estouro e fica só perto do limite.
      expect(porId['restaurantes']!.perto, isTrue);
    });

    test('atingir o limite já conta como estourado', () {
      expect(const Resto(categoriaId: 'x', limiteCentavos: 30000, gastoCentavos: 30000).passou, isTrue);
      expect(const Resto(categoriaId: 'x', limiteCentavos: 30000, gastoCentavos: 29999).passou, isFalse);
      expect(const Resto(categoriaId: null, limiteCentavos: 0, gastoCentavos: 0).passou, isFalse);
    });
  });

  group('limites do mês', () {
    final restaurantes = cat('restaurantes', limite: 50000);
    final lazer = cat('lazer', limite: 30000);
    ResumoMes mes(String m, int gasto) => resumo({'restaurantes': gasto}, mes: m);

    test('passa sempre: passou neste mês e em dois dos três anteriores', () {
      final resumos = [mes('2026-11', 56000), mes('2026-10', 51000), mes('2026-09', 40000), mes('2026-08', 50000)];
      expect(passaSempre(restaurantes, resumos, '2026-11'), isTrue);
      expect(mesesAcimaDoLimite(restaurantes, resumos, '2026-11'), 3);
    });

    test('não passa sempre: só um dos anteriores passou, ou este mês não passou', () {
      final umSo = [mes('2026-11', 56000), mes('2026-10', 51000), mes('2026-09', 40000), mes('2026-08', 30000)];
      expect(passaSempre(restaurantes, umSo, '2026-11'), isFalse);
      final esteNao = [mes('2026-11', 30000), mes('2026-10', 51000), mes('2026-09', 52000), mes('2026-08', 53000)];
      expect(passaSempre(restaurantes, esteNao, '2026-11'), isFalse);
      // O que conta é o limite de hoje, mesmo nos meses antigos.
      expect(passaSempre(cat('restaurantes', limite: 60000), [mes('2026-11', 60000), mes('2026-10', 56000), mes('2026-09', 59000)], '2026-11'), isFalse);
    });

    test('sem histórico, não passa sempre', () {
      expect(passaSempre(restaurantes, [mes('2026-11', 56000)], '2026-11'), isFalse);
      expect(passaSempre(restaurantes, const [], '2026-11'), isFalse);
      expect(passaSempre(cat('compras'), [resumo({'compras': 99000})], '2026-11'), isFalse);
    });

    test('tirar de outra passa o valor de uma para a outra, com soma zero', () {
      final ajustes = transferirLimite(const {}, lazer, restaurantes, 6000);
      expect(ajustes, {'lazer': -6000, 'restaurantes': 6000});
      expect(ajustes.values.fold<int>(0, (s, v) => s + v), 0);
      // Uma segunda transferência soma sobre a primeira.
      final depois = transferirLimite(ajustes, restaurantes, lazer, 6000);
      expect(depois, {'lazer': 0, 'restaurantes': 0});
      final restos = restosPorCategoria(resumo({'restaurantes': 56000}), [restaurantes, lazer], ajustes: ajustes);
      expect(restos.fold<int>(0, (s, r) => s + r.limiteCentavos), 80000);
    });

    test('tirar de outra não deixa o limite de ninguém negativo', () {
      // Lazer já cedeu 25 mil: só tem 5 mil de limite para ceder.
      final ajustes = transferirLimite(const {'lazer': -25000, 'restaurantes': 25000}, lazer, restaurantes, 9000);
      expect(ajustes, {'lazer': -30000, 'restaurantes': 30000});
      expect(ajustes.values.fold<int>(0, (s, v) => s + v), 0);
      final restos = restosPorCategoria(null, [restaurantes, lazer], ajustes: ajustes);
      expect(restos.every((r) => r.limiteCentavos >= 0), isTrue);
      expect(transferirLimite(const {}, lazer, lazer, 1000), isEmpty);
      expect(transferirLimite(const {}, lazer, restaurantes, -1000), isEmpty);
    });
  });

  group('pendências', () {
    test('o que venceu e o que vence em sete dias, de saída', () {
      final p = calcularPendencias([
        l('internet', 'saida', 11990, '2026-11-13', pago: false),
        l('luz', 'saida', 18900, '2026-11-18', pago: false),
        l('longe', 'saida', 5000, '2026-11-30', pago: false),
        l('pago', 'saida', 5000, '2026-11-10'),
      ], hoje);
      expect(p.aPagarAtrasados.map((x) => x.id), ['internet']);
      expect(p.aPagarProximos.map((x) => x.id), ['luz']);
      expect(p.aPagarAtrasadoCentavos, 11990);
      expect(p.aPagarProximoCentavos, 18900);
    });

    test('entrada não entra em a pagar, nem na contagem nem no valor', () {
      final p = calcularPendencias([
        l('luz', 'saida', 18900, '2026-11-18', pago: false),
        l('freela', 'entrada', 120000, '2026-11-21', pago: false),
        l('estorno', 'entrada', 4000, '2026-11-10', pago: false),
      ], hoje);
      expect(p.aPagarAtrasados, isEmpty);
      expect(p.aPagarAtrasadoCentavos, 0);
      expect(p.aPagarProximos.map((x) => x.id), ['luz']);
      expect(p.aPagarProximoCentavos, 18900);
    });

    test('entrada atrasada e entrada próxima vão para a receber, as atrasadas primeiro', () {
      final p = calcularPendencias([
        l('freela', 'entrada', 120000, '2026-11-21', pago: false),
        l('estorno', 'entrada', 4000, '2026-11-10', pago: false),
        l('reembolso', 'entrada', 2500, '2026-11-16', pago: false),
        l('recebida', 'entrada', 9000, '2026-11-12'),
      ], hoje);
      expect(p.aReceberAtrasados.map((x) => x.id), ['estorno']);
      expect(p.aReceberProximos.map((x) => x.id), ['reembolso', 'freela']);
      expect(p.aReceberAtrasadoCentavos, 4000);
      expect(p.aReceberProximoCentavos, 122500);
      expect(p.aReceber.map((x) => x.id), ['estorno', 'reembolso', 'freela']);
    });

    test('o limite é hoje mais sete dias, inclusive; hoje não é atraso', () {
      final p = calcularPendencias([
        l('ontem', 'saida', 100, '2026-11-15', pago: false),
        l('hoje', 'saida', 200, '2026-11-16', pago: false),
        l('no-limite', 'saida', 300, '2026-11-23', pago: false),
        l('passou-do-limite', 'saida', 400, '2026-11-24', pago: false),
        l('entrada-no-limite', 'entrada', 500, '2026-11-23', pago: false),
        l('entrada-fora', 'entrada', 600, '2026-11-24', pago: false),
      ], hoje);
      expect(p.aPagarAtrasados.map((x) => x.id), ['ontem']);
      expect(p.aPagarProximos.map((x) => x.id), ['hoje', 'no-limite']);
      expect(p.aReceberProximos.map((x) => x.id), ['entrada-no-limite']);
      expect(p.aReceberAtrasados, isEmpty);
    });
  });

  group('para hoje', () {
    LivreParaGastar livre({int renda = 500000, int compromissos = 300000, int metas = 50000, int gasto = 0}) => LivreParaGastar(
          rendaCentavos: renda,
          compromissosCentavos: compromissos,
          metasCentavos: metas,
          gastoCentavos: gasto,
          diasRestantes: 15,
        );

    List<ItemParaHoje> montar(
      List<Lancamento> previstos, {
      bool revisaoFeita = true,
      int passos = 0,
      LivreParaGastar? livreDoMes,
      bool pausadas = false,
    }) =>
        itensParaHoje(
          pendencias: calcularPendencias(previstos, hoje),
          hoje: hoje,
          revisaoFeita: revisaoFeita,
          passosSemConferir: passos,
          livre: livreDoMes ?? livre(),
          metasPausadas: pausadas,
        );

    test('vazio quando não há nada', () {
      expect(montar(const []), isEmpty);
    });

    test('a ordem: atrasados, vence hoje, mês apertado, metas pausadas, conferência e revisão', () {
      final itens = montar(
        [
          l('hoje', 'saida', 200, hoje, pago: false),
          l('ontem', 'saida', 100, '2026-11-15', pago: false),
          l('anteontem', 'saida', 100, '2026-11-14', pago: false),
        ],
        revisaoFeita: false,
        passos: 2,
        livreDoMes: livre(compromissos: 480000, gasto: 50000),
        pausadas: true,
      );
      expect(itens.map((i) => i.tipo), [
        TipoParaHoje.atrasada,
        TipoParaHoje.atrasada,
        TipoParaHoje.venceHoje,
        TipoParaHoje.mesApertado,
        TipoParaHoje.metasPausadas,
        TipoParaHoje.conferencia,
        TipoParaHoje.revisao,
      ]);
      expect(itens.where((i) => i.lancamento != null).map((i) => i.lancamento!.id), ['anteontem', 'ontem', 'hoje']);
      expect(itens.firstWhere((i) => i.tipo == TipoParaHoje.conferencia).passos, 2);
    });

    test('vence hoje entra e amanhã não', () {
      final itens = montar([
        l('hoje', 'saida', 200, hoje, pago: false),
        l('amanha', 'saida', 300, '2026-11-17', pago: false),
      ]);
      expect(itens.map((i) => (i.tipo, i.lancamento?.id)), [(TipoParaHoje.venceHoje, 'hoje')]);
    });

    test('recebimento não entra, nem atrasado nem de hoje', () {
      final itens = montar([
        l('freela', 'entrada', 120000, hoje, pago: false),
        l('estorno', 'entrada', 4000, '2026-11-10', pago: false),
      ]);
      expect(itens, isEmpty);
    });

    test('mês apertado só com renda e metas maiores que zero', () {
      // Precisa faltar dinheiro (livre < 0), ter renda lançada e metas a pausar.
      final apertado = livre(renda: 500000, compromissos: 480000, metas: 50000);
      expect(apertado.livreCentavos, -30000);
      final itens = montar(const [], livreDoMes: apertado);
      expect(itens.map((i) => i.tipo), [TipoParaHoje.mesApertado]);
      expect(itens.single.faltaCentavos, 30000);
      expect(itens.single.liberaCentavos, 50000);

      expect(montar(const [], livreDoMes: livre(renda: 0, compromissos: 100000, metas: 50000)), isEmpty);
      expect(montar(const [], livreDoMes: livre(renda: 500000, compromissos: 600000, metas: 0)), isEmpty);
      // Com folga no mês, nada a avisar.
      expect(montar(const [], livreDoMes: livre()), isEmpty);
    });
  });

  group('organização', () {
    test('o convite volta a cada três meses e adiar segura por trinta dias', () {
      expect(horaDeOrganizar(hoje: hoje), isTrue);
      expect(horaDeOrganizar(hoje: hoje, feitaEm: '2026-09-20'), isFalse);
      expect(horaDeOrganizar(hoje: hoje, feitaEm: '2026-08-31'), isTrue);
      expect(horaDeOrganizar(hoje: hoje, adiadaEm: '2026-11-01'), isFalse);
      expect(horaDeOrganizar(hoje: hoje, adiadaEm: '2026-10-10'), isTrue);
    });

    test('reparte o teto na proporção do que cada categoria costuma gastar', () {
      final s = sugerirLimites(
        rendaCentavos: 1000000, fixosCentavos: 500000, metasCentavos: 100000, percentualDoEstilo: 30,
        mediaPorCategoria: {'restaurantes': 300000, 'lazer': 100000, 'sem historico': 0},
      );
      // 30% seriam 300 mil, que cabem no que sobra (400 mil).
      expect(s.tetoCentavos, 300000);
      expect(s.limites, {'restaurantes': 225000, 'lazer': 75000});
      expect(s.aviso, isNull);
    });

    test('o teto é o que sobra quando os fixos e as metas apertam', () {
      final s = sugerirLimites(
        rendaCentavos: 1000000, fixosCentavos: 700000, metasCentavos: 150000, percentualDoEstilo: 30,
        mediaPorCategoria: {'restaurantes': 300000},
      );
      expect(s.tetoCentavos, 150000);
      expect(s.limites, {'restaurantes': 150000});
    });

    test('quem já gasta menos que o teto fica com o que costuma gastar', () {
      final s = sugerirLimites(
        rendaCentavos: 1000000, fixosCentavos: 300000, metasCentavos: 0, percentualDoEstilo: 30,
        mediaPorCategoria: {'lazer': 43700},
      );
      expect(s.limites, {'lazer': 43000});
    });

    test('sem renda ou sem sobra, avisa em vez de sugerir', () {
      expect(sugerirLimites(rendaCentavos: 0, fixosCentavos: 0, metasCentavos: 0, percentualDoEstilo: 30, mediaPorCategoria: const {}).aviso, isNotNull);
      final apertado = sugerirLimites(rendaCentavos: 500000, fixosCentavos: 450000, metasCentavos: 80000, percentualDoEstilo: 30, mediaPorCategoria: {'lazer': 10000});
      expect(apertado.limites, isEmpty);
      expect(apertado.aviso, contains('já tomam toda a renda'));
    });
  });
}
