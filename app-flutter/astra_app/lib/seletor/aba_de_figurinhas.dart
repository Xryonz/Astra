import 'package:astra_app/falha.dart';
import 'package:astra_app/l10n/textos.dart';
import 'package:astra_app/seletor/grade_do_seletor.dart';
import 'package:astra_app/src/rust/api/figurinhas.dart' show Figurinha;
import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';

class AbaDeFigurinhas extends StatefulWidget {
  const AbaDeFigurinhas({super.key, required this.listar, required this.aoEscolher, required this.autofoco});

  final Future<List<Figurinha>> Function() listar;
  final ValueChanged<Figurinha> aoEscolher;
  final bool autofoco;

  @override
  State<AbaDeFigurinhas> createState() => _AbaDeFigurinhasState();
}

class _AbaDeFigurinhasState extends State<AbaDeFigurinhas> {
  late var _lista = widget.listar();

  void _tentarDeNovo() {
    setState(() {
      _lista = widget.listar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return FutureBuilder<List<Figurinha>>(
      future: _lista,
      builder: (context, resultado) {
        if (resultado.connectionState != ConnectionState.done) {
          return Text(textos.seletorCarregando, style: context.tema.apoio);
        }
        if (resultado.error case final erro?) return Falha(erro: erro, tentarDeNovo: _tentarDeNovo);
        final figurinhas = resultado.requireData;
        if (figurinhas.isEmpty) return Text(textos.seletorSemFigurinhas, style: context.tema.apoio);
        return GradeDoSeletor(
          ajuste: BoxFit.contain,
          autofocoNaPrimeira: widget.autofoco,
          imagens: [
            for (final figurinha in figurinhas)
              ImagemDoSeletor(
                rotulo: figurinha.nome,
                endereco: figurinha.imagem,
                aoEscolher: () => widget.aoEscolher(figurinha),
              ),
          ],
        );
      },
    );
  }
}
