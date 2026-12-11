import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _chave = ValueKey('galeria');

Widget galeria() => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: RepaintBoundary(
      key: _chave,
      child: ColoredBox(
        color: Cores.vazio,
        child: Padding(
          padding: const EdgeInsets.all(Espacos.margemDaJanela),
          child: Cartao(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Cartao(
                  comBorda: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Campo(
                        rotulo: 'Mensagem',
                        controle: TextEditingController(text: 'Ola'),
                      ),
                      const SizedBox(height: Espacos.respiroDoDialogo),
                      Cartao(
                        child: Botao(texto: 'Enviar', aoToque: () {}),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Espacos.rodapeDoDialogo),
                Row(
                  children: [
                    Botao(texto: 'Cancelar', variante: VarianteDeBotao.secundario, aoToque: () {}),
                    const SizedBox(width: Espacos.rodapeDoDialogo),
                    Botao(texto: 'Sair', variante: VarianteDeBotao.perigo, aoToque: () {}),
                    const SizedBox(width: Espacos.rodapeDoDialogo),
                    const Botao(texto: 'Desligado', aoToque: null),
                    const SizedBox(width: Espacos.rodapeDoDialogo),
                    BotaoIcone(
                      rotulo: 'Silenciar microfone',
                      icone: const ColoredBox(color: Cores.text2, child: SizedBox.square(dimension: 10)),
                      aoToque: () {},
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('galeria de cartões aninhados, botões e campo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(560, 380));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(galeria());

    await expectLater(find.byKey(_chave), matchesGoldenFile('goldens/galeria.png'));
  });
}
