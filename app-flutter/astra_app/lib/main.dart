import 'package:astra_app/aplicativo.dart';
import 'package:astra_app/src/rust/frb_generated.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> main() async {
  await RustLib.init();
  await initializeDateFormatting('pt');
  runApp(const Aplicativo());
}
