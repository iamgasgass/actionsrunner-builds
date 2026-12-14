import Foundation
import Observation
import UniformTypeIdentifiers

/// Tipo dei file .shortcut (dichiarato come "imported" nell'Info.plist dell'app).
extension UTType {
    static let appleShortcut = UTType(importedAs: "com.apple.shortcut", conformingTo: .data)
}

/// Modalità di `shortcuts sign`.
enum ShortcutSignMode: String, Codable, CaseIterable, Identifiable {
    case anyone
    case peopleWhoKnowMe = "people-who-know-me"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .anyone: return "Chiunque"
        case .peopleWhoKnowMe: return "Solo i miei contatti"
        }
    }
    var detail: String {
        switch self {
        case .anyone: return "Firma con certificato Apple: lo Shortcut si importa su qualsiasi iPhone."
        case .peopleWhoKnowMe: return "Importabile solo da chi ha il mittente (l'account del Mac) tra i contatti."
        }
    }
}

/// Dove avviene la firma.
enum ShortcutSignMethod: String, Codable, CaseIterable, Identifiable {
    /// server su Render con shortcut-sign (Linux, chiave del tuo Apple ID): niente Mac
    case server
    /// `shortcuts sign` su un Mac con iCloud registrato come runner self-hosted di GitHub
    case githubRunner

    var id: String { rawValue }
    var label: String {
        switch self {
        case .server: return "Server"
        case .githubRunner: return "Mac-runner"
        }
    }
}

/// Uno Shortcut da firmare (o già firmato).
struct ShortcutSignJob: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String            // nome senza estensione
    var importedAt: Date
    var sizeBytes: Int64
    var mode: ShortcutSignMode = .anyone
    var method: ShortcutSignMethod?
    /// Esito della verifica della firma fatta dal server.
    var verified: Bool?
    /// Etichette di `runs-on` (es. "self-hosted, macOS").
    var runnerLabels: String?
    var repo: String?
    var branch: String?
    var cloudRunId: UUID?       // CloudRunModel.id in RunCenter
    var signedAt: Date?
    var failure: String?

    var folder: URL { ShortcutSignCenter.root.appendingPathComponent(id.uuidString, isDirectory: true) }
    var inputURL: URL { folder.appendingPathComponent("input", isDirectory: true).appendingPathComponent("\(name).shortcut") }
    var signedURL: URL { folder.appendingPathComponent("signed", isDirectory: true).appendingPathComponent("\(name)-firmato.shortcut") }
    /// Mini-repository caricato su GitHub (workflow + file da firmare).
    var repoURL: URL { folder.appendingPathComponent("repo", isDirectory: true) }

    var isSigned: Bool { signedAt != nil && FileManager.default.fileExists(atPath: signedURL.path) }
}

/// Firma degli Shortcut sui runner macOS di GitHub (`shortcuts sign`), usando lo stesso motore
/// che esegue i workflow: caricamento con la Git Data API, avvio con push, monitoraggio, artifact.
@MainActor
@Observable
final class ShortcutSignCenter {
    nonisolated static let workflowPath = ".github/workflows/sign-shortcut.yml"
    nonisolated static let artifactName = "shortcut-firmato"
    nonisolated static let defaultBranch = "shortcut-signer"
    nonisolated static let defaultRepoName = "shortcut-signer"
    /// `shortcuts sign` richiede un Mac con iCloud attivo: i Mac ospitati da GitHub non lo hanno
    /// (errore "you must be signed into iCloud"), quindi serve un runner self-hosted.
    nonisolated static let defaultRunnerLabels = "self-hosted, macOS"

    nonisolated static var root: URL { AppPaths.ensure(AppPaths.support.appendingPathComponent("Shortcuts", isDirectory: true)) }
    private static var indexURL: URL { AppPaths.support.appendingPathComponent("shortcut-jobs.json") }

