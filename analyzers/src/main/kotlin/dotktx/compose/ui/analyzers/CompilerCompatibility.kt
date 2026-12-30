package dotktx.compose.ui.analyzers

import java.lang.invoke.MethodHandle
import java.lang.invoke.MethodHandles
import org.jetbrains.kotlin.AbstractKtSourceElement
import org.jetbrains.kotlin.config.KotlinCompilerVersion
import org.jetbrains.kotlin.diagnostics.DiagnosticContext
import org.jetbrains.kotlin.diagnostics.DiagnosticReporter
import org.jetbrains.kotlin.diagnostics.KtDiagnostic
import org.jetbrains.kotlin.diagnostics.KtDiagnosticFactory1
import org.jetbrains.kotlin.diagnostics.Severity
import org.jetbrains.kotlin.diagnostics.rendering.BaseDiagnosticRendererFactory
import org.jetbrains.kotlin.psi.KtElement

/**
 * Creates and reports diagnostics that highlight the referenced name.
 *
 * One jar runs in kotc and in the Kotlin LSP, whose compilers describe the highlighted range with
 * different types: Kotlin 2.5.0 with `AbstractSourceElementPositioningStrategy`, the Kotlin 2.5.20
 * builds in the LSP with `PositioningStrategyKind`. The type is part of the signatures of the
 * diagnostic factory's constructor and of `onOrFallback`, so these two are looked up at run time.
 * A compiler with neither type makes the initialization fail with a [LinkageError].
 */
internal object NameDiagnostics {
    private val constructor = KtDiagnosticFactory1::class.java.constructors.single()
    private val newFactory: MethodHandle = MethodHandles.publicLookup().unreflectConstructor(constructor)
    private val onOrFallback: MethodHandle =
        MethodHandles.publicLookup().unreflect(KtDiagnosticFactory1::class.java.methods.single { it.name == "onOrFallback" })

    private val referencedName: Any = when (val type = onOrFallback.type().parameterType(3).simpleName) {
        "AbstractSourceElementPositioningStrategy" -> {
            val strategies = diagnosticsClass("SourceElementPositioningStrategies")
            strategies.getMethod("getREFERENCED_NAME_BY_QUALIFIED").invoke(strategies.getField("INSTANCE").get(null))
        }
        "PositioningStrategyKind" -> diagnosticsClass("PositioningStrategyKinds\$REFERENCED_NAME_BY_QUALIFIED").getField("INSTANCE").get(null)
        else -> throw LinkageError("Unknown positioning type $type")
    }

    private fun diagnosticsClass(name: String): Class<*> =
        Class.forName("org.jetbrains.kotlin.diagnostics.$name", true, KtDiagnosticFactory1::class.java.classLoader)

    fun factory(name: String, severity: Severity, renderers: BaseDiagnosticRendererFactory): KtDiagnosticFactory1<String> {
        val arguments = constructor.parameterTypes.map { type ->
            when {
                type == String::class.java -> name
                type == Severity::class.java -> severity
                type == BaseDiagnosticRendererFactory::class.java -> renderers
                type.isInstance(referencedName) -> referencedName
                // The PSI type. KtElement has the same name in both compilers; PsiElement does not,
                // because kotc relocates the IntelliJ classes under org.jetbrains.kotlin.com.intellij.
                type.isInstance(KtElement::class) -> KtElement::class
                else -> throw LinkageError("Unknown parameter ${type.name} in $constructor")
            }
        }
        @Suppress("UNCHECKED_CAST")
        return newFactory.invokeWithArguments(arguments) as KtDiagnosticFactory1<String>
    }

    context(context: DiagnosticContext, reporter: DiagnosticReporter)
    fun report(source: AbstractKtSourceElement?, factory: KtDiagnosticFactory1<String>, argument: String) {
        reporter.report(onOrFallback.invokeWithArguments(factory, source, argument, null, context) as KtDiagnostic?, context)
    }
}

/**
 * Runs [block], which uses the API of the compiler that loaded this jar.
 *
 * That API is not stable. In a compiler other than the one the jar was built for (an editor), an
 * incompatible API during diagnostics registration or checking turns the analyzers off to preserve
 * completion and highlighting. Propagate the error in the build compiler or if we cannot identify
 * the versions: a build must not lose diagnostics unnoticed.
 */
internal inline fun ifCompatible(block: () -> Unit) {
    if (Compatibility.failed) return
    try {
        block()
    } catch (e: LinkageError) {
        Compatibility.fail(e)
    }
}

internal object Compatibility {
    /** Set once the running compiler turned out to be incompatible. */
    @Volatile
    var failed: Boolean = false
        private set

    fun fail(error: LinkageError) {
        val builtFor = Compatibility::class.java.getResource("kotlin-version.txt")?.readText()?.trim()
        val running = KotlinCompilerVersion.getVersion()
        if (builtFor.isNullOrBlank() || running.isNullOrBlank() || builtFor == running) throw error
        failed = true
        System.err.println("DotKtX.Compose.UI.Analyzers was built for Kotlin $builtFor and does not work with Kotlin $running; its diagnostics are off. $error")
    }
}
