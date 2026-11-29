import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../caminhos.dart';
import '../dados/provedores.dart';
import '../modelo/modelos.dart';
import '../regras/cenario.dart';
import '../regras/formatos.dart';
import '../regras/mascara.dart';
import '../regras/organizacao.dart';
import '../tema/tema_novo.dart';
import 'categorias.dart';
import 'conferencia.dart';
import 'detalhe.dart';
import 'formulario.dart';
import 'pecas.dart';
import 'revisao.dart';

/// Os blocos da "foto do mês" que abre o app. Cada um responde uma pergunta
/// com um número e um estado; tocar abre o detalhe.

final _comprometimentoProvider = Provider.family<Comprometimento, String>((ref, mes) {
  return calcularComprometimento(
    mes: mes,
    lancamentos: ref.watch(lancamentosDoMesProvider(mes)).valueOrNull ?? const <Lancamento>[],
    contas: {for (final c in ref.watch(contasProvider).valueOrNull ?? const <Conta>[]) c.id: c},
    faturas: ref.watch(situacoesDasFaturasProvider).values,
  );
});

final _restosProvider = Provider<(List<Resto>, Resto?)>((ref) {
  final mes = ref.watch(hojeProvider).substring(0, 7);
  final resumo = (ref.watch(resumosProvider).valueOrNull ?? const <ResumoMes>[]).where((r) => r.mes == mes).firstOrNull;
  final categorias = ref.watch(categoriasProvider).valueOrNull ?? const <Categoria>[];
  return (
    restosPorCategoria(resumo, categorias, ajustes: ref.watch(ajustesDosLimitesProvider)),
    restoDoEstiloDeVida(resumo, categorias, ref.watch(diagnosticoProvider)?.tetoCentavos('conforto')),
  );
});

final _pendenciasProvider = Provider<Pendencias>((ref) => calcularPendencias(
      ref.watch(previstosProvider).valueOrNull ?? const <Lancamento>[],
      ref.watch(hojeProvider),
    ));

