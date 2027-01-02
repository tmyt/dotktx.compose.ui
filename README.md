# DotKtX.Compose.UI (experimental)

Compose for native UI toolkits on DotKt. Application code is ordinary Compose (`@Composable`,
`remember`, `mutableStateOf`, effects, `CompositionLocal`); the tree Compose maintains is a tree of
native WinUI 3 elements (on Windows) or AppKit views (on macOS). The toolkit keeps rendering, input,
text, IME, accessibility and theming; WinUI also keeps layout, while the AppKit backend lays out its
containers itself. It is built directly on the Compose runtime (`DotKtX.AndroidX.Compose.Runtime`, from
`dotktx.compose`), not on `androidx.compose.ui`.

```kotlin
@STAThreadAttribute // WinUI runs on an STA thread; without it, application { } starts one of its own.
fun main() = application {
    Window(onCloseRequest = ::exitApplication, title = "Counter") {
        var count by remember { mutableIntStateOf(0) }
        Button(onClick = { count++ }, modifier = Modifier.align(Alignment.Center)) {
            TextBlock("$count")
        }
    }
}
```

| Package | Kotlin package | State |
|---|---|---|
| `DotKtX.Compose.UI.WinUI` | `dotktx.compose.ui.winui` | experimental; .NET 10; DotKt SDK 0.9.45 |
| `DotKtX.Compose.UI.AppKit` | `dotktx.compose.ui.appkit` | experimental; .NET 10; DotKt SDK 0.9.45 |

The same program on AppKit (macOS). Controls take title strings instead of content, and `main` needs no
thread attribute because AppKit runs on the main thread:

```kotlin
fun main() = application {
    Window(onCloseRequest = ::exitApplication, title = "Counter") {
        var count by remember { mutableIntStateOf(0) }
        StackView(Modifier.align(Alignment.Center), spacing = 8.0, alignment = Alignment.Center) {
            Label("Count: $count")
            Button("Increment", onClick = { count++ })
        }
    }
}
```

Design: [`docs/design-winui.md`](docs/design-winui.md), [`docs/design-appkit.md`](docs/design-appkit.md).

## Status

`DotKtX.Compose.UI.WinUI` is its own assembly over the separately built Compose runtime DLL. All
eight samples (counter, gallery, shell, interop, inputs, pickers, collections, commands) run on
Windows and pass their UI Automation tests.

| Composables | |
|---|---|
| Host | `application`, `Window` (multiple windows, close through `onCloseRequest`, `rememberWindowState`: size, position, maximized), `ContentDialog`, `ComposeHost` (Compose inside an existing WinUI app) |
| Text and buttons | `TextBlock`, `Button`, `HyperlinkButton`, `ToggleButton`, `RepeatButton`, `DropDownButton`, `SplitButton`, `ToggleSplitButton` |
| Inputs | `TextBox`, `PasswordBox`, `NumberBox`, `AutoSuggestBox`, `RichEditBox` (uncontrolled), `CheckBox`, `RadioButton`, `ToggleSwitch`, `Slider`, `ComboBox`, `RatingControl`, `ColorPicker` |
| Dates and times | `DatePicker`, `TimePicker`, `CalendarDatePicker`, `CalendarView` |
| Status | `ProgressBar`, `ProgressRing`, `InfoBar`, `InfoBadge`, `PersonPicture`, `Image` |
| Layout | `StackPanel`, `Grid` (children take `Modifier.cell(row, column)`), `Border`, `ScrollViewer`, `Viewbox`, `Canvas` (children take `Modifier.position(left, top)`), `RelativePanel` (the XAML counterpart of `ConstraintLayout`: `createRefs()` and `Modifier.relative(ref) { below(title) }`), `SplitView`, `Expander` |
| Collections | `LazyItems` (virtualized over `ItemsRepeater`), `ListView`, `GridView` (single, multiple or no selection), `TreeView`, `FlipView`, `PipsPager`; optional keys keep per-item state |
| Navigation | `TitleBar`, `NavigationView`, `TabView`, `BreadcrumbBar`, `SelectorBar` |
| Commands and menus | `CommandBar` (`CommandBarEntry`), `MenuBar` (`MenuBarMenu`), `MenuEntry`, `Modifier.contextMenu` |
| Popups | `Flyout`, `TeachingTip`, anchored with `rememberPopupAnchor` and `Modifier.popupAnchor` |
| Web | `WebView2` |
| Interop | `WinUIElement` (any other control) |
| Icons | `Icon`: `Symbol`, `Glyph` (font glyph), `Bitmap`, `Image`, `Source` (any WinUI `IconSource`), taken by every icon parameter |
| Modifiers | `align`, `margin`, `padding`, `width`, `height`, `size`, `widthIn`, `heightIn`, `alpha`, `toolTip`, `semantics`, `testTag`, `requestedTheme`, `contextMenu`, `popupAnchor`, `property` |
| Locals | `LocalWindow`, `LocalDispatcherQueue` |

