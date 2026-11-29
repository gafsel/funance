import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dados/provedores.dart';
import '../modelo/modelos.dart';
import '../regras/caminho.dart';
import '../regras/faturas.dart';
import '../regras/formatos.dart';
import '../regras/metas.dart';
import '../tema/tema_novo.dart';
import 'casca.dart';
import 'cenario.dart';
import 'conta.dart';
import 'fatura.dart';
import 'lancar.dart';
import 'meta.dart';
import 'pecas.dart';

class TelaInicio extends ConsumerWidget {
  const TelaInicio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const espaco = SizedBox(height: Espacos.g);
    // O que se faz agora e a foto do mês: lançar, o que pede ação hoje, quanto
    // do que entra já tem destino e onde está apertado.
    const foto = <Widget>[
      _CampoRapido(),
      ConviteParaOrganizar(),
      BlocoParaHoje(),
      SizedBox(height: Espacos.g),
      BlocoDoComprometimento(),
      BlocoDoQuantoAindaDa(),
    ];

    // Tela larga: três colunas. A foto do mês, o que vence e os cartões, e o
    // que orienta (próximo passo, metas) com os saldos.
    if (ehTelaLarga(context)) {
      return Pagina(filhos: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: foto)),
            const SizedBox(width: Espacos.xg),
            const Expanded(
              flex: 4,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [BlocoDasPendencias(semTopo: true), _Contas(mostrarContas: false)]),
            ),
            const SizedBox(width: Espacos.xg),
            Expanded(
              flex: 4,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _maisDoInicio()),
            ),
          ],
        ),
      ]);
    }

    // Mesa: a foto à esquerda; à direita o que vence e o resto, sem recolher.
    if (ehMesa(context)) {
      return Pagina(filhos: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: foto)),
            const SizedBox(width: Espacos.xg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const BlocoDasPendencias(semTopo: true),
                const _Contas(mostrarContas: false),
                espaco,
                ..._maisDoInicio(),
              ]),
            ),
          ],
        ),
      ]);
    }

    // Celular: a foto, o que vence e os cartões; o resto fica em "Ver mais".
    return Pagina(filhos: [
      ...foto,
      const BlocoDasPendencias(),
      const _Contas(mostrarContas: false),
      const _VerMais(),
    ]);
  }
}

/// O que orienta e o que é de consulta: próximo passo, metas e os saldos das
/// contas. No celular fica recolhido em "Ver mais".
List<Widget> _maisDoInicio() => [
      const _Passo(),
      const _MetasResumo(),
      const _Contas(mostrarCartoes: false),
    ];

/// "Ver mais" do celular: recolhido por padrão, sem guardar a escolha.
class _VerMais extends StatefulWidget {
  const _VerMais();

  @override
  State<_VerMais> createState() => _VerMaisState();
}

class _VerMaisState extends State<_VerMais> {
  bool _aberto = false;

  @override
  Widget build(BuildContext context) {
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Espacos.g),
        Center(
          child: TextButton.icon(
            onPressed: () => setState(() => _aberto = !_aberto),
            icon: Icon(_aberto ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: c.primaria),
            label: Text(_aberto ? 'Ver menos' : 'Ver mais', style: t.labelLarge?.copyWith(color: c.primaria)),
          ),
        ),
        if (_aberto) ..._maisDoInicio(),
      ],
    );
  }
}

/// Campo de entrada rápida: abre o lançar por texto.
class _CampoRapido extends StatelessWidget {
  const _CampoRapido();