/// O número principal do Início: do que entra no mês, quanto já tem destino
/// (contas e faturas) e quanto falta ou sobra. A barra tem o que entra como
/// régua: o que passa do marco é o buraco do mês. Embaixo, uma linha com o
/// mês seguinte, que é onde as faturas de agora caem.
class BlocoDoComprometimento extends ConsumerWidget {
  const BlocoDoComprometimento({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final mesa = ehMesa(context);
    final mes = ref.watch(hojeProvider).substring(0, 7);
    final seguinte = somarMeses(mes, 1);
    final k = ref.watch(_comprometimentoProvider(mes));
    final proximo = ref.watch(_comprometimentoProvider(seguinte));
    final falta = !k.semRenda && k.sobraCentavos < 0;
    String nome(String m) => nomeDoMes(m).split(' ').first;

    void detalhe(Comprometimento x, String m) =>
        abrirFolha<void>(context, (_) => _DetalheDoComprometimento(k: x, mes: m), largura: 460);

    final String numero;
    final String subtitulo;
    if (k.semRenda) {
      // Sem renda não há o que comparar: mostra o que já tem destino e pede
      // a entrada, em vez de um "faltam" que seria o total inteiro.
      numero = reais(k.comprometidoCentavos);
      subtitulo = 'já têm destino. Lance o que você recebe no mês para ver se fecha.';
    } else if (falta) {
      numero = 'Faltam ${reais(k.excessoCentavos)}';
      subtitulo = 'para cobrir o que já tem destino';
    } else {
      numero = 'Sobram ${reais(k.sobraCentavos)}';
      subtitulo = '${k.percentual}% do que entra já tem destino';
    }

    final String linhaDoSeguinte;
    if (proximo.semRenda) {
      linhaDoSeguinte = proximo.comprometidoCentavos > 0
          ? '${reais(proximo.comprometidoCentavos)} já têm destino · sem entrada lançada'
          : 'nada lançado ainda';
    } else {
      linhaDoSeguinte = '${proximo.percentual}% do que entra · '
          '${proximo.sobraCentavos >= 0 ? 'sobram ${reais(proximo.sobraCentavos)}' : 'faltam ${reais(proximo.excessoCentavos)}'}';
    }

    return Cartao(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => detalhe(k, mes),
          child: Padding(
            padding: EdgeInsets.all(mesa ? Espacos.g : Espacos.xg),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(nome(mes).toUpperCase(), style: Textos.sobrancelha(context)),
              const SizedBox(height: Espacos.xp),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  numero,
                  style: Textos.numerao(context, tamanho: mesa ? 34 : 38).copyWith(color: falta ? c.problema : c.tinta),
                ),
              ),
              const SizedBox(height: 2),
              Text(subtitulo, style: t.bodyMedium?.copyWith(color: c.tinta2)),
              if (k.baseCentavos > 0) ...[
                SizedBox(height: mesa ? Espacos.m : Espacos.g),
                SizedBox(
                  height: 20,
                  child: CustomPaint(painter: _BarraDoComprometimento(k: k, cores: c), size: Size.infinite),
                ),
                const SizedBox(height: Espacos.p),
                Wrap(spacing: Espacos.g, runSpacing: 2, children: [
                  _Legenda(cor: c.primaria, texto: 'Contas ${reais(k.contasCentavos)}'),
                  _Legenda(cor: c.calor, texto: 'Faturas ${reais(k.faturasCentavos)}'),
                  if (!k.semRenda) _Legenda(cor: c.tinta, texto: 'Entra ${reais(k.entraCentavos)}', marco: true),
                ]),
              ],
              if (k.faturaAbertaCentavos > 0) ...[
                const SizedBox(height: Espacos.p),
                Text(
                  '${reais(k.faturaAbertaCentavos)} da fatura aberta ainda dá para segurar.',
                  style: t.bodySmall?.copyWith(color: c.tinta2),
                ),
              ],
            ]),
          ),
        ),
        const Divider(),
        InkWell(
          onTap: () => detalhe(proximo, seguinte),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: mesa ? Espacos.g : Espacos.xg, vertical: Espacos.m),
            child: Row(children: [
              Text(nome(seguinte), style: t.titleSmall),
              const SizedBox(width: Espacos.p),
              Expanded(
                child: Text(
                  linhaDoSeguinte,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: !proximo.semRenda && proximo.sobraCentavos < 0 ? c.atencao : null),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: c.tinta2),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// A barra do comprometimento. Inteira, ela vale o maior entre o que entra e
/// o que tem destino; o marco é o que entra. Na ordem: contas, faturas
/// fechadas e a fatura aberta, hachurada porque ainda dá para segurar. O que
/// passa do marco leva a hachura de problema por cima, em sentido contrário.
class _BarraDoComprometimento extends CustomPainter {
  _BarraDoComprometimento({required this.k, required this.cores});
  final Comprometimento k;
  final Cores cores;

  @override
  void paint(Canvas canvas, Size size) {
    final base = k.baseCentavos;
    if (base <= 0 || size.width <= 0) return;
    const altura = 12.0;
    final topo = (size.height - altura) / 2;
    final barra = Rect.fromLTWH(0, topo, size.width, altura);
    double x(int centavos) => size.width * centavos / base;

    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(barra, const Radius.circular(altura / 2)));
    canvas.drawRect(barra, Paint()..color = cores.suave);

    var inicio = 0.0;
    Rect trecho(int centavos) {
      final r = Rect.fromLTWH(inicio, topo, x(centavos), altura);
      inicio = r.right;
      return r;
    }

    canvas.drawRect(trecho(k.contasCentavos), Paint()..color = cores.primaria);
    canvas.drawRect(trecho(k.faturasFechadasCentavos), Paint()..color = cores.calor);
    final aberta = trecho(k.faturaAbertaCentavos);
    if (aberta.width > 0) {
      canvas.drawRect(aberta, Paint()..color = cores.calorSuave);
      _hachurar(canvas, aberta, cores.calor, subindo: true);
    }

    final marco = k.marco;
    if (marco != null && marco < 1) {
      // O excesso cobre as cores de baixo: o que importa além do marco é o
      // tamanho do buraco, e a hachura fina sobre as cores sumia no tema escuro.
      final excesso = Rect.fromLTRB(size.width * marco, topo, size.width, topo + altura);
      canvas.drawRect(excesso, Paint()..color = cores.problemaSuave);
      _hachurar(canvas, excesso, cores.problema, subindo: false);
    }
    canvas.restore();

    // O marco passa um pouco da barra, para se ver mesmo em cima das cores.
    if (marco != null) {
      final px = (size.width * marco).clamp(1.0, size.width - 1);
      canvas.drawLine(Offset(px, 0), Offset(px, size.height), Paint()
        ..color = cores.tinta
        ..strokeWidth = 2);
    }
  }

  void _hachurar(Canvas canvas, Rect area, Color cor, {required bool subindo}) {
    const passo = 6.0;
    final tinta = Paint()
      ..color = cor
      ..strokeWidth = 2;
    canvas.save();
    canvas.clipRect(area);
    for (var x0 = area.left - area.height; x0 < area.right + area.height; x0 += passo) {
      subindo
          ? canvas.drawLine(Offset(x0, area.bottom), Offset(x0 + area.height, area.top), tinta)
          : canvas.drawLine(Offset(x0, area.top), Offset(x0 + area.height, area.bottom), tinta);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BarraDoComprometimento antiga) =>
      antiga.cores != cores ||
      antiga.k.entraCentavos != k.entraCentavos ||
      antiga.k.contasCentavos != k.contasCentavos ||
      antiga.k.faturasCentavos != k.faturasCentavos ||
      antiga.k.faturaAbertaCentavos != k.faturaAbertaCentavos;
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.cor, required this.texto, this.marco = false});
  final Color cor;
  final String texto;

  /// Desenha um traço vertical, como o marco da barra, em vez da bolinha.
  final bool marco;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        marco
            ? Container(width: 2, height: 10, color: cor)
            : Container(width: 8, height: 8, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(texto, style: Theme.of(context).textTheme.bodySmall),
      ]);
}

