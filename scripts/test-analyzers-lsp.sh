#!/usr/bin/env bash
# Open analyzers/tests/diagnostics in the Kotlin LSP and check that the analyzers work there: completion
# and semantic tokens respond, and the reported diagnostics match the `// expect: NAME` comments.
# The server is the newest one of the VS Code extension "Kotlin by JetBrains", or the server directory
# passed as the first argument. Needs Node.js.
set -euo pipefail
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
DIR="$REPO/analyzers/tests/diagnostics"
SERVER="${1:-$(find "$HOME/.vscode-server/extensions" "$HOME/.vscode/extensions" -maxdepth 2 -path '*/jetbrains.kotlin-server-*/server' 2>/dev/null | sort -V | tail -n 1 || true)}"
[ -x "$SERVER/bin/intellij-server" ] || { echo "FAILED: no Kotlin LSP found; pass its server directory"; exit 1; }
mkdir -p "$REPO/artifacts/logs"
log="$REPO/artifacts/logs/analyzers-lsp-test.build.log"
trap 'rm -rf "$DIR/workspace.json" "$DIR/.dotkt"' EXIT
# The project does not compile because of the expected errors; the workspace is written before that.
dotnet build "$DIR/Diagnostics.ktproj" -c Release --nologo -m:1 -p:AppxGeneratePriEnabled=false -p:DotKtXLspWorkspace=true >"$log" 2>&1 || true
[ -f "$DIR/workspace.json" ] || { grep -E "error" "$log" | sort -u | head -20; echo "FAILED: no workspace.json (full log: $log)"; exit 1; }
system="$REPO/artifacts/lsp-system"
rm -rf "${system:?}"
node "$DIR/verify-lsp.mjs" "$SERVER" "$system"
