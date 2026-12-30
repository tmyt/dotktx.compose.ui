// Runs the Kotlin LSP on this directory's workspace.json and compares the diagnostics it reports for
// Cases.kt with the `// expect: NAME` comments. Started by scripts/test-analyzers-lsp.sh.
// usage: node verify-lsp.mjs <server directory> <system directory>
import { spawn } from "node:child_process"
import { existsSync, readFileSync } from "node:fs"
import { dirname, join } from "node:path"
import { fileURLToPath, pathToFileURL } from "node:url"

const [serverDir, systemDir] = process.argv.slice(2)
const projectDir = dirname(fileURLToPath(import.meta.url))
const rootUri = pathToFileURL(projectDir).href
const uri = pathToFileURL(join(projectDir, "Cases.kt")).href
const source = readFileSync(join(projectDir, "Cases.kt"), "utf8")
const analyzerDiagnostics = ["MAIN_WITHOUT_STA_THREAD", "SEVERAL_ELEMENTS_IN_SINGLE_ELEMENT_CONTENT"]

const server = spawn(join(serverDir, "bin", "intellij-server"),
    ["--stdio", "--system-path", systemDir, "--log-level", "WARNING"],
    { cwd: projectDir, stdio: ["pipe", "pipe", "pipe"] })
let serverOutput = ""
let finished = false
server.stderr.setEncoding("utf8").on("data", chunk => serverOutput += chunk)
server.on("exit", code => {
    if (!finished) fail(`the server exited with code ${code}`)
})

function fail(message) {
    finished = true
    console.log(serverOutput.slice(-3000))
    console.log(`FAILED analyzers in the Kotlin LSP: ${message}`)
    server.kill()
    process.exit(1)
}

const pending = new Map()
let lastId = 0
let incoming = Buffer.alloc(0)

function send(message) {
    const body = Buffer.from(JSON.stringify({ jsonrpc: "2.0", ...message }))
    server.stdin.write(`Content-Length: ${body.length}\r\n\r\n`)
    server.stdin.write(body)
}

function request(method, params, timeout = 180_000) {
    const id = ++lastId
    send({ id, method, params })
    return new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error(`${method} timed out`)), timeout)
        pending.set(id, response => {
            clearTimeout(timer)
            if (response.error) reject(new Error(response.error.message))
            else resolve(response.result)
        })
    })
}

function answer({ method, params }) {
    if (method === "workspace/configuration") return params.items.map(() => null)
    if (method === "workspace/workspaceFolders") return [{ uri: rootUri, name: "Diagnostics" }]
    return null
}

server.stdout.on("data", chunk => {
    incoming = Buffer.concat([incoming, chunk])
    for (;;) {
        const headerEnd = incoming.indexOf("\r\n\r\n")
        if (headerEnd < 0) return
        const bodyStart = headerEnd + 4
        const length = Number(/Content-Length:\s*(\d+)/i.exec(incoming.subarray(0, headerEnd))[1])
        if (incoming.length < bodyStart + length) return
        const message = JSON.parse(incoming.subarray(bodyStart, bodyStart + length))
        incoming = incoming.subarray(bodyStart + length)
        if (message.method === undefined) {
            pending.get(message.id)?.(message)
            pending.delete(message.id)
        } else if (message.id !== undefined) {
            send({ id: message.id, result: answer(message) })
        }
    }
})

const sleep = milliseconds => new Promise(resolve => setTimeout(resolve, milliseconds))

/** The position after the first occurrence of [needle]. */
function positionAfter(needle) {
    const lines = source.slice(0, source.indexOf(needle) + needle.length).split("\n")
    return { line: lines.length - 1, character: lines.at(-1).length }
}

/** Repeats the completion request until the workspace is indexed. */
async function waitForCompletion(needle, expected) {
    const deadline = Date.now() + 240_000
    let last = "no result"
    while (Date.now() < deadline) {
        try {
            const result = await request("textDocument/completion", { textDocument: { uri }, position: positionAfter(needle) })
            const labels = (Array.isArray(result) ? result : result?.items ?? []).map(item => item.label)
            if (labels.includes(expected)) return
            last = `${labels.length} other items`
        } catch (error) {
            last = error.message
        }
        await sleep(2_000)
    }
    fail(`completion did not return ${expected}: ${last}`)
}

function expectedDiagnostics(text) {
    return text.split("\n").flatMap((line, index) => {
        const name = /\/\/ expect: (\w+)$/.exec(line)?.[1]
        return name ? [`${index + 1}: ${name}`] : []
    })
}

/** Compares all errors and all diagnostics of the analyzers with the expect comments in [text]. */
async function checkDiagnostics(what, text) {
    const expected = expectedDiagnostics(text).join("\n")
    const deadline = Date.now() + 30_000
    let actual
    do {
        const report = await request("textDocument/diagnostic", { textDocument: { uri } })
        actual = report.items
            .filter(item => item.severity === 1 || analyzerDiagnostics.includes(item.code))
            .sort((a, b) => a.range.start.line - b.range.start.line)
            .map(item => `${item.range.start.line + 1}: ${item.code ?? item.message}`)
            .join("\n")
        if (actual === expected) return
        await sleep(1_000)
    } while (Date.now() < deadline)
    fail(`${what}\nexpected:\n${expected}\nreported:\n${actual}`)
}

try {
    await request("initialize", {
        processId: process.pid,
        rootUri,
        workspaceFolders: [{ uri: rootUri, name: "Diagnostics" }],
        initializationOptions: { defaultSdk: null, buildTools: { [rootUri]: "json" }, indexDir: join(systemDir, "index") },
        capabilities: {
            workspace: { configuration: true, workspaceFolders: true },
            textDocument: {
                completion: {},
                diagnostic: {},
                semanticTokens: { requests: { full: true }, tokenTypes: [], tokenModifiers: [], formats: ["relative"] },
            },
        },
    })
    send({ method: "initialized", params: {} })
    send({ method: "textDocument/didOpen", params: { textDocument: { uri, languageId: "kotlin", version: 1, text: source } } })

    await waitForCompletion("fun Unmarked() {\n    TextBl", "TextBlock")
    const tokens = await request("textDocument/semanticTokens/full", { textDocument: { uri } })
    if (!tokens?.data?.length) fail("no semantic tokens")
    await checkDiagnostics("Cases.kt", source)

    // An edit in the editor: the warning, which kotc does not print next to errors.
    const edited = source
        .replace("@STAThreadAttribute\nfun main() = application {", "\nfun main() = application { // expect: MAIN_WITHOUT_STA_THREAD")
    if (edited === source) fail("Cases.kt has no main to edit")
    send({ method: "textDocument/didChange", params: { textDocument: { uri, version: 2 }, contentChanges: [{ text: edited }] } })
    await checkDiagnostics("after the edit", edited)

    finished = true
    await request("shutdown", null, 20_000)
    send({ method: "exit" })
} catch (error) {
    fail(error.message)
}
const build = join(serverDir, "build.txt")
console.log(`PASS analyzers in the Kotlin LSP ${existsSync(build) ? readFileSync(build, "utf8").trim() : ""} (${expectedDiagnostics(source).length + 1} diagnostics)`)
setTimeout(() => { server.kill(); process.exit(0) }, 2_000)