class _DetalheDoComprometimento extends StatelessWidget {
  const _DetalheDoComprometimento({required this.k, required this.mes});
  final Comprometimento k;
  final String mes;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget linha(String rotulo, String valor, {bool forte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(rotulo, style: forte ? t.titleSmall : t.bodyMedium)),
            Text(valor, style: Textos.valor(context)),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Espacos.g, 0, Espacos.g, Espacos.g),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Comprometimento de ${nomeDoMes(mes)}', style: t.titleLarge),
          const SizedBox(height: Espacos.m),
          linha('Entra no mês (recebido e a receber)', reais(k.entraCentavos)),
          linha('Sai das contas (pago e a pagar)', '− ${reais(k.contasCentavos)}'),
          linha('Faturas que vencem no mês', '− ${reais(k.faturasCentavos)}'),
          if (k.faturaAbertaCentavos > 0) linha('Dessas, a fatura ainda aberta', reais(k.faturaAbertaCentavos)),
          const Divider(height: Espacos.xg),
          linha(k.sobraCentavos >= 0 ? 'Sobra' : 'Falta', reais(k.sobraCentavos.abs()), forte: true),
          const SizedBox(height: Espacos.m),
          Text(
            'É uma conta de caixa: compra no cartão não entra aqui no dia da compra, e sim dentro da fatura. '
            'A parte das faturas é a que dá para ajustar gastando menos no cartão.',
            style: t.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Quanto ainda dá em cada categoria com limite e no resto do estilo de vida.
///
/// Quem já atingiu ou passou do limite vira uma linha compacta no fim da
/// lista, sem barra (barra cheia não diz nada), com quanto passou e o que
/// fazer: ajustar o limite, se passa todo mês, ou tirar de outra categoria
/// só neste mês.
class BlocoDoQuantoAindaDa extends ConsumerStatefulWidget {
  const BlocoDoQuantoAindaDa({super.key});

  @override
  ConsumerState<BlocoDoQuantoAindaDa> createState() => _BlocoDoQuantoAindaDaState();
}

class _BlocoDoQuantoAindaDaState extends ConsumerState<BlocoDoQuantoAindaDa> {
  /// Quantas categorias aparecem antes de "ver todas".
  static const _resumidas = 5;
  bool _todas = false;

  @override
  Widget build(BuildContext context) {
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final categorias = {for (final x in ref.watch(categoriasProvider).valueOrNull ?? const <Categoria>[]) x.id: x};
    final (restos, estilo) = ref.watch(_restosProvider);
    final mes = ref.watch(hojeProvider).substring(0, 7);
    final resumos = ref.watch(resumosProvider).valueOrNull ?? const <ResumoMes>[];
    String nomeDe(Resto r) => r.categoriaId == null ? 'Estilo de vida, o resto' : (categorias[r.categoriaId]?.nome ?? 'Categoria');

    final estouradas = [...restos.where((r) => r.passou), if (estilo != null && estilo.passou) estilo];
    final dentro = restos.where((r) => !r.passou).toList();
    final estiloDentro = estilo != null && !estilo.passou ? estilo : null;
    final visiveis = _todas ? dentro : dentro.take(_resumidas).toList();

    Widget linha(Resto r, {Widget? antes}) {
      final cor = r.perto ? c.atencao : c.primaria;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(children: [
          if (antes != null) ...[antes, const SizedBox(width: 10)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(nomeDe(r), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall)),
                Text('restam ${reais(r.restaCentavos)}', style: Textos.valor(context, tamanho: 13, cor: r.perto ? c.atencao : c.tinta)),
              ]),
              const SizedBox(height: 5),
              Barra(r.fracao, cor: cor),
              const SizedBox(height: 3),
              Text('${reais(r.gastoCentavos)} de ${reais(r.limiteCentavos)}', style: t.bodySmall),
            ]),
          ),
        ]),
      );
    }

    // Estourada: selo, nome, quanto passou e a ação. Quem passa todo mês
    // está com o limite errado; quem passou agora pede só um remanejamento.
    Widget estourada(Resto r) {
      final categoria = categorias[r.categoriaId];
      final sempre = categoria != null && passaSempre(categoria, resumos, mes);
      final quanto = r.restaCentavos == 0 ? 'no limite' : 'passou ${reais(-r.restaCentavos)}';
      final vezes = sempre ? ' · ${mesesAcimaDoLimite(categoria, resumos, mes)}º mês' : '';
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          if (r.categoriaId != null) ...[SeloDaCategoria(categoria: categoria, tamanho: 26), const SizedBox(width: 10)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nomeDe(r), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
              Text('$quanto$vezes', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: c.problema)),
            ]),
          ),
          // O resto do estilo de vida não é uma categoria: não tem limite
          // próprio para ajustar nem para receber de outra.
          if (categoria != null) ...[
            const SizedBox(width: 10),
            sempre
                ? BotaoPequeno('Ajustar limite', aoTocar: () => editarCategoria(context, ref, categoria))
                : BotaoPequeno(
                    'Tirar de outra',
                    aoTocar: () => abrirFolha<void>(context, (_) => _TirarDeOutra(para: categoria), largura: 480),
                  ),
          ],
        ]),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TituloDeSecao('Quanto ainda dá'),
        if (dentro.isEmpty && estiloDentro == null && estouradas.isEmpty)
          const Cartao(
            padding: EdgeInsets.zero,
            child: Vazio('Nenhuma categoria com limite ainda. A organização financeira sugere os limites para você.'),
          )
        else
          Lista(filhos: [
            for (final r in visiveis) linha(r, antes: SeloDaCategoria(categoria: categorias[r.categoriaId])),
            // O resto do estilo de vida (50-30-20) fica sempre à vista.
            if (estiloDentro != null) linha(estiloDentro),
            // As estouradas também: são as que pedem uma ação.
            for (final r in estouradas) estourada(r),
            if (dentro.length > _resumidas)
              InkWell(
                onTap: () => setState(() => _todas = !_todas),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text(
                    _todas ? 'Mostrar só as $_resumidas mais apertadas' : 'Ver todas as ${dentro.length} categorias',
                    style: t.labelLarge?.copyWith(color: c.primaria),
                  ),
                ),
              ),
          ]),
      ],
    );
  }
}

