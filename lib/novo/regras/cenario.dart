import '../modelo/modelos.dart';
import 'distribuicao.dart';
import 'faturas.dart';
import 'formatos.dart';
import 'livre.dart';

/// A "foto" do mês que abre o app: quanto do que entra já tem destino, o
/// que ainda dá para gastar em cada categoria com limite e o que está
/// atrasado ou para vencer.

/// Do dinheiro que entra no mês, quanto já tem destino. Olha o caixa: o que
/// sai das contas (pago ou a pagar) e as faturas que vencem no mês. A parte
/// das faturas é a que se consegue ajustar gastando menos no cartão.
class Comprometimento {
  const Comprometimento({
    required this.entraCentavos,
    required this.contasCentavos,
    required this.faturasCentavos,
    this.faturaAbertaCentavos = 0,
  });

  /// Entradas do mês: o recebido mais o que ainda se espera receber.
  final int entraCentavos;

  /// Saídas do mês fora do cartão, pagas ou agendadas.
  final int contasCentavos;

  /// Faturas com vencimento no mês, com o que veio da anterior.
  final int faturasCentavos;

  /// Dessas faturas, as compras das que ainda estão abertas. É a única parte
  /// que dá para segurar agora; as fechadas e o que veio da anterior já têm
  /// valor certo.
  final int faturaAbertaCentavos;

  int get faturasFechadasCentavos => faturasCentavos - faturaAbertaCentavos;
  int get comprometidoCentavos => contasCentavos + faturasCentavos;
  int get sobraCentavos => entraCentavos - comprometidoCentavos;

  /// O que passa do que entra: o tamanho do buraco no déficit.
  int get excessoCentavos => sobraCentavos < 0 ? -sobraCentavos : 0;

  /// Sem entrada lançada não há com o que comparar: vale só o total.
  bool get semRenda => entraCentavos <= 0;

  /// O que a barra inteira representa: o maior entre o que entra e o que já
  /// tem destino. Assim o déficit aparece além do marco, em vez de sumir.
  int get baseCentavos => entraCentavos > comprometidoCentavos ? entraCentavos : comprometidoCentavos;

  /// Onde fica o marco do que entra na barra, de 0 a 1. Nulo sem renda.
  double? get marco => semRenda || baseCentavos <= 0 ? null : entraCentavos / baseCentavos;

  /// Parte do que entra que já tem destino, em pontos percentuais. Nulo sem
  /// entrada para comparar.
  int? get percentual => entraCentavos <= 0 ? null : (comprometidoCentavos * 100 / entraCentavos).round();
}

Comprometimento calcularComprometimento({
  required String mes,
  required Iterable<Lancamento> lancamentos,
  required Map<String, Conta> contas,
  required Iterable<SituacaoDaFatura> faturas,
}) {
  var entra = 0;
  var sai = 0;
  for (final l in lancamentos) {
    if (l.ehTransferencia || l.situacao == 'cancelado') continue;
    // Vale o mês em que o dinheiro se move: o do pagamento, se já houve.
    if (!l.dia.startsWith(mes)) continue;
    if (l.ehEntrada) {
      entra += l.valorCentavos;
    } else if (!(contas[l.contaId]?.ehCartao ?? false)) {
      // Compra no cartão não sai do caixa agora: ela está dentro da fatura.
      sai += l.valorCentavos;
    }
  }
  var devidoEmFaturas = 0;
  var emAberto = 0;
  for (final s in faturas) {
    if (s.fatura.vencimento.startsWith(mes) && s.devidoCentavos > 0) {
      devidoEmFaturas += s.devidoCentavos;
      if (s.aberta) {
        // Só as compras do ciclo dá para segurar: o que veio da anterior
        // (rotativo) já está devido. Com crédito, vale o próprio devido.
        final compras = s.fatura.totalCentavos > 0 ? s.fatura.totalCentavos : 0;
        emAberto += compras < s.devidoCentavos ? compras : s.devidoCentavos;
      }
    }
  }
  return Comprometimento(entraCentavos: entra, contasCentavos: sai, faturasCentavos: devidoEmFaturas, faturaAbertaCentavos: emAberto);
}

/// Quanto ainda dá numa categoria com limite (ou no resto do estilo de vida).
class Resto {
  const Resto({required this.categoriaId, required this.limiteCentavos, required this.gastoCentavos});

  /// Nulo para a linha "o resto do estilo de vida".
  final String? categoriaId;
  final int limiteCentavos;
  final int gastoCentavos;

  int get restaCentavos => limiteCentavos - gastoCentavos;
  /// Atingiu ou ultrapassou o limite.
  bool get passou => gastoCentavos > 0 && gastoCentavos >= limiteCentavos;
  bool get perto => !passou && limiteCentavos > 0 && gastoCentavos * 5 >= limiteCentavos * 4;
  double get fracao => limiteCentavos <= 0 ? 1 : (gastoCentavos / limiteCentavos).clamp(0.0, 1.0);
}

