import 'package:astra_app/aplicativo.dart';
import 'package:astra_app/src/rust/frb_generated.dart';
import 'package:flutter/widgets.dart';

Future<void> main() async {
  await RustLib.init();
  runApp(const Aplicativo());
}