/// "Tirar de outra": passa parte do limite de uma categoria com folga para a
/// que estourou, só neste mês. A soma dos limites não muda; no mês seguinte
/// cada uma volta ao seu limite.
class _TirarDeOutra extends ConsumerStatefulWidget {
  const _TirarDeOutra({required this.para});
  final Categoria para;

  @override
  ConsumerState<_TirarDeOutra> createState() => _TirarDeOutraState();
}

class _TirarDeOutraState extends ConsumerState<_TirarDeOutra> {
  final _valor = TextEditingController();
  String? _de;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  void _escolher(Resto doador, int excesso) {
    final folga = doador.restaCentavos;
    // Sugere cobrir o que passou, até onde a outra tem folga.
    final sugerido = excesso < folga ? excesso : folga;
    setState(() {
      _de = doador.categoriaId;
      _valor.text = sugerido > 0 ? reais(sugerido, comSimbolo: false) : '';
    });
  }

  Future<void> _tirar(Categoria de, int centavos) async {
    final repo = ref.read(repositorioProvider);
    if (repo == null) return;
    final mes = ref.read(hojeProvider).substring(0, 7);
    final ajustes = ref.read(ajustesDosLimitesProvider);
    final novo = transferirLimite(ajustes, de, widget.para, centavos);
    final mensageiro = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    await repo.marcar('limites-$mes', novo);
    mensageiro
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('${reais(centavos)} de ${de.nome} foram para ${widget.para.nome} neste mês.'),
        // Grava as mesmas chaves com o valor de antes: a marca é com merge.
        action: SnackBarAction(
          label: 'Desfazer',
          onPressed: () => repo.marcar('limites-$mes', {for (final id in novo.keys) id: ajustes[id] ?? 0}),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final mes = ref.watch(hojeProvider).substring(0, 7);
    final categorias = {for (final x in ref.watch(categoriasProvider).valueOrNull ?? const <Categoria>[]) x.id: x};
    final (restos, _) = ref.watch(_restosProvider);
    final alvo = restos.where((r) => r.categoriaId == widget.para.id).firstOrNull;
    final excesso = alvo == null || alvo.restaCentavos >= 0 ? 0 : -alvo.restaCentavos;
    final doadores = [
      for (final r in restos)
        if (r.categoriaId != widget.para.id && r.restaCentavos > 0 && categorias[r.categoriaId] != null) r,
    ]..sort((a, b) => b.restaCentavos.compareTo(a.restaCentavos));
    final escolhido = doadores.where((r) => r.categoriaId == _de).firstOrNull;
    final centavos = lerCentavos(_valor.text) ?? 0;
    final demais = escolhido != null && centavos > escolhido.restaCentavos;
    final pode = escolhido != null && centavos > 0 && !demais;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Espacos.g, 0, Espacos.g, Espacos.g),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Tirar de outra categoria', style: t.titleLarge),
          const SizedBox(height: 4),
          Text(
            '${widget.para.nome} ${excesso > 0 ? 'passou ${reais(excesso)}' : 'chegou ao limite'}. '
            'Escolha de onde tirar; vale só para ${nomeDoMes(mes).split(' ').first.toLowerCase()}.',
            style: t.bodySmall,
          ),
          const SizedBox(height: Espacos.m),
          if (doadores.isEmpty)
            const Cartao(padding: EdgeInsets.zero, child: Vazio('Nenhuma outra categoria tem folga neste mês.'))
          else
            Lista(filhos: [
              for (final r in doadores)
                Linha(
                  antes: SeloDaCategoria(categoria: categorias[r.categoriaId]),
                  titulo: categorias[r.categoriaId]!.nome,
                  detalhe: 'sobram ${reais(r.restaCentavos)} de ${reais(r.limiteCentavos)}',
                  direita: Icon(
                    r.categoriaId == _de ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    size: 20,
                    color: r.categoriaId == _de ? c.primaria : c.tinta3,
                  ),
                  aoTocar: () => _escolher(r, excesso),
                ),
            ]),
          if (escolhido != null) ...[
            const SizedBox(height: Espacos.m),
            TextField(
              controller: _valor,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [const MascaraDeValor()],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Quanto tirar',
                prefixText: r'R$ ',
                helperText: demais ? null : 'Até ${reais(escolhido.restaCentavos)}, a folga de ${categorias[escolhido.categoriaId]!.nome}.',
                errorText: demais ? '${categorias[escolhido.categoriaId]!.nome} só tem ${reais(escolhido.restaCentavos)} sobrando.' : null,
              ),
            ),
          ],
          const SizedBox(height: Espacos.g),
          Acoes(filhos: [
            FilledButton(
              onPressed: pode ? () => _tirar(categorias[escolhido.categoriaId]!, centavos) : null,
              child: const Text('Tirar'),
            ),
          ]),
        ],
      ),
    );
  }
}

