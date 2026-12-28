#!/usr/bin/env bash
# Build the counter sample against the packages (winui/tests/package-smoke), check that the analyzers
# from the packages ran, and run its UI Automation test on Windows unless --build-only is passed.
# Pack first: ../dotktx.compose/scripts/pack.sh, then scripts/pack.sh.
# DotKtX.Compose.UI.* and DotKtX.AndroidX.* are restored into a fresh cache, so an older copy of the
# same version is never tested; other packages are reused read-only from the global cache.
set -euo pipefail
if [[ $# -gt 1 || ( $# -eq 1 && $1 != --build-only ) ]]; then
  echo "Usage: $0 [--build-only]" >&2
  exit 2
fi
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$REPO"
CACHE="$(mktemp -d "${TMPDIR:-/tmp}/dotktx-compose-ui-packages.XXXXXX")"
trap 'rm -rf "${CACHE:?}"' EXIT
mkdir -p "$CACHE/fallback" "$CACHE/packages"
GLOBAL_PACKAGES="$(DOTNET_CLI_UI_LANGUAGE=en dotnet nuget locals global-packages --list | sed -n 's/^global-packages: //p')"
for directory in "$GLOBAL_PACKAGES"/*; do
  name="$(basename "$directory")"
  case "$name" in dotktx.compose.ui.*|dotktx.androidx.*) continue ;; esac
  ln -s "$directory" "$CACHE/fallback/$name"
done
export NUGET_HTTP_CACHE_PATH="$CACHE/http"
export RestorePackagesPath="$CACHE/packages"
export RestoreFallbackFolders="$CACHE/fallback"
project="$REPO/winui/tests/package-smoke/Counter.ktproj"
version="$(dotnet msbuild "$REPO/winui/src/DotKtX.Compose.UI.WinUI/DotKtX.Compose.UI.WinUI.ktproj" -getProperty:Version)"
mkdir -p "$REPO/artifacts/logs"
log="$REPO/artifacts/logs/package-smoke.build.log"
# PRI generation is a Windows-only step; the Windows App SDK task fails on Linux paths.
# The project directory's global.json selects .NET SDK 10, so dotnet runs from there.
if ! (cd "$(dirname "$project")" && dotnet build "$project" --configuration Release --nologo -t:Rebuild \
    -p:AppxGeneratePriEnabled=false -p:DotKtXComposeUIVersion="$version") >"$log" 2>&1; then
  grep -E "error|warning NU" "$log" | sort -u | head -40; echo "FAILED (full log: $log)"; exit 1
fi
# A reference conflict (MSB3277), for example on WinRT.Runtime, builds but can fail to load at run time.
if grep -E "warning (MSB3277|NU)" "$log"; then echo "FAILED: warnings (full log: $log)"; exit 1; fi
# The counter's main has no @STAThreadAttribute, so the analyzers from the package must report it.
if ! grep -q "warning .*needs an STA main thread" "$log"; then
  echo "FAILED: DotKtX.Compose.UI.Analyzers did not report main without @STAThreadAttribute (full log: $log)"; exit 1
fi
echo "BUILT package-smoke with DotKtX.Compose.UI.WinUI $version, .NET SDK $(cd "$(dirname "$project")" && dotnet --version)"
if [[ ${1:-} != --build-only ]]; then
  bash "$REPO/scripts/uia.sh" counter "$REPO/winui/tests/package-smoke/bin/Release/net10.0-windows10.0.19041.0/win-x64"
fi
echo "PASS package-smoke"
