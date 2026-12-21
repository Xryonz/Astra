import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/src/rust/api/ao_vivo.dart' show PresencaAoVivo;
import 'package:astra_app/src/rust/api/constelacoes.dart' show Canal, GrupoDeCanais;
import 'package:astra_app/src/rust/api/membros.dart' show GrupoDeMembros;
import 'package:astra_app/tela_inicial/coluna.dart';
import 'package:astra_app/tela_inicial/pessoas_nas_salas.dart';
import 'package:astra_app/tela_inicial/quem_fala.dart';
import 'package:astra_app/voz.dart';
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/widgets.dart';

List<String> _canaisDeVoz(List<GrupoDeCanais> grupos) => [
  for (final grupo in grupos)
    for (final canal in grupo.canais)
      if (canal.voz) canal.id,
];

class ColunaDeCanais extends StatefulWidget {
  const ColunaDeCanais({
    super.key,
    required this.grupos,
    required this.aberto,
    required this.aoAbrir,
    required this.aoEntrarNaVoz,
    required this.voz,
    required this.quemFala,
    required this.presencas,
    required this.carregarMembros,
  });

  final List<GrupoDeCanais> grupos;
  final String? aberto;
  final ValueChanged<Canal> aoAbrir;
  final ValueChanged<Canal> aoEntrarNaVoz;
  final Voz voz;
  final ValueListenable<QuemFala> quemFala;
  final Stream<PresencaAoVivo> presencas;
  final Future<List<GrupoDeMembros>> Function() carregarMembros;

  @override
  State<ColunaDeCanais> createState() => _ColunaDeCanaisState();
}

class _ColunaDeCanaisState extends State<ColunaDeCanais> {
  late final PessoasNasSalas _pessoas = PessoasNasSalas(voz: widget.voz, presencas: widget.presencas);

  @override
  void initState() {
    super.initState();
    _observar();
  }

  @override
  void didUpdateWidget(ColunaDeCanais antiga) {
    super.didUpdateWidget(antiga);
    if (!listEquals(_canaisDeVoz(antiga.grupos), _canaisDeVoz(widget.grupos))) _observar();
  }

  @override
  void dispose() {
    _pessoas.dispose();
    super.dispose();
  }

  void _observar() => _pessoas.observar(canais: _canaisDeVoz(widget.grupos), membros: widget.carregarMembros);

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Coluna(
      titulo: textos.canaisTitulo,
      filhos: [
        if (widget.grupos.isEmpty) Text(textos.canaisVazio, style: context.tema.apoio),
        for (final (posicao, grupo) in widget.grupos.indexed) ...[
          if (posicao > 0) const SizedBox(height: Espacos.respiroDoDialogo),
          if (grupo.categoria case final categoria?) ...[
            Text(categoria, style: context.tema.apoio),
            const SizedBox(height: Espacos.respiroDoMenu),
          ],
          for (final (indice, canal) in grupo.canais.indexed) ...[
            if (indice > 0) const SizedBox(height: Espacos.rodapeDoDialogo),
            ListenableBuilder(
              listenable: canal.voz ? Listenable.merge([_pessoas, widget.quemFala]) : _pessoas,
              builder: (context, _) => _ItemDeCanal(
                canal,
                selecionado: canal.id == widget.aberto,
                aoToque: () => canal.voz ? widget.aoEntrarNaVoz(canal) : widget.aoAbrir(canal),
                pessoas: canal.voz ? _pessoas.de(canal.id) : const [],
                falando: canal.voz && widget.quemFala.value.canal == canal.id ? widget.quemFala.value.ids : const {},
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _ItemDeCanal extends StatelessWidget {
  const _ItemDeCanal(
    this.canal, {
    required this.selecionado,
    required this.aoToque,
    required this.pessoas,
    required this.falando,
  });

  final Canal canal;
  final bool selecionado;
  final VoidCallback aoToque;
  final List<PessoaNaSala> pessoas;
  final Set<String> falando;

  String _rotulo(Textos textos) {
    if (!canal.voz) return textos.canaisRotuloDeTexto(canal.nome);
    if (pessoas.isEmpty) return textos.canaisRotuloDeVoz(canal.nome);
    final nomes = pessoas
        .map((pessoa) {
          final nome = pessoa.nome ?? textos.canaisPessoaDesconhecida;
          return falando.contains(pessoa.id) ? textos.canaisPessoaFalando(nome) : nome;
        })
        .join(', ');
    return textos.canaisRotuloDeVozComPessoas(canal.nome, nomes);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return ItemDeLista(
      aoToque: aoToque,
      selecionado: selecionado,
      child: Semantics(
        label: _rotulo(textos),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              canal.voz ? textos.canaisItemDeVoz(canal.nome) : '# ${canal.nome}',
              style: context.tema.corpo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            for (final pessoa in pessoas)
              Padding(
                padding: const EdgeInsets.only(left: Espacos.cartaoX, top: Espacos.respiroDoMenu),
                child: _LinhaDePessoa(pessoa, falando: falando.contains(pessoa.id)),
              ),
          ],
        ),
      ),
    );
  }
}

class _LinhaDePessoa extends StatelessWidget {
  const _LinhaDePessoa(this.pessoa, {required this.falando});

  final PessoaNaSala pessoa;
  final bool falando;

  @override
  Widget build(BuildContext context) {
    final nome = pessoa.nome;
    return Row(
      children: [
        AvatarDeInicial(nome: nome ?? '', pequeno: true, falando: falando),
        const SizedBox(width: Espacos.rodapeDoDialogo),
        Expanded(
          child: Text(
            nome ?? Textos.of(context).canaisPessoaDesconhecida,
            style: context.tema.corpo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