/// O que está atrasado e o que vence nos próximos sete dias, em dois
/// totais. Tocar abre a lista, com o botão de pagar.
class BlocoDasPendencias extends ConsumerWidget {
  const BlocoDasPendencias({super.key, this.semTopo = false});

  /// Primeira coisa da coluna: o título não precisa de respiro em cima.
  final bool semTopo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final p = ref.watch(_pendenciasProvider);

    Widget total(String rotulo, List<Lancamento> itens, int centavos, {required bool atrasado}) => Expanded(
          child: Cartao(
            onTap: itens.isEmpty
                ? null
                : () => abrirFolha<void>(
                      context,
                      (_) => _ListaDePendencias(conjunto: atrasado ? _Conjunto.aPagarAtrasados : _Conjunto.aPagarProximos),
                      largura: 520,
                      alta: true,
                    ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                '$rotulo · ${itens.length}',
                style: t.bodySmall?.copyWith(color: atrasado && itens.isNotEmpty ? c.atencao : null),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(reais(centavos), style: Textos.valor(context, tamanho: 18)),
              ),
            ]),
          ),
        );

    // Os recebimentos ficam numa linha discreta: não é o que pesa no mês, mas
    // quem espera um dinheiro quer ver se ele chegou. Sem nada a receber, some.
    Widget aReceber() {
      final atrasados = p.aReceberAtrasados.length;
      final proximos = p.aReceberProximos.length;
      if (atrasados == 0 && proximos == 0) return const SizedBox.shrink();
      final estilo = t.bodySmall?.copyWith(color: c.tinta2);
      final valor = proximos > 0 ? p.aReceberProximoCentavos : p.aReceberAtrasadoCentavos;
      return Padding(
        padding: const EdgeInsets.only(top: Espacos.p),
        child: InkWell(
          borderRadius: Raios.p,
          onTap: () => abrirFolha<void>(context, (_) => const _ListaDePendencias(conjunto: _Conjunto.aReceber), largura: 520, alta: true),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Espacos.p, horizontal: 2),
            child: Row(children: [
              Expanded(
                child: Text.rich(
                  TextSpan(style: estilo, children: [
                    TextSpan(text: proximos > 0 ? 'A receber em 7 dias · $proximos · ${reais(valor)}' : 'A receber'),
                    if (atrasados > 0)
                      TextSpan(
                        text: ' · $atrasados ${atrasados == 1 ? 'atrasado' : 'atrasados'}${proximos > 0 ? '' : ' · ${reais(valor)}'}',
                        style: estilo?.copyWith(color: c.atencao),
                      ),
                  ]),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: c.tinta2),
            ]),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloDeSecao('A pagar', semTopo: semTopo),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          total('Atrasado', p.aPagarAtrasados, p.aPagarAtrasadoCentavos, atrasado: true),
          const SizedBox(width: Espacos.p),
          total('Próximos 7 dias', p.aPagarProximos, p.aPagarProximoCentavos, atrasado: false),
        ]),
        aReceber(),
      ],
    );
  }
}

