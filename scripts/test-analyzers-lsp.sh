#!/usr/bin/env bash
# Open analyzers/tests/diagnostics in the Kotlin LSP and check that the analyzers work there: completion
# and semantic tokens respond, and the reported diagnostics match the `// expect: NAME` comments.
# The server is the newest one of the VS Code extension "Kotlin by JetBrains", or the server directory
# passed as the first argument. Needs Node.js.
set -euo pipefail
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fixture="$REPO/analyzers/tests/diagnostics"
installed_servers() {
  for extension in "$HOME"/.vscode{,-server}/extensions/jetbrains.kotlin-server-*; do
    [[ -x "$extension/server/bin/intellij-server" ]] || continue
    printf '%s\t%s\n' "${extension##*/}" "$extension/server"
  done
}
SERVER="${1:-$(installed_servers | sort -V | tail -n 1 | cut -f2-)}"
[ -x "$SERVER/bin/intellij-server" ] || { echo "FAILED: no Kotlin LSP found; pass its server directory"; exit 1; }
SERVER="$(cd -- "$SERVER" && pwd -P)"
mkdir -p "$REPO/artifacts/logs"
log="$REPO/artifacts/logs/analyzers-lsp-test.build.log"
# Keep the fixture's relative imports, but never open or remove a developer's
# workspace. Only this invocation can have generated the workspace we check.
scratch="$(mktemp -d "$REPO/artifacts/lsp.XXXXXXXX")"
trap 'rm -rf -- "${scratch:?}"' EXIT
DIR="$scratch/diagnostics"
mkdir "$DIR"
cp "$fixture"/{Diagnostics.ktproj,Cases.kt,verify-lsp.mjs} "$DIR/"
# The project does not compile because of the expected errors; the workspace is written before that.
dotnet build "$DIR/Diagnostics.ktproj" -c Release --nologo -m:1 -p:AppxGeneratePriEnabled=false -p:DotKtXLspWorkspace=true >"$log" 2>&1 || true
[ -f "$DIR/workspace.json" ] || { grep -E "error" "$log" | sort -u | head -20; echo "FAILED: no workspace.json (full log: $log)"; exit 1; }
node "$DIR/verify-lsp.mjs" "$SERVER" "$scratch/system"