Inputs are controlled: the composition's value is the source of truth, and an edit the application
does not accept is undone.

### Status of the AppKit backend

`DotKtX.Compose.UI.AppKit` has two samples (counter, gallery) and an in-process smoke test. Like the
WinUI package it brings `DotKtX.Compose.UI.Analyzers`, which reports a second element in single-child
content (`Window`, `Box`, `ScrollView`) at build time.

| Composables | |
|---|---|
| Host | `application`, `Window` (multiple windows, close through `onCloseRequest`, `rememberWindowState`: size, position, maximized), `ComposeHost` (Compose inside an existing AppKit view tree) |
| Text and buttons | `Label`, `Button` |
| Inputs | `TextField`, `SecureTextField`, `CheckBox`, `RadioButton`, `Switch`, `Slider`, `PopUpButton` |
| Status | `ProgressIndicator` |
| Layout | `StackView`, `Box`, `ScrollView` |
| Menus | `MenuBar` (`MenuBarMenu`), `MenuEntry`, `Modifier.contextMenu` |
| Interop | `AppKitView` (any other `NSView`) |
| Modifiers | `align`, `margin`, `padding`, `width`, `height`, `size`, `widthIn`, `heightIn`, `alpha`, `toolTip`, `semantics`, `testTag`, `hidden`, `contextMenu` |
| Locals | `LocalWindow`, `LocalDispatchQueue` |

Inputs are controlled, as in the WinUI backend.

## Build

Requires .NET SDK 10 or 11, Java 21+ on `PATH`, network access for the first build, and a checkout
of `dotktx.compose` next to this repository (`../dotktx.compose`). Running the sample requires
Windows with the Windows App SDK 2.2 runtime.

```bash
bash scripts/build.sh
```

Output: `artifacts/bin/winui/samples/<sample>/Release/net10.0-windows10.0.19041.0/win-x64/`.
Start a sample with its `.exe` (`Counter.exe`, `Gallery.exe`). The application manifest, which makes
WinUI per-monitor (V2) DPI aware, is embedded in that apphost; `dotnet Counter.dll` runs under
`dotnet.exe`'s manifest and is DPI-unaware. Applications that reference `DotKtX.Compose.UI.WinUI`
get the same default manifest from the package's `buildTransitive` targets unless they set
`ApplicationManifest` themselves.

The Windows App SDK runtime that an unpackaged app loads at startup is the version the app itself
references (`Microsoft.WindowsAppSDK`); the same `buildTransitive` targets write it to the app's
runtimeconfig.json. Apps that start WinUI themselves call `bootstrapWindowsAppSDK()` before
`Application.Start` (see `winui/samples/interop`).

On WSL with Windows interop, `bash scripts/uia.sh <sample>` (for example `counter`) starts a sample on Windows
and runs its UI Automation test (`winui/tests/uia/`).

### Build on macOS

Requires macOS with the .NET SDK's `macos` workload, Xcode, Java 21+ on `PATH` and a checkout of
`dotktx.compose` next to this repository (`../dotktx.compose`).

```bash
bash scripts/build-appkit.sh   # counter, gallery and the smoke test
bash scripts/smoke-appkit.sh   # runs appkit/tests/smoke
```

Output: `artifacts/bin/appkit/samples/<sample>/Release/net10.0-macos26.0/<rid>/<Name>.app` (`Counter.app`,
`Gallery.app`), with `<rid>` `osx-arm64` or `osx-x64` for the machine. Applications target
`net10.0-macos26.0`, the SDK pack that is pinned; `Directory.Build.props` sets `ValidateXcodeVersion=false`
because that pack builds with any newer Xcode, which this setup expects. Applications build for the host
architecture (a universal Release bundle fails code-signature validation). Design:
[`docs/design-appkit.md`](docs/design-appkit.md).

## Packages

