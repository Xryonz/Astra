#!/usr/bin/env bash
set -euo pipefail

raiz="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app="$raiz/astra_app"
pasta="$(mktemp -d)"
saida="${1:-$pasta/resultado.txt}"
trap 'rm -rf "$pasta"' EXIT

for ferramenta in flutter xvfb-run; do
  command -v "$ferramenta" >/dev/null || { echo "falta $ferramenta no PATH" >&2; exit 2; }
done

rm -f "$saida"
cd "$app"
xvfb-run -a -s "-screen 0 1280x720x24" \
  flutter run -d linux --profile -t bancada/conversa_longa.dart \
  --dart-define=BANCADA_SAIDA="$saida" >"$pasta/flutter.log" 2>&1 || {
  tail -n 30 "$pasta/flutter.log" >&2
  exit 1
}
cat "$saida"
