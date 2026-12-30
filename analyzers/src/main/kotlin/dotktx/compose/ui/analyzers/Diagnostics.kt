package dotktx.compose.ui.analyzers

import org.jetbrains.kotlin.diagnostics.KtDiagnosticFactoryToRendererMap
import org.jetbrains.kotlin.diagnostics.KtDiagnosticsContainer
import org.jetbrains.kotlin.diagnostics.Severity
import org.jetbrains.kotlin.diagnostics.rendering.BaseDiagnosticRendererFactory
import org.jetbrains.kotlin.diagnostics.rendering.CommonRenderers

/** Diagnostics reported by the analyzers. A factory's name is also the name that `@Suppress("...")` takes. */
object AnalyzerDiagnostics : KtDiagnosticsContainer() {
    /** A function marked `@RequiresSTAThread` called from a top-level `main` without `@STAThreadAttribute`. */
    val MAIN_WITHOUT_STA_THREAD = NameDiagnostics.factory("MAIN_WITHOUT_STA_THREAD", Severity.WARNING, AnalyzerDiagnosticMessages)

    /** Content for a parameter marked `@AtMostOneElementContent` that is certain to emit a second element. */
    val SEVERAL_ELEMENTS_IN_SINGLE_ELEMENT_CONTENT =
        NameDiagnostics.factory("SEVERAL_ELEMENTS_IN_SINGLE_ELEMENT_CONTENT", Severity.ERROR, AnalyzerDiagnosticMessages)

    override fun getRendererFactory(): BaseDiagnosticRendererFactory = AnalyzerDiagnosticMessages
}

internal object AnalyzerDiagnosticMessages : BaseDiagnosticRendererFactory() {
    override val MAP by KtDiagnosticFactoryToRendererMap("DotKtX.Compose.UI") { map ->
        map.put(
            AnalyzerDiagnostics.MAIN_WITHOUT_STA_THREAD,
            "{0} needs an STA main thread; mark main with @STAThreadAttribute (import System.STAThreadAttribute).",
            CommonRenderers.STRING,
        )
        map.put(
            AnalyzerDiagnostics.SEVERAL_ELEMENTS_IN_SINGLE_ELEMENT_CONTENT,
            "this is the second element in {0}, which holds at most one; wrap the elements in a layout container.",
            CommonRenderers.STRING,
        )
    }
}