  @override
  Widget build(BuildContext context) {
    final c = Cores.de(context);
    return Material(
      color: c.superficie,
      shape: RoundedRectangleBorder(borderRadius: Raios.g, side: BorderSide(color: c.primaria, width: 1.5)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => abrirLancar(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Icon(Icons.add_rounded, size: 20, color: c.primaria),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Escreva um lançamento: "café 15"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.tinta3),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// O passo de agora no caminho, em destaque.
class _Passo extends ConsumerWidget {
  const _Passo();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caminho = ref.watch(caminhoProvider);
    final atual = degrauAtual(caminho);
    if (atual == null) return const SizedBox.shrink();
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final numero = caminho.indexWhere((g) => g.id == atual.id) + 1;

    return Cartao(
      cor: c.calorSuave,
      semBorda: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SEU PRÓXIMO PASSO · $numero DE ${caminho.length}', style: Textos.sobrancelha(context).copyWith(color: c.tinta2)),
          const SizedBox(height: 2),
          Text(atual.titulo, style: t.titleLarge?.copyWith(fontSize: 17)),
          const SizedBox(height: 4),
          Text('${atual.porque} ${atual.situacao}', style: t.bodyMedium?.copyWith(fontSize: 13, color: c.tinta2)),
          if (atual.fracao != null) ...[
            const SizedBox(height: 8),
            Barra(atual.fracao!, cor: c.calor, trilho: c.superficie),
          ],
          const SizedBox(height: 8),
          Text(atual.proximoPasso, style: t.bodyMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => ref.read(secaoProvider.notifier).state = Secao.metas,
            child: Text('Ver o caminho inteiro', style: t.labelLarge?.copyWith(color: c.primaria)),
          ),
        ],
      ),
    );
  }
}

class _MetasResumo extends ConsumerWidget {
  const _MetasResumo();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoje = ref.watch(hojeProvider);
    final t = Theme.of(context).textTheme;
    final c = Cores.de(context);
    final metas = (ref.watch(metasProvider).valueOrNull ?? const <Meta>[]).where((m) => m.emAberto).toList()
      ..sort((a, b) => a.prazo.compareTo(b.prazo));
    if (metas.isEmpty) return const SizedBox.shrink();
    final contas = {for (final x in ref.watch(contasProvider).valueOrNull ?? const <Conta>[]) x.id: x};
    final saldos = ref.watch(saldosProvider);
    final resumos = ref.watch(resumosProvider).valueOrNull ?? const <ResumoMes>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloDeSecao(
          'Metas',
          acao: InkWell(
            onTap: () => ref.read(secaoProvider.notifier).state = Secao.metas,
            child: Text('Ver todas', style: t.labelLarge?.copyWith(color: c.primaria)),
          ),
        ),
        Lista(filhos: [
          for (final meta in metas.take(3))
            Builder(builder: (context) {
              final p = progressoDaMeta(meta, hoje: hoje, contas: contas, saldos: saldos, resumos: resumos);
              return InkWell(
                onTap: () => abrirMeta(context, meta.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(child: Text(meta.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall)),
                        const SizedBox(width: 8),
                        Text('${(p.fracao * 100).round()}%', style: Textos.valor(context, tamanho: 13)),
                      ]),
                      const SizedBox(height: 6),
                      Barra(p.fracao, cor: p.menorEhMelhor && !p.atingida ? c.atencao : null),
                      const SizedBox(height: 4),
                      Text(
                        '${reais(p.atualCentavos)} de ${reais(p.alvoCentavos)} · até ${diaPorExtenso(meta.prazo, hoje)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            }),
        ]),
      ],
    );
  }
}

class _Contas extends ConsumerWidget {
  const _Contas({this.mostrarContas = true, this.mostrarCartoes = true});

