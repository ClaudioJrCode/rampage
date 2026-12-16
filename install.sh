#!/bin/bash
# Instala (ou atualiza) o MenuBar Stats direto do GitHub:
#   curl -fsSL https://raw.githubusercontent.com/ClaudioJrCode/menubar-stats/main/install.sh | bash
#
# Baixa o código, compila na sua máquina e copia o app para /Applications.
# Compilar localmente evita o bloqueio do macOS para apps baixados prontos.
set -euo pipefail

REPO="${MENUBARSTATS_REPO:-ClaudioJrCode/menubar-stats}"
BRANCH="${MENUBARSTATS_BRANCH:-main}"

say() { printf '\033[1m==>\033[0m %s\n' "$1"; }
fail() { printf '\033[31mErro:\033[0m %s\n' "$1" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || fail "o MenuBar Stats é só para macOS."

major="$(sw_vers -productVersion | cut -d. -f1)"
(( major >= 13 )) || fail "precisa do macOS 13 (Ventura) ou mais novo; este Mac tem $(sw_vers -productVersion)."

if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swift >/dev/null 2>&1; then
    say "Faltam as Command Line Tools da Apple (compilador Swift)."
    xcode-select --install 2>/dev/null || true
    fail "conclua a instalação que abriu na tela e rode este comando de novo."
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [[ -n "${MENUBARSTATS_SOURCE:-}" ]]; then
    # Para testar o instalador com uma cópia local do código.
    say "Usando o código de $MENUBARSTATS_SOURCE"
    cp -R "$MENUBARSTATS_SOURCE"/. "$work"
    rm -rf "$work/.build" "$work/build"
else
    say "Baixando $REPO ($BRANCH)"
    curl -fsSL "https://github.com/$REPO/archive/refs/heads/$BRANCH.tar.gz" -o "$work/source.tar.gz" 2>/dev/null \
        || fail "não consegui baixar https://github.com/$REPO (branch $BRANCH). Confira a internet e o endereço do repositório."
    tar -xzf "$work/source.tar.gz" -C "$work" --strip-components 1
    rm "$work/source.tar.gz"
fi

say "Compilando (leva uns minutos na primeira vez)"
"$work/build.sh" install

say "Abrindo o MenuBar Stats"
open /Applications/MenuBarStats.app

say "Pronto! Procure CPU e MEM na barra de menus."
