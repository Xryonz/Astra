#!/usr/bin/env bash
set -euo pipefail

raiz="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
motor_pasta="$raiz/../sidecar-voz-rs"
app="$raiz/astra_app"
pacote="$app/build/linux/x64/release/bundle"

for ferramenta in cargo flutter; do
  command -v "$ferramenta" >/dev/null || { echo "falta $ferramenta no PATH" >&2; exit 2; }
done

(cd "$motor_pasta" && cargo build --release --locked)
motor="$(cd "$motor_pasta" && pwd)/target/release/astra-voz"
[ -x "$motor" ] || { echo "o motor de voz não foi compilado em $motor" >&2; exit 1; }

cd "$app"
ASTRA_VOZ_EXE="$motor" flutter build linux --release

[ -x "$pacote/astra-voz" ] || { echo "o motor de voz não entrou no pacote" >&2; exit 1; }
cmp -s "$motor" "$pacote/astra-voz" || { echo "o motor do pacote difere do compilado" >&2; exit 1; }
[ -x "$pacote/astra_app" ] || { echo "o executável do aplicativo não está no pacote" >&2; exit 1; }
ls -l "$pacote/astra_app" "$pacote/astra-voz"