Reference `DotKtX.Compose.UI.WinUI` or `DotKtX.Compose.UI.AppKit` version **0.4.7** from NuGet.org.
A WinUI application also references `Microsoft.WindowsAppSDK`. The Compose UI package brings the
Compose runtime and, through it, the Compose compiler plugin
(`DotKtX.AndroidX.Compose.Compiler`), so `@Composable` code compiles without further setup. It also
brings `DotKtX.Compose.UI.Analyzers`, a compiler plugin that reports mistakes at build time and in the
editor, such as a `main` without `@STAThreadAttribute`; set `DotKtXComposeUIAnalyzersEnabled` to
`false` to build without it. Packages built from this source use a direct `DotKt.Stdlib`
version floor where referenced; published versions and transitive dependencies may still impose exact pins.
DotKt 0.9.x does not guarantee a stable ABI.

A complete application project:

```xml
<Project Sdk="DotKt.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <!-- net10.0-windows10.0.19041.0 or any later Windows version, such as 10.0.26100.0. -->
    <TargetFramework>net10.0-windows10.0.19041.0</TargetFramework>
    <UseWinUI>true</UseWinUI>
    <WindowsPackageType>None</WindowsPackageType>
    <!-- The application manifest (DPI awareness) is embedded in the <name>.exe apphost. -->
    <RuntimeIdentifier>win-x64</RuntimeIdentifier>
    <SelfContained>false</SelfContained>
    <!-- The class that holds `fun main()`: MainKt for Main.kt. -->
    <StartupObject>MainKt</StartupObject>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="DotKtX.Compose.UI.WinUI" Version="[0.4.7]" />
    <PackageReference Include="Microsoft.WindowsAppSDK" Version="2.2.0" />
  </ItemGroup>
</Project>
```

with `global.json` pinning the DotKt SDK the packages were built with:

```json
{ "msbuild-sdks": { "DotKt.Sdk": "0.9.45" } }
```

The library is compiled against the Windows SDK projection that .NET SDK 10 selects
(`WindowsSdkPackageVersion` 10.0.19041.57, WinRT.Runtime 2.2.0.0) rather than the newer one .NET SDK 11
selects, so applications built with either provide the WinRT.Runtime version it references or a newer
one.

```bash
bash ../dotktx.compose/scripts/pack.sh   # Compose runtime and compiler plugin packages
bash scripts/pack.sh                     # DotKtX.Compose.UI.Annotations, .Analyzers, .WinUI and .AppKit into artifacts/packages
bash scripts/verify-packages.sh          # counter built from the packages, run with its UI Automation test
```

`scripts/verify-packages.sh` restores the packages into a fresh cache and builds
`winui/tests/package-smoke` as an application outside the repository would: empty
`Directory.Build.*` files shadow the repository's, and its `global.json` selects .NET SDK 10. The
application manifest, the Windows App SDK version and the compiler plugin come from the packages alone,
and a reference conflict warning (MSB3277) fails the check.

## Maintainer releases

The [release workflow](.github/workflows/release.yml) packs all four Compose UI packages and
runs the analyzer tests and package smoke build on pull requests. The smoke build uses
`scripts/verify-packages.sh --build-only`; the default still runs UI Automation locally.
The workflow does not run `scripts/test-analyzers-lsp.sh`, which checks the analyzers in an installed
Kotlin LSP; run it locally after changing the analyzers and when a new Kotlin LSP comes out.
The workflow pins a sibling `dotktx.compose` commit. Pull requests pack the sibling locally;
release tags use its published GitHub assets for the package smoke build. Update that pin together with the
expected Compose runtime and compiler plugin versions when upgrading Compose.

Before releasing, set `DotKtXComposeUIVersion` and confirm that the required DotKt SDK, Compose
compiler and runtime, AtomicFU and Coroutines versions have GitHub Releases. The `v<version>` Git tag
must match all four packages.

For NuGet.org Trusted Publishing, set the `release` environment variable `NUGET_USER` to the
personal NuGet.org profile name (`tmyt`). Configure the personal policy for owner `tmyt`,
repository `dotktx.compose.ui`, workflow `release.yml`, and GitHub environment `release`.
Use **Push new packages and package versions**, scoped to `DotKtX.Compose.UI.*`.
The workflow attaches the original packages to GitHub after NuGet.org accepts them.
Publication runs only for a matching version tag, never for a pull request or branch dispatch.

After a partial upload, use **Re-run failed jobs** on the original run. Do not dispatch again or
rebuild: the publish job must reuse the original `unsigned-nupkgs` artifact.