  /// O início mostra os cartões junto da foto do mês e as contas à parte.
  final bool mostrarContas;
  final bool mostrarCartoes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoje = ref.watch(hojeProvider);
    final c = Cores.de(context);
    final t = Theme.of(context).textTheme;
    final contas = (ref.watch(contasProvider).valueOrNull ?? const <Conta>[]).where((x) => !x.arquivada).toList()
      ..sort((a, b) => a.nome.compareTo(b.nome));
    final saldos = ref.watch(saldosProvider);
    final membros = ref.watch(membrosProvider).valueOrNull ?? const <Membro>[];
    final eu = ref.watch(authProvider).valueOrNull?.uid;
    // As de quem está usando vêm primeiro; depois por banco.
    int ordem(Conta x) => x.donos.contains(eu) && !x.conjunta ? 0 : (x.donos.contains(eu) ? 1 : 2);
    contas.sort((a, b) {
      final o = ordem(a).compareTo(ordem(b));
      if (o != 0) return o;
      final banco = (a.banco ?? 'zz').compareTo(b.banco ?? 'zz');
      return banco != 0 ? banco : a.nome.compareTo(b.nome);
    });
    String detalhe(Conta x, String tipo) => [tipo, titularidade(x, membros, eu)].where((p) => p.isNotEmpty).join(' · ');
    final outras = contas.where((x) => !x.ehCartao).toList();
    final cartoes = contas.where((x) => x.ehCartao).toList();
    const tipos = {'corrente': 'Conta corrente', 'dinheiro': 'Dinheiro', 'investimento': 'Investimento', 'divida': 'Dívida'};

    final situacoes = ref.watch(situacoesDasFaturasProvider);
    SituacaoDaFatura? faturaAtual(Conta cartao) => faturaEmDestaque(situacoes, cartao.id);
    int valorDa(SituacaoDaFatura? s) => s == null ? 0 : valorEmDestaque(s);

    final reservado = cartoes.fold<int>(0, (s, x) => s + (valorDa(faturaAtual(x)) > 0 ? valorDa(faturaAtual(x)) : 0));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mostrarContas) ...[
        const TituloDeSecao('Contas'),
        if (outras.isEmpty)
          const Cartao(padding: EdgeInsets.zero, child: Vazio('Nenhuma conta cadastrada.'))
        else
          Lista(filhos: [
            for (final x in outras)
              Linha(
                antes: SeloDaConta(conta: x, membros: membros),
                titulo: x.nome,
                detalhe: detalhe(x, tipos[x.tipo] ?? ''),
                aoTocar: () => abrirConta(context, x.id),
                direita: Text(
                  reais(saldos[x.id] ?? 0),
                  style: Textos.valor(context, cor: (saldos[x.id] ?? 0) < 0 && x.tipo != 'divida' ? c.problema : null),
                ),
              ),
          ]),
        ],
        if (mostrarCartoes && cartoes.isNotEmpty) ...[
          const TituloDeSecao('Cartões'),
          Lista(filhos: [
            for (final x in cartoes)
              Builder(builder: (context) {
                final s = faturaAtual(x);
                final f = s?.fatura;
                final venceu = s != null && s.atrasada;
                return Linha(
                  antes: SeloDaConta(conta: x, membros: membros),
                  titulo: x.nome,
                  detalhe: detalhe(
                    x,
                    f == null
                        ? 'Sem fatura em aberto'
                        : s!.emParte
                            ? 'Paga em parte: o resto vai para a próxima'
                            : 'Fatura ${venceu ? 'venceu' : 'vence'} ${diaPorExtenso(f.vencimento, hoje)}',
                  ),
                  corDoDetalhe: venceu || (s?.emParte ?? false) ? c.atencao : null,
                  direita: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(reais(valorDa(s)), style: Textos.valor(context)),
                    IconButton(
                      tooltip: 'Todas as faturas',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.more_vert_rounded, size: 20),
                      onPressed: () => abrirCartao(context, x),
                    ),
                  ]),
                  // Vai direto à fatura que pede atenção; a lista fica no ⋮.
                  aoTocar: () => f == null ? abrirCartao(context, x) : abrirFatura(context, x, f.id),
                );
              }),
          ]),
          if (reservado > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${reais(reservado)} do saldo das contas já estão reservados para as faturas.', style: t.bodySmall),
            ),
        ],
      ],
    );
  }
}