    var jobs: [ShortcutSignJob] = []
    var importError: String?
    /// Ultimo Shortcut importato (per aprirlo subito, es. quando arriva come allegato).
    var lastImported: UUID?
    /// Job in attesa dell'artifact firmato.
    var collecting: Set<UUID> = []
    /// Job in firma sul server.
    var serverSigning: Set<UUID> = []

    var defaultMethod: ShortcutSignMethod {
        get { ShortcutSignMethod(rawValue: UserDefaults.standard.string(forKey: "signer.method") ?? "") ?? .server }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "signer.method") }
    }

    /// Repository e branch predefiniti per le prossime firme.
    var defaultRepo: String {
        get { UserDefaults.standard.string(forKey: "signer.repo") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "signer.repo") }
    }

    var defaultRunner: String {
        get { UserDefaults.standard.string(forKey: "signer.runner") ?? Self.defaultRunnerLabels }
        set { UserDefaults.standard.set(newValue, forKey: "signer.runner") }
    }

    @ObservationIgnored private var watchers: [UUID: Task<Void, Never>] = [:]

    init() { load() }

    // MARK: Persistenza

    private func load() {
        guard let d = try? Data(contentsOf: Self.indexURL) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        jobs = ((try? dec.decode([ShortcutSignJob].self, from: d)) ?? [])
            .filter { FileManager.default.fileExists(atPath: $0.inputURL.path) }
            .sorted { $0.importedAt > $1.importedAt }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(jobs) { try? d.write(to: Self.indexURL, options: .atomic) }
    }

    func job(_ id: UUID) -> ShortcutSignJob? { jobs.first { $0.id == id } }

    private func update(_ j: ShortcutSignJob) {
        if let i = jobs.firstIndex(where: { $0.id == j.id }) { jobs[i] = j; save() }
    }

    func delete(_ j: ShortcutSignJob) {
        watchers[j.id]?.cancel()
        watchers.removeValue(forKey: j.id)
        try? FileManager.default.removeItem(at: j.folder)
        jobs.removeAll { $0.id == j.id }
        save()
    }

    // MARK: Importazione

    /// `true` se il file va gestito da questa scheda: un .shortcut, o uno zip che ne contiene
    /// almeno uno e non è una repository con workflow.
    nonisolated static func handles(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ext == "shortcut" { return true }
        guard ext == "zip" else { return false }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: url, options: .alwaysMapped),
              let names = try? ZipUtil.entries(of: d).map(\.name) else { return false }
        let hasShortcut = names.contains { $0.lowercased().hasSuffix(".shortcut") && !$0.contains("__MACOSX") }
        let hasWorkflows = names.contains { $0.contains(".github/workflows/") }
        return hasShortcut && !hasWorkflows
    }

    /// Importa un file .shortcut (anche ricevuto come allegato) o tutti quelli contenuti in uno zip.
    @discardableResult
    func importItem(at url: URL) async -> [ShortcutSignJob] {
        importError = nil
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        do {
            var sources: [URL] = []
            var cleanup: URL?
            if url.pathExtension.lowercased() == "zip" {
                let dir = AppPaths.temp.appendingPathComponent("shortcut-zip-\(UUID().uuidString)", isDirectory: true)
                cleanup = dir
                try await Task.detached { try ZipUtil.unzip(url, to: dir) }.value
                sources = ZipUtil.listFiles(in: dir)
                    .filter { $0.url.pathExtension.lowercased() == "shortcut" && !$0.relative.contains("__MACOSX") }
                    .map(\.url)
                if sources.isEmpty { throw ZipUtil.ZipError(message: "lo zip non contiene file .shortcut") }
            } else {
                sources = [url]
            }
            defer { if let cleanup { try? fm.removeItem(at: cleanup) } }

            var added: [ShortcutSignJob] = []
            for src in sources {
                let data = try Data(contentsOf: src)
                guard !data.isEmpty else { continue }
                let name = Self.cleanName(src.deletingPathExtension().lastPathComponent)
                var job = ShortcutSignJob(id: UUID(), name: name, importedAt: Date(), sizeBytes: Int64(data.count))
                job.repo = defaultRepo.isEmpty ? nil : defaultRepo
                job.branch = Self.defaultBranch
                try fm.createDirectory(at: job.inputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: job.inputURL)
                jobs.insert(job, at: 0)
                added.append(job)
            }
            save()
            lastImported = added.first?.id
            return added
        } catch {
            importError = "Importazione non riuscita: \(error.localizedDescription)"
            return []
        }
    }

    nonisolated static func cleanName(_ s: String) -> String {
        let allowed = s.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == " " || $0 == "." ? $0 : "-" }
        var r = String(allowed).trimmingCharacters(in: CharacterSet(charactersIn: "-. "))
        for suffix in ["-firmato", "-signed"] where r.lowercased().hasSuffix(suffix) { r = String(r.dropLast(suffix.count)) }
        return r.isEmpty ? "Shortcut" : String(r.prefix(80))
    }

    /// Un file firmato è un Apple Encrypted Archive ("AEA1"); uno non firmato è una plist binaria.
    nonisolated static func looksSigned(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        return (try? h.read(upToCount: 4)) == Data("AEA1".utf8)
    }

    // MARK: Workflow

    /// "self-hosted, macOS" -> ['self-hosted', 'macOS']
    nonisolated static func runsOn(_ labels: String) -> String {
        var list = labels.split(whereSeparator: { $0 == "," || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if list.isEmpty { list = ["self-hosted", "macOS"] }
        return "[" + list.map { "'" + $0.replacingOccurrences(of: "'", with: "''") + "'" }.joined(separator: ", ") + "]"
    }

    nonisolated static func usesHostedRunner(_ labels: String) -> Bool {
        !labels.lowercased().contains("self-hosted")
    }

    nonisolated static func workflowYAML(branch: String, mode: ShortcutSignMode, runner: String = defaultRunnerLabels) -> String {
        let b = branch.replacingOccurrences(of: "'", with: "''")
        return """
        # Generato da Shortcut Signer: firma i file in shortcuts/ con `shortcuts sign` sul Mac-runner (self-hosted, con iCloud).
        name: Firma Shortcut

        on:
          push:
            branches: ['\(b)']
          workflow_dispatch:

        permissions:
          contents: read

        jobs:
          sign:
            name: Firma (shortcuts sign --mode \(mode.rawValue))
            runs-on: \(runsOn(runner))
            timeout-minutes: 15
            env:
              SIGN_MODE: \(mode.rawValue)
            steps:
              - uses: actions/checkout@v6

              - name: Firma gli Shortcut
                shell: bash
                run: |
                  set -u
                  shopt -s nullglob
                  mkdir -p signed
                  files=(shortcuts/*.shortcut)
                  if [ ${#files[@]} -eq 0 ]; then
                    echo "::notice::Nessun file .shortcut da firmare"
                    exit 0
                  fi
                  sw_vers
                  if ! command -v shortcuts >/dev/null; then
                    echo "::error::Comando shortcuts non trovato: serve un Mac con macOS 12 o successivo"
                    exit 1
                  fi
                  status=0
                  for f in "${files[@]}"; do
                    name="$(basename "$f" .shortcut)"
                    out="signed/${name}-firmato.shortcut"
                    echo "::group::Firma di $f"
                    if shortcuts sign --mode "$SIGN_MODE" --input "$f" --output "$out" && [ -s "$out" ]; then
                      magic="$(head -c 4 "$out")"
                      echo "Firmato: $out ($(stat -f%z "$out") byte, intestazione $magic)"
                      echo "- ✅ \\`$name\\` firmato ($SIGN_MODE)" >> "$GITHUB_STEP_SUMMARY"
                    else
                      echo "::error file=$f::shortcuts sign non è riuscito per $f"
                      echo "- ❌ \\`$name\\`: firma non riuscita" >> "$GITHUB_STEP_SUMMARY"
                      rm -f "$out"
                      status=1
                    fi
                    echo "::endgroup::"
                  done
                  exit $status

              - name: Carica gli Shortcut firmati
                if: always()
                uses: actions/upload-artifact@v6
                with:
                  name: \(artifactName)
                  path: signed/*.shortcut
                  if-no-files-found: ignore
                  retention-days: 7

        """
    }

    /// Prepara il mini-repository: workflow, file da firmare, LEGGIMI.
    nonisolated static func prepareRepository(for job: ShortcutSignJob, branch: String) throws {
        let fm = FileManager.default
        try? fm.removeItem(at: job.repoURL)
        let wf = job.repoURL.appendingPathComponent(workflowPath)
        try fm.createDirectory(at: wf.deletingLastPathComponent(), withIntermediateDirectories: true)
        try workflowYAML(branch: branch, mode: job.mode, runner: job.runnerLabels ?? defaultRunnerLabels).write(to: wf, atomically: true, encoding: .utf8)
        let dir = job.repoURL.appendingPathComponent("shortcuts", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try fm.copyItem(at: job.inputURL, to: dir.appendingPathComponent("\(job.name).shortcut"))
        let readme = """
        # Shortcut Signer

        Branch gestito dall'app Shortcut Signer: a ogni push il runner firma i file in `shortcuts/`
        con `shortcuts sign --mode \(job.mode.rawValue)` (runner `\(job.runnerLabels ?? defaultRunnerLabels)`, un Mac
        con iCloud attivo) e li pubblica come artifact `\(artifactName)`.
        Il contenuto del branch viene sostituito a ogni firma.

        """
        try readme.write(to: job.repoURL.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
    }

    // MARK: Firma

    /// Carica lo Shortcut nel repository e avvia la firma su GitHub.
    func sign(_ id: UUID, repo: String, branch: String, mode: ShortcutSignMode, runner: String,
              runs: RunCenter, api: GitHubAPI) throws -> CloudRunModel {
        guard var job = job(id) else { throw GitHubError(status: 0, message: "Shortcut non trovato") }
        job.repo = repo
        job.branch = branch
        job.mode = mode
        job.runnerLabels = runner
        job.method = .githubRunner
        job.verified = nil
        job.failure = nil
        job.signedAt = nil
        try? FileManager.default.removeItem(at: job.signedURL.deletingLastPathComponent())
        try Self.prepareRepository(for: job, branch: branch)
        defaultRepo = repo
        defaultRunner = runner
        defaultMethod = .githubRunner

        let req = CloudRunRequest(
            projectId: nil, projectURL: job.repoURL, repo: repo, branch: branch,
            workflowPath: Self.workflowPath, workflowFile: "sign-shortcut.yml", title: "Firma \(job.name)",
            trigger: .push, inputs: [:], commitMessage: "Shortcut Signer: firma \(job.name) (\(mode.rawValue))",
            syncSecrets: false, secrets: [:], variables: [:])
        let model = runs.startCloud(req, api: api)
        job.cloudRunId = model.id
        update(job)
        watch(job.id, runs: runs)
        return model
    }

    /// Firma sul server di Render: invia il file e salva lo Shortcut firmato.
    func signOnServer(_ id: UUID) async {
        guard var job = job(id), !serverSigning.contains(id) else { return }
        serverSigning.insert(id)
        defer { serverSigning.remove(id) }
        job.method = .server
        job.failure = nil
        job.signedAt = nil
        job.verified = nil
        job.cloudRunId = nil
        update(job)
        defaultMethod = .server
        do {
            let r = try await SignerServer.sign(file: job.inputURL, name: job.name)
            let dest = job.signedURL
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try r.data.write(to: dest, options: .atomic)
            guard var j = self.job(id) else { return }
            j.signedAt = Date()
            j.verified = r.verified
            update(j)
        } catch {
            fail(id, error.localizedDescription)
        }
    }

    /// Riprende l'attesa dei job avviati e non ancora firmati (es. dopo il riavvio dell'app).
    func resumePending(runs: RunCenter) {
        for j in jobs where j.method != .server && j.cloudRunId != nil && !j.isSigned && j.failure == nil { watch(j.id, runs: runs) }
    }

    func cloudRun(for job: ShortcutSignJob, runs: RunCenter) -> CloudRunModel? {
        guard job.method != .server, let id = job.cloudRunId else { return nil }
        return runs.cloudRuns.first { $0.id == id }
    }

    /// Attende la fine della run, scarica l'artifact ed estrae lo Shortcut firmato.
    func watch(_ id: UUID, runs: RunCenter) {
        guard watchers[id] == nil else { return }
        watchers[id] = Task { [weak self] in
            defer { self?.watchers.removeValue(forKey: id) }
            while !Task.isCancelled {
                guard let self, let job = self.job(id), let model = self.cloudRun(for: job, runs: runs) else { return }
                switch model.phase {
                case .failed(let m):
                    self.fail(id, m)
                    return
                case .finished:
                    await self.collect(id, model: model, runs: runs)
                    return
                default:
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                }
            }
        }
    }

    /// Scarica di nuovo il risultato di una run terminata (es. dopo un errore di rete).
    func retryCollect(_ id: UUID, runs: RunCenter) {
        guard var j = job(id) else { return }
        j.failure = nil
        update(j)
        if let m = cloudRun(for: j, runs: runs) { runs.refreshCloud(m) }
        watch(id, runs: runs)
    }

    private func fail(_ id: UUID, _ message: String) {
        guard var j = job(id) else { return }
        j.failure = message
        update(j)
    }

    private func collect(_ id: UUID, model: CloudRunModel, runs: RunCenter) async {
        collecting.insert(id)
        defer { collecting.remove(id) }
        guard let job = job(id) else { return }
        guard let artifact = model.artifacts.first(where: { $0.name == Self.artifactName && !$0.expired }) else {
            let c = model.conclusion
            let log = model.jobs.flatMap(\.fullLog).map(\.text)
            if let line = log.first(where: { $0.contains("iCloud") }) {
                fail(id, "il Mac del runner non ha iCloud attivo (\(line.trimmingCharacters(in: .whitespaces))). shortcuts sign funziona solo su un Mac collegato a iCloud: usa un runner self-hosted.")
            } else {
                fail(id, c == .success
                     ? "la run è terminata senza produrre lo Shortcut firmato"
                     : "firma non riuscita (\(c?.label ?? "run terminata")): apri la run per leggere il log")
            }
            return
        }
        do {
            guard let engine = runs.engine(for: model) else { throw GitHubError(status: 401, message: "collega di nuovo il token GitHub") }
            let zip = try await engine.download(artifact)
            let dir = AppPaths.temp.appendingPathComponent("signed-\(id.uuidString)", isDirectory: true)
            try? FileManager.default.removeItem(at: dir)
            try await Task.detached { try ZipUtil.unzip(zip, to: dir) }.value
            defer { try? FileManager.default.removeItem(at: dir) }
            guard let file = ZipUtil.listFiles(in: dir).first(where: { $0.url.pathExtension.lowercased() == "shortcut" }) else {
                throw GitHubError(status: 0, message: "l'artifact non contiene un file .shortcut")
            }
            let dest = job.signedURL
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: file.url, to: dest)
            guard var j = self.job(id) else { return }
            j.signedAt = Date()
            j.failure = nil
            update(j)
        } catch {
            fail(id, "download dello Shortcut firmato non riuscito: \(error.localizedDescription)")
        }
    }
}
