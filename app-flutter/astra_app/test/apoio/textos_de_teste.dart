import 'package:astra_app/l10n/textos.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

final textosPt = lookupTextos(const Locale('pt'));

Future<void> prepararDatas() => initializeDateFormatting('pt');

Widget comTextos(Widget filho) => Localizations(
  locale: const Locale('pt'),
  delegates: const [Textos.delegate, DefaultWidgetsLocalizations.delegate],
  child: filho,
);