/// Qual recorte das pendências a lista mostra. O que se recebe vem numa lista
/// só, com os atrasados primeiro.
enum _Conjunto { aPagarAtrasados, aPagarProximos, aReceber }

class _ListaDePendencias extends ConsumerWidget {
  const _ListaDePendencias({required this.conjunto});
  final _Conjunto conjunto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoje = ref.watch(hojeProvider);
    final p = ref.watch(_pendenciasProvider);
    final itens = switch (conjunto) {
      _Conjunto.aPagarAtrasados => p.aPagarAtrasados,
      _Conjunto.aPagarProximos => p.aPagarProximos,
      _Conjunto.aReceber => p.aReceber,
    };
    final titulo = switch (conjunto) {
      _Conjunto.aPagarAtrasados => 'Atrasado',
      _Conjunto.aPagarProximos => 'Próximos 7 dias',
      _Conjunto.aReceber => 'A receber',
    };
    final contas = {for (final x in ref.watch(contasProvider).valueOrNull ?? const <Conta>[]) x.id: x};
    final categorias = {for (final x in ref.watch(categoriasProvider).valueOrNull ?? const <Categoria>[]) x.id: x};
    final t = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(Espacos.g, 0, Espacos.g, Espacos.g),
      children: [
        Text(titulo, style: t.titleLarge),
        const SizedBox(height: Espacos.m),
        if (itens.isEmpty)
          const Cartao(padding: EdgeInsets.zero, child: Vazio('Nada por aqui.'))
        else
          Lista(filhos: [
            for (final l in itens)
              LinhaDeLancamento(
                lancamento: l,
                hoje: hoje,
                conta: contas[l.contaId],
                destino: contas[l.contaDestinoId],
                categoria: categorias[l.categoriaId],
                onTap: () => abrirLancamento(context, ref, l),
                acao: BotaoPequeno(l.ehEntrada ? 'Recebi' : 'Paguei', aoTocar: () => _efetivar(context, ref, l, hoje)),
              ),
          ]),
      ],
    );
  }
}

