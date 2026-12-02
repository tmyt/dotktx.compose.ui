#!/usr/bin/env bash
# Rebuild and pack DotKtX.Compose.UI.Annotations, .Analyzers, .WinUI and .AppKit into artifacts/packages.
# The dependency DotKtX.AndroidX.Compose.Runtime is packed by ../dotktx.compose/scripts/pack.sh.
# The AppKit library needs the `macos` workload of the .NET SDK, which is also available on Linux and
# Windows; only AppKit applications need macOS. Without the workload the AppKit package is skipped.
set -euo pipefail
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$REPO"
OUT="$REPO/artifacts/packages"
rm -f "$OUT"/DotKtX.Compose.UI.*.nupkg
projects=(
  "$REPO/annotations/src/DotKtX.Compose.UI.Annotations/DotKtX.Compose.UI.Annotations.ktproj"
  "$REPO/analyzers/DotKtX.Compose.UI.Analyzers.proj"
  "$REPO/winui/src/DotKtX.Compose.UI.WinUI/DotKtX.Compose.UI.WinUI.ktproj"
)
if dotnet workload list | grep -q '^macos '; then
  projects+=("$REPO/appkit/src/DotKtX.Compose.UI.AppKit/DotKtX.Compose.UI.AppKit.ktproj")
else
  echo "SKIPPED DotKtX.Compose.UI.AppKit: the macos workload is not installed (dotnet workload install macos)" >&2
fi
for project in "${projects[@]}"; do
  # Rebuild so that a package never carries a stale assembly. PRI generation is a Windows-only step.
  dotnet build "$project" --configuration Release -t:Rebuild -m:1 -p:AppxGeneratePriEnabled=false "$@"
  dotnet pack "$project" --configuration Release --no-build --no-restore -m:1 -p:AppxGeneratePriEnabled=false -o "$OUT"
done
ls "$OUT"/DotKtX.Compose.UI.*.nupkg
