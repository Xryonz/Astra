import 'package:astra_ui/astra_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget app(Widget filho) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: Actions(
        actions: WidgetsApp.defaultActions,
        child: FocusScope(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 400, child: filho),
          ),
        ),
      ),
    ),
  ),
);

CaixaDeMensagem caixa(
  TextEditingController controle, {
  VoidCallback? aoEnviar,
  String? rotuloDoAnexar,
  VoidCallback? aoAnexar,
  Widget? seletor,
  Widget? pendentes,
  bool temAnexos = false,
}) => CaixaDeMensagem(
  dica: 'Escreva em #geral…',
  controle: controle,
  aoEnviar: aoEnviar ?? () {},
  rotuloDoBotao: 'Enviar',
  rotuloDeCancelar: 'Cancelar',
  rotuloDoContador: (restante) => '$restante',
  rotuloDoAnexar: rotuloDoAnexar,
  aoAnexar: aoAnexar,
  seletor: seletor,
  pendentes: pendentes,
  temAnexos: temAnexos,
);

void main() {
  late TextEditingController controle;

  setUp(() => controle = TextEditingController());
  tearDown(() => controle.dispose());

  testWidgets('sem rótulo de anexar a caixa não mostra o botão', (tester) async {
    await tester.pumpWidget(app(caixa(controle)));
    expect(find.text('Anexar'), findsNothing);
  });

  testWidgets('o botão Anexar chama aoAnexar', (tester) async {
    var anexou = 0;
    await tester.pumpWidget(app(caixa(controle, rotuloDoAnexar: 'Anexar', aoAnexar: () => anexou++)));
    await tester.tap(find.text('Anexar'));
    expect(anexou, 1);
  });

  testWidgets('sem aoAnexar o botão Anexar fica desligado', (tester) async {
    final semantica = tester.ensureSemantics();
    await tester.pumpWidget(app(caixa(controle, rotuloDoAnexar: 'Anexar')));
    expect(
      tester.getSemantics(find.widgetWithText(Botao, 'Anexar')),
      matchesSemantics(label: 'Anexar', isButton: true, hasEnabledState: true, isEnabled: false),
    );
    semantica.dispose();
  });

  testWidgets('os pendentes aparecem acima do campo de texto', (tester) async {
    await tester.pumpWidget(app(caixa(controle, pendentes: const Text('pendentes'))));
    expect(tester.getBottomLeft(find.text('pendentes')).dy, lessThan(tester.getTopLeft(find.byType(EditableText)).dy));
  });

  testWidgets('com anexos e sem texto o botão Enviar funciona', (tester) async {
    var enviou = 0;
    await tester.pumpWidget(app(caixa(controle, temAnexos: true, aoEnviar: () => enviou++)));
    await tester.tap(find.text('Enviar'));
    expect(enviou, 1);
  });

  testWidgets('sem anexos e sem texto o botão Enviar não funciona', (tester) async {
    var enviou = 0;
    await tester.pumpWidget(app(caixa(controle, aoEnviar: () => enviou++)));
    await tester.tap(find.text('Enviar'));
    expect(enviou, 0);
  });

  testWidgets('com anexos mas texto acima do limite o botão Enviar continua desligado', (tester) async {
    var enviou = 0;
    controle.text = 'a' * (limiteDaMensagem + 1);
    await tester.pumpWidget(app(caixa(controle, temAnexos: true, aoEnviar: () => enviou++)));
    await tester.tap(find.text('Enviar'));
    expect(enviou, 0);
  });

  testWidgets('o espaço do seletor fica entre o botão Anexar e o campo', (tester) async {
    await tester.pumpWidget(
      app(
        caixa(
          controle,
          rotuloDoAnexar: 'Anexar',
          aoAnexar: () {},
          seletor: const SizedBox(key: ValueKey('seletor'), width: 34, height: 34),
        ),
      ),
    );

    final anexar = tester.getTopLeft(find.text('Anexar')).dx;
    final seletor = tester.getTopLeft(find.byKey(const ValueKey('seletor'))).dx;
    final campo = tester.getTopLeft(find.byType(CartaoDeCampo)).dx;
    expect(anexar, lessThan(seletor));
    expect(seletor, lessThan(campo));
    expect(campo - tester.getBottomRight(find.byKey(const ValueKey('seletor'))).dx, Espacos.rodapeDoDialogo);
  });

  testWidgets('sem seletor o campo não perde largura', (tester) async {
    await tester.pumpWidget(app(caixa(controle)));
    final sem = tester.getSize(find.byType(CartaoDeCampo)).width;

    await tester.pumpWidget(app(caixa(controle, seletor: const SizedBox(width: 34, height: 34))));
    final com = tester.getSize(find.byType(CartaoDeCampo)).width;

    expect(sem - com, 34 + Espacos.rodapeDoDialogo);
  });
}