/// Marca a conta como paga (ou o recebimento como recebido) hoje, com o
/// "Desfazer" na barra de baixo. Serve à lista das pendências e ao "Para hoje".
Future<void> _efetivar(BuildContext context, WidgetRef ref, Lancamento l, String hoje) async {
  final repo = ref.read(repositorioProvider);
  if (repo == null) return;
  final mensageiro = ScaffoldMessenger.of(context);
  await repo.efetivar(l, dia: hoje);
  mensageiro
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      content: Text(l.ehEntrada ? 'Marcado como recebido hoje.' : 'Marcado como pago hoje.'),
      action: SnackBarAction(label: 'Desfazer', onPressed: () => repo.gravar(l)),
    ));
}

/// O que pede ação hoje, numa lista só: contas atrasadas ou que vencem hoje,
/// o mês apertado, as metas pausadas, a conferência e a revisão da semana.
/// Some quando não há nada. A montagem é da regra (`itensParaHoje`); aqui só
/// se desenha.
class BlocoParaHoje extends ConsumerWidget {
  const BlocoParaHoje({super.key});

  /// Quantas contas atrasadas aparecem antes de "ver todas".
  static const _atrasadasVisiveis = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoje = ref.watch(hojeProvider);
    final mes = hoje.substring(0, 7);
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final repo = ref.watch(repositorioProvider);
    final itens = itensParaHoje(
      pendencias: ref.watch(_pendenciasProvider),
      hoje: hoje,
      revisaoFeita: ref.watch(marcasProvider).valueOrNull?.containsKey(marcaDaSemana(hoje)) ?? false,
      passosSemConferir: ref.watch(passosSemConferirProvider),
      livre: ref.watch(livreProvider),
      metasPausadas: ref.watch(metasPausadasProvider),
    );
    if (itens.isEmpty) return const SizedBox.shrink();

    final contas = {for (final x in ref.watch(contasProvider).valueOrNull ?? const <Conta>[]) x.id: x};
    final categorias = {for (final x in ref.watch(categoriasProvider).valueOrNull ?? const <Categoria>[]) x.id: x};