/// As categorias de saída com limite definido, as mais críticas primeiro:
/// quem passou, depois quem está perto, depois o resto pela parte usada.
///
/// `ajustes` é o que cada categoria ganhou ou cedeu só neste mês ("tirar de
/// outra"); entra somado ao limite.
List<Resto> restosPorCategoria(ResumoMes? resumo, Iterable<Categoria> categorias, {Map<String, int> ajustes = const {}}) {
  final restos = [
    for (final c in categorias)
      if (c.tipo == 'saida' && !c.arquivada && (c.limiteMensalCentavos ?? 0) > 0)
        Resto(
          categoriaId: c.id,
          limiteCentavos: _limiteEfetivo(c, ajustes),
          gastoCentavos: resumo?.categorias[c.id]?.$2 ?? 0,
        ),
  ];
  int peso(Resto r) => r.passou ? 0 : (r.perto ? 1 : 2);
  restos.sort((a, b) {
    final porPeso = peso(a).compareTo(peso(b));
    return porPeso != 0 ? porPeso : b.fracao.compareTo(a.fracao);
  });
  return restos;
}

/// O limite da categoria com o ajuste do mês, nunca abaixo de zero.
int _limiteEfetivo(Categoria c, Map<String, int> ajustes) {
  final limite = (c.limiteMensalCentavos ?? 0) + (ajustes[c.id] ?? 0);
  return limite < 0 ? 0 : limite;
}

/// Quantos meses olhar para trás antes de dizer que a categoria passa sempre.
const mesesParaPassarSempre = 3;

/// A categoria atingiu, no mês, o limite que tem hoje? Mês sem resumo conta
/// como não passou.
bool _passouNoMes(Categoria categoria, Map<String, ResumoMes> porMes, String mes) => Resto(
      categoriaId: categoria.id,
      limiteCentavos: categoria.limiteMensalCentavos ?? 0,
      gastoCentavos: porMes[mes]?.categorias[categoria.id]?.$2 ?? 0,
    ).passou;

/// Em quantos dos últimos meses (o `mes` e os três anteriores) a categoria
/// atingiu o limite que tem hoje.
int mesesAcimaDoLimite(Categoria categoria, Iterable<ResumoMes> resumos, String mes) {
  if ((categoria.limiteMensalCentavos ?? 0) <= 0) return 0;
  final porMes = {for (final r in resumos) r.mes: r};
  return [for (var i = 0; i <= mesesParaPassarSempre; i++) somarMeses(mes, -i)].where((m) => _passouNoMes(categoria, porMes, m)).length;
}

/// A categoria passa do limite todo mês: passou neste e em pelo menos dois
/// dos três anteriores, contra o limite atual. Aí o limite é que está errado,
/// e a ação certa é ajustá-lo; nos outros casos, tirar de outra categoria.
bool passaSempre(Categoria categoria, Iterable<ResumoMes> resumos, String mes) {
  if ((categoria.limiteMensalCentavos ?? 0) <= 0) return false;
  final porMes = {for (final r in resumos) r.mes: r};
  if (!_passouNoMes(categoria, porMes, mes)) return false;
  final anteriores = [for (var i = 1; i <= mesesParaPassarSempre; i++) somarMeses(mes, -i)];
  return anteriores.where((m) => _passouNoMes(categoria, porMes, m)).length >= 2;
}

/// Passa `centavos` do limite de `de` para o de `para`, só neste mês.
/// Devolve o mapa novo de ajustes: o que um ganha o outro cede, e a soma dos
/// limites não muda. Nunca tira mais do que `de` tem de limite, para nenhum
/// ficar negativo. As duas categorias ficam no mapa mesmo com ajuste zero:
/// a marca é gravada com merge, e uma chave apagada não zeraria a gravada.
Map<String, int> transferirLimite(Map<String, int> ajustes, Categoria de, Categoria para, int centavos) {
  final novo = {...ajustes};
  if (de.id == para.id || centavos <= 0) return novo;
  final disponivel = _limiteEfetivo(de, ajustes);
  final valor = centavos > disponivel ? disponivel : centavos;
  novo[de.id] = (ajustes[de.id] ?? 0) - valor;
  novo[para.id] = (ajustes[para.id] ?? 0) + valor;
  return novo;
}

/// O que sobra do teto do estilo de vida para as categorias SEM limite
/// próprio: o teto do grupo menos os limites já dados às outras. Nulo quando
/// não há teto conhecido ou nenhuma categoria sem limite.
Resto? restoDoEstiloDeVida(ResumoMes? resumo, Iterable<Categoria> categorias, int? tetoDoGrupoCentavos) {
  if (tetoDoGrupoCentavos == null || tetoDoGrupoCentavos <= 0) return null;
  final doGrupo = categorias.where((c) => c.tipo == 'saida' && !c.arquivada && grupoDa(c) == 'conforto').toList();
  final semLimite = doGrupo.where((c) => (c.limiteMensalCentavos ?? 0) <= 0).toList();
  if (semLimite.isEmpty) return null;
  final jaDistribuido = doGrupo.fold<int>(0, (s, c) => s + ((c.limiteMensalCentavos ?? 0) > 0 ? c.limiteMensalCentavos! : 0));
  final limite = tetoDoGrupoCentavos - jaDistribuido;
  return Resto(
    categoriaId: null,
    limiteCentavos: limite < 0 ? 0 : limite,
    gastoCentavos: semLimite.fold<int>(0, (s, c) => s + (resumo?.categorias[c.id]?.$2 ?? 0)),
  );
}

