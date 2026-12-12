import 'package:astra_app/falha.dart';
import 'package:flutter/widgets.dart';

const _larguraDaFalha = 320.0;

class FalhaNoCanto extends StatelessWidget {
  const FalhaNoCanto({super.key, required this.erro, required this.tentarDeNovo});

  final Object erro;
  final VoidCallback tentarDeNovo;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _larguraDaFalha),
      child: Falha(erro: erro, tentarDeNovo: tentarDeNovo),
    ),
  );
}