    // Um aviso: ponto, texto e, se houver, o botão. Sem botão, a linha toda abre.
    Widget aviso({required Color ponto, required String texto, Color? fundo, String? acao, VoidCallback? aoTocar}) => Material(
          type: fundo == null ? MaterialType.transparency : MaterialType.canvas,
          color: fundo,
          child: InkWell(
            onTap: acao == null ? aoTocar : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: ponto, shape: BoxShape.circle)),
                const SizedBox(width: 10),
                Expanded(child: Text(texto, style: t.bodyMedium?.copyWith(fontSize: 13))),
                if (acao != null) ...[const SizedBox(width: 10), BotaoPequeno(acao, aoTocar: aoTocar)],
              ]),
            ),
          ),
        );

    Widget linhaDe(ItemParaHoje i) => switch (i.tipo) {
          TipoParaHoje.atrasada || TipoParaHoje.venceHoje => Builder(builder: (context) {
              final l = i.lancamento!;
              return LinhaDeLancamento(
                lancamento: l,
                hoje: hoje,
                conta: contas[l.contaId],
                destino: contas[l.contaDestinoId],
                categoria: categorias[l.categoriaId],
                onTap: () => abrirLancamento(context, ref, l),
                acao: BotaoPequeno('Paguei', aoTocar: () => _efetivar(context, ref, l, hoje)),
              );
            }),
          TipoParaHoje.mesApertado => aviso(
              ponto: c.atencao,
              fundo: c.atencaoSuave,
              // Sem o valor do que falta: ele vem da conta do livre (com as
              // metas) e não bateria com o "Faltam" do comprometimento logo abaixo.
              texto: 'Com as metas, o mês não fecha. Pausar libera ${reais(i.liberaCentavos)}; só o prazo delas estica.',
              acao: 'Pausar',
              aoTocar: () => repo?.marcar('pausa-$mes', {'em': hoje}),
            ),
          TipoParaHoje.metasPausadas => aviso(
              ponto: c.tinta3,
              texto: 'As metas estão pausadas neste mês.',
              acao: 'Retomar',
              aoTocar: () => repo?.desmarcar('pausa-$mes'),
            ),
          TipoParaHoje.conferencia => aviso(
              ponto: c.calor,
              texto: 'Conferir ${i.passos} ${i.passos == 1 ? 'conta ou fatura' : 'contas e faturas'} sem conferir há uma semana ou mais',
              acao: 'Conferir',
              aoTocar: () => Navigator.of(context).pushNamed(caminhoDaConferencia),
            ),
          TipoParaHoje.revisao => aviso(
              ponto: c.calor,
              texto: 'Sua revisão da semana está pronta · 2 minutos',
              aoTocar: () => abrirRevisao(context),
            ),
        };

    // Muitas atrasadas empurrariam o resto para baixo: mostra as primeiras e
    // leva as demais para a lista do "A pagar".
    final atrasadas = itens.where((i) => i.tipo == TipoParaHoje.atrasada).toList();
    final escondidas = atrasadas.length > _atrasadasVisiveis ? atrasadas.skip(_atrasadasVisiveis).toSet() : const <ItemParaHoje>{};
    final linhas = <Widget>[];
    for (final i in itens) {
      if (escondidas.contains(i)) continue;
      linhas.add(linhaDe(i));
      if (escondidas.isNotEmpty && i == atrasadas[_atrasadasVisiveis - 1]) {
        linhas.add(InkWell(
          onTap: () => abrirFolha<void>(context, (_) => const _ListaDePendencias(conjunto: _Conjunto.aPagarAtrasados), largura: 520, alta: true),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text('Ver todas as ${atrasadas.length} atrasadas', style: t.labelLarge?.copyWith(color: c.primaria)),
          ),
        ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Não é a primeira coisa da coluna: o campo de lançar vem antes.
        const TituloDeSecao('Para hoje'),
        Lista(filhos: linhas),
      ],
    );
  }
}

/// O convite para a organização financeira, de três em três meses.
class ConviteParaOrganizar extends ConsumerWidget {
  const ConviteParaOrganizar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final hoje = ref.watch(hojeProvider);
    final marcas = ref.watch(marcasProvider);
    final marca = marcas.valueOrNull?['organizacao'];
    final espaco = ref.watch(espacoAtualProvider);
    if (!marcas.hasValue || espaco == null || espaco.ehEmpresa) return const SizedBox.shrink();
    if (!horaDeOrganizar(hoje: hoje, feitaEm: marca?['feitaEm'] as String?, adiadaEm: marca?['adiadaEm'] as String?)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: Espacos.g),
      child: Cartao(
        cor: c.primariaSuave,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(marca?['feitaEm'] == null ? 'Vamos organizar as finanças?' : 'Hora de rever a organização', style: t.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Três minutos: você confere a renda e os gastos fixos, e o app sugere um limite saudável para cada categoria.',
            style: t.bodySmall,
          ),
          const SizedBox(height: Espacos.m),
          Wrap(spacing: Espacos.p, children: [
            BotaoPequeno('Organizar agora', cheio: true, aoTocar: () => Navigator.of(context).pushNamed(caminhoDaOrganizacao)),
            BotaoPequeno('Agora não', aoTocar: () => ref.read(repositorioProvider)?.marcar('organizacao', {'adiadaEm': hoje})),
          ]),
        ]),
      ),
    );
  }
}