/// O que está atrasado e o que vence nos próximos sete dias, com o que se
/// paga separado do que se recebe: entrada não pode inflar nem a contagem nem
/// o valor do "a pagar".
class Pendencias {
  const Pendencias({
    required this.aPagarAtrasados,
    required this.aPagarProximos,
    required this.aReceberAtrasados,
    required this.aReceberProximos,
  });
  final List<Lancamento> aPagarAtrasados;
  final List<Lancamento> aPagarProximos;
  final List<Lancamento> aReceberAtrasados;
  final List<Lancamento> aReceberProximos;

  static int _soma(List<Lancamento> ls) => ls.fold<int>(0, (s, l) => s + l.valorCentavos);
  int get aPagarAtrasadoCentavos => _soma(aPagarAtrasados);
  int get aPagarProximoCentavos => _soma(aPagarProximos);
  int get aReceberAtrasadoCentavos => _soma(aReceberAtrasados);
  int get aReceberProximoCentavos => _soma(aReceberProximos);

  /// Os recebimentos numa lista só, os atrasados primeiro.
  List<Lancamento> get aReceber => [...aReceberAtrasados, ...aReceberProximos];
}

Pendencias calcularPendencias(Iterable<Lancamento> previstos, String hoje) {
  final limite = somarDias(hoje, 7);
  final abertos = previstos.where((l) => l.previsto).toList()..sort((a, b) => a.data.compareTo(b.data));
  List<Lancamento> atrasados(bool entrada) => [for (final l in abertos) if (l.ehEntrada == entrada && l.data.compareTo(hoje) < 0) l];
  List<Lancamento> proximos(bool entrada) =>
      [for (final l in abertos) if (l.ehEntrada == entrada && l.data.compareTo(hoje) >= 0 && l.data.compareTo(limite) <= 0) l];
  return Pendencias(
    aPagarAtrasados: atrasados(false),
    aPagarProximos: proximos(false),
    aReceberAtrasados: atrasados(true),
    aReceberProximos: proximos(true),
  );
}

/// O que pede ação hoje, na ordem em que aparece na lista "Para hoje".
enum TipoParaHoje { atrasada, venceHoje, mesApertado, metasPausadas, conferencia, revisao }

/// Um item de "Para hoje". Conta atrasada ou que vence hoje traz o
/// [lancamento]; o mês apertado traz o que [faltaCentavos] e o que a pausa das
/// metas [liberaCentavos]; a conferência traz quantos [passos] estão parados.
class ItemParaHoje {
  const ItemParaHoje(this.tipo, {this.lancamento, this.faltaCentavos = 0, this.liberaCentavos = 0, this.passos = 0});
  final TipoParaHoje tipo;
  final Lancamento? lancamento;
  final int faltaCentavos;
  final int liberaCentavos;
  final int passos;
}

/// Monta a lista "Para hoje": atrasadas, o que vence hoje, mês apertado ou
/// metas pausadas, conferência e revisão. Só conta a pagar entra (recebimento
/// não pede ação do dia) e só o que está atrasado ou vence hoje; o que vence
/// nos próximos dias fica no bloco "A pagar". Vazia, a tela esconde o bloco.
///
/// `passosSemConferir` é quantas contas e faturas estão há uma semana ou mais
/// sem conferir. O mês só está apertado com renda lançada e metas a pausar: sem
/// elas, pausar não resolve nada.
List<ItemParaHoje> itensParaHoje({
  required Pendencias pendencias,
  required String hoje,
  required bool revisaoFeita,
  required int passosSemConferir,
  required LivreParaGastar livre,
  required bool metasPausadas,
}) =>
    [
      for (final l in pendencias.aPagarAtrasados) ItemParaHoje(TipoParaHoje.atrasada, lancamento: l),
      for (final l in pendencias.aPagarProximos)
        if (l.data == hoje) ItemParaHoje(TipoParaHoje.venceHoje, lancamento: l),
      if (livre.livreCentavos < 0 && livre.rendaCentavos > 0 && livre.metasCentavos > 0)
        ItemParaHoje(TipoParaHoje.mesApertado, faltaCentavos: -livre.livreCentavos, liberaCentavos: livre.metasCentavos),
      if (metasPausadas) const ItemParaHoje(TipoParaHoje.metasPausadas),
      if (passosSemConferir > 0) ItemParaHoje(TipoParaHoje.conferencia, passos: passosSemConferir),
      if (!revisaoFeita) const ItemParaHoje(TipoParaHoje.revisao),
    ];
