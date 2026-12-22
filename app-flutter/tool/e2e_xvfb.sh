#!/usr/bin/env bash
set -euo pipefail

raiz="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
api="$raiz/../apps/api"
app="$raiz/astra_app"
vaga=98
porta=39871
pasta="$(mktemp -d)"
parada="$pasta/parar"
dados="${XDG_DATA_HOME:-$HOME/.local/share}/astra-flutter-teste$vaga"
servidor_pid=""

porta_aberta() {
  (exec 3<>"/dev/tcp/127.0.0.1/$porta") 2>/dev/null
}

limpar_vaga() {
  secret-tool clear service astra account "teste$vaga" 2>/dev/null || true
  rm -rf "$dados"
}

encerrar() {
  local situacao=$?
  touch "$parada"
  if [ -n "$servidor_pid" ]; then
    for _ in $(seq 1 40); do
      kill -0 "$servidor_pid" 2>/dev/null || break
      sleep 0.5
    done
    kill "$servidor_pid" 2>/dev/null || true
  fi
  limpar_vaga
  if [ "$situacao" -ne 0 ] && [ -f "$pasta/servidor.log" ]; then
    echo "--- fim do log do servidor local ---" >&2
    tail -n 20 "$pasta/servidor.log" >&2
  fi
  rm -rf "$pasta"
  exit "$situacao"
}
trap encerrar EXIT

for ferramenta in flutter npm xvfb-run secret-tool; do
  command -v "$ferramenta" >/dev/null || { echo "falta $ferramenta no PATH" >&2; exit 2; }
done

if porta_aberta; then
  echo "a porta $porta já está em uso" >&2
  exit 2
fi

limpar_vaga

(cd "$api" && PARAR_EM="$parada" R2_PUBLIC_URL="http://127.0.0.1:$porta/arquivos" npm run --silent e2e:servidor) >"$pasta/servidor.log" 2>&1 &
servidor_pid=$!

for _ in $(seq 1 240); do
  [ -f "$parada.pronto" ] && break
  kill -0 "$servidor_pid" 2>/dev/null || { echo "o servidor local terminou antes de ficar pronto" >&2; exit 1; }
  sleep 0.5
done
[ -f "$parada.pronto" ] || { echo "o servidor local não ficou pronto em 120 s" >&2; exit 1; }

cd "$app"
ASTRA_API="http://127.0.0.1:$porta" \
ASTRA_MULTI="$vaga" \
ASTRA_DERRUBAR="$parada.derrubar" \
ASTRA_PRESENCA="$parada.presenca" \
ASTRA_FIXTURAS="$app/test/fixtures" \
  xvfb-run -a -s "-screen 0 1280x720x24" \
  flutter test integration_test/entrada_real_test.dart -d linux "$@"
