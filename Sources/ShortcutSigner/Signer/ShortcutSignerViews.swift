import SwiftUI
import UniformTypeIdentifiers

// MARK: - Elenco

struct ShortcutsSignView: View {
    @Environment(ShortcutSignCenter.self) private var signer
    @State private var showImporter = false
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            GlassList {
                GlassHeroCard(eyebrow: "SHORTCUT SIGNER", title: "Firma i tuoi\nShortcut.",
                              subtitle: "shortcuts sign sul tuo Mac-runner, dal tuo iPhone")
                    .glassListRow()

                if let e = signer.importError {
                    GlassErrorText(message: e).glassListRow()
                }

                if signer.jobs.isEmpty {
                    GlassEmptyState(symbol: "square.2.layers.3d",
                                    title: "Nessuno Shortcut",
                                    message: "Importa un file .shortcut non firmato (o uno zip che lo contiene). Puoi anche aprirlo da Mail, Messaggi o File con «Apri in Shortcut Signer».")
                        .glassListRow()
                } else {
                    GlassListHeader(title: "Shortcut", count: signer.jobs.count, symbol: "square.2.layers.3d.fill")
                        .glassListRow(top: 12)
                }

                ForEach(signer.jobs) { j in
                    ShortcutJobRow(job: j)
                        .overlay { NavigationLink(value: j.id) { EmptyView() }.opacity(0) }
                        .glassListRow()
                }
                .onDelete { idx in
                    for i in idx { signer.delete(signer.jobs[i]) }
                }

                Button { showImporter = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.down")
                        Text("Importa Shortcut")
                    }
                }
                .buttonStyle(LiquidGlassButtonStyle(prominent: true))
                .glassListRow(top: 12)
            }
            .navigationTitle("Firma")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: UUID.self) { id in ShortcutJobView(jobId: id) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showImporter = true } label: {
                        Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                    }
                    .accessibilityLabel("Importa Shortcut")
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.appleShortcut, .zip, .data],
                          allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                Task {
                    var last: UUID?
                    for u in urls { last = await signer.importItem(at: u).first?.id ?? last }
                    if urls.count == 1, let last { path = [last] }
                }
            }
            .onChange(of: signer.lastImported) { _, id in
                // Shortcut arrivato come allegato ("Apri in…"): si apre subito
                if let id, path.last != id { path = [id] }
            }
        }
    }
}

struct ShortcutJobRow: View {
    let job: ShortcutSignJob
    @Environment(ShortcutSignCenter.self) private var signer
    @Environment(RunCenter.self) private var runs

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                if signer.serverSigning.contains(job.id) {
                    ProgressView().tint(Color.glassInk)
                } else if let m = signer.cloudRun(for: job, runs: runs), !job.isSigned, job.failure == nil {
                    StatusIcon(status: m.status, conclusion: m.conclusion, size: 22)
                } else {
                    Image(systemName: job.isSigned ? "checkmark.seal.fill" : (job.failure != nil ? "xmark.octagon.fill" : "square.2.layers.3d"))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(job.isSigned ? Color.green : (job.failure != nil ? Color.red : Color.glassInk))
                }
            }
            .frame(width: 48, height: 48)
            .background { Circle().fill(Color.glassLine.opacity(0.075)) }
            .overlay { Circle().strokeBorder(Color.glassLine.opacity(0.16), lineWidth: 0.8) }

            VStack(alignment: .leading, spacing: 5) {
                Text(job.name)
                    .font(.system(.headline, design: .rounded, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text([statusText, Format.bytes(job.sizeBytes), Format.relative.localizedString(for: job.importedAt, relativeTo: Date())]
                    .joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            GlassChevron()
        }
        .glassRow()
    }

    private var statusText: String {
        if job.isSigned { return "Firmato" }
        if job.failure != nil { return "Errore" }
        if signer.serverSigning.contains(job.id) { return "Firma sul server…" }
        if let m = signer.cloudRun(for: job, runs: runs) { return m.phase == .finished ? "Download…" : m.phase.label }
        return "Da firmare"
    }
}

// MARK: - Dettaglio e firma

struct ShortcutJobView: View {
    let jobId: UUID
    @Environment(ShortcutSignCenter.self) private var signer
    @Environment(RunCenter.self) private var runs
    @State private var repo = ""
    @State private var branch = ShortcutSignCenter.defaultBranch
    @State private var mode: ShortcutSignMode = .anyone
    @State private var runner = ShortcutSignCenter.defaultRunnerLabels
    @State private var method: ShortcutSignMethod = .server
    @State private var serverReady = SignerServer.isConfigured
    @State private var api = GitHubAPI.stored
    @State private var error: String?
    @State private var inputSigned = false

    var body: some View {
        GlassScreen(spacing: 16) {
            if let job = signer.job(jobId) {
                header(job)

                if signer.serverSigning.contains(job.id) {
                    serverProgressSection
                } else if job.isSigned {
                    resultSection(job)
                } else if let m = signer.cloudRun(for: job, runs: runs), job.failure == nil {
                    progressSection(job, model: m)
                }

                if let f = job.failure {
                    VStack(alignment: .leading, spacing: 12) {
                        GlassErrorText(message: f)
                        if let m = signer.cloudRun(for: job, runs: runs) {
                            NavigationLink { CloudRunView(model: m) } label: {
                                Label("Apri la run (log)", systemImage: "doc.text.magnifyingglass")
                            }
                            .buttonStyle(LiquidGlassButtonStyle())
                            if m.phase == .finished {
                                Button { signer.retryCollect(jobId, runs: runs) } label: {
                                    Label("Riprova il download", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(LiquidGlassButtonStyle())
                            }
                        }
                    }
                }

                if !isRunning(job) {
                    configSection(job)
                }

                if let error { GlassErrorText(message: error) }
            } else {
                GlassEmptyState(symbol: "questionmark.square.dashed", title: "Shortcut non trovato", message: "È stato eliminato.")
            }
        }
        .navigationTitle(signer.job(jobId)?.name ?? "Shortcut")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            api = GitHubAPI.stored
            guard let job = signer.job(jobId) else { return }
            repo = job.repo ?? signer.defaultRepo
            branch = job.branch ?? ShortcutSignCenter.defaultBranch
            mode = job.mode
            runner = job.runnerLabels ?? signer.defaultRunner
            method = job.method ?? signer.defaultMethod
            serverReady = SignerServer.isConfigured
            inputSigned = ShortcutSignCenter.looksSigned(job.inputURL)
            if job.cloudRunId != nil, !job.isSigned, job.failure == nil { signer.watch(jobId, runs: runs) }
        }
    }

    private func isRunning(_ job: ShortcutSignJob) -> Bool {
        if signer.serverSigning.contains(job.id) { return true }
        guard !job.isSigned, job.failure == nil, let m = signer.cloudRun(for: job, runs: runs) else { return false }
        if case .failed = m.phase { return false }
        return true
    }

    // MARK: Sezioni

    private func header(_ job: ShortcutSignJob) -> some View {
        HStack(alignment: .top, spacing: 14) {
            GlassIconBadge(symbol: "square.2.layers.3d.fill", size: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text(job.name)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(Format.bytes(job.sizeBytes)) · importato \(Format.relative.localizedString(for: job.importedAt, relativeTo: Date()))")
                    .font(.caption).foregroundStyle(.secondary)
                if inputSigned {
                    Label("Questo file sembra già firmato", systemImage: "checkmark.seal")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 26)
    }

    private func progressSection(_ job: ShortcutSignJob, model: CloudRunModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassSectionHeading(title: "Firma in corso", subtitle: "\(model.repo) · \(model.branch)", symbol: "signature")
            HStack(spacing: 12) {
                ProgressView().tint(Color.glassInk)
                Text(signer.collecting.contains(job.id) ? "Download dello Shortcut firmato…"
                     : (model.phase == .finished ? "Run terminata, recupero del risultato…" : model.phase.label))
                    .font(.subheadline.weight(.semibold))
            }
            if let p = model.uploadProgress {
                ProgressView(value: p).tint(Color.glassInk)
            }
            if let last = model.setupLog.last, model.runId == nil {
                Text(last).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
            if let t = model.transientError {
                Text(t).font(.caption).foregroundStyle(.orange)
            }
            if model.run?.status == "queued", let started = GHDate.parse(model.run?.createdAt),
               Date().timeIntervalSince(started) > 60 {
                Label("La run è in coda: nessun runner con le etichette \(job.runnerLabels ?? ShortcutSignCenter.defaultRunnerLabels) è online. Accendi il Mac-runner (./run.sh) o controlla le etichette.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            NavigationLink { CloudRunView(model: model) } label: {
                Label("Segui la run su GitHub", systemImage: "play.circle")
            }
            .buttonStyle(LiquidGlassButtonStyle())
            Text("Con il Mac-runner acceso serve meno di un minuto. Puoi chiudere questa schermata: la firma continua e lo Shortcut firmato compare qui.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassSection()
    }

    private var serverProgressSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            GlassSectionHeading(title: "Firma in corso", subtitle: SignerServer.baseURL?.host, symbol: "server.rack")
            HStack(spacing: 12) {
                ProgressView().tint(Color.glassInk)
                Text("Firma sul server…").font(.subheadline.weight(.semibold))
            }
            Text("Se il server Render dormiva, il primo avvio richiede fino a un minuto.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassSection()
    }

    private func resultSection(_ job: ShortcutSignJob) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassSectionHeading(title: "Firmato",
                                subtitle: job.method == .server
                                    ? "\(job.signedURL.lastPathComponent) · server (identità del tuo Apple ID)"
                                    : "\(job.signedURL.lastPathComponent) · modalità \(job.mode.label.lowercased())",
                                symbol: "checkmark.seal.fill")
            if job.method == .server, job.verified == false {
                Label("Il server non ha potuto verificare la firma: controlla chiave e auth data configurati.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !ShortcutSignCenter.looksSigned(job.signedURL) {
                Label("Il file non ha l'intestazione di un archivio firmato (AEA1): potrebbe non importarsi.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ShareLink(item: job.signedURL) {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.up")
                    Text("Apri in Comandi / Condividi")
                }
            }
            .buttonStyle(LiquidGlassButtonStyle(prominent: true))
            Text("Nel foglio di condivisione scegli «Comandi» per aggiungerlo, oppure «Salva in File», Mail o AirDrop per inviarlo come allegato. Dopo averlo provato puoi condividerlo con «Copia link iCloud».")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let m = signer.cloudRun(for: job, runs: runs) {
                NavigationLink { CloudRunView(model: m) } label: {
                    Label("Run di firma", systemImage: "doc.text.magnifyingglass")
                }
                .buttonStyle(LiquidGlassButtonStyle())
            }
        }
        .glassSection()
    }

    private func configSection(_ job: ShortcutSignJob) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            GlassSectionHeading(title: job.isSigned ? "Firma di nuovo" : "Firma",
                                subtitle: method == .server
                                    ? "Il tuo server su Render firma con shortcut-sign: non serve un Mac."
                                    : "Il tuo Mac-runner (con iCloud attivo) esegue shortcuts sign e restituisce il file firmato.",
                                symbol: "signature")
            Picker("Metodo", selection: $method) {
                ForEach(ShortcutSignMethod.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            if method == .server {
                serverConfig
            } else {
                runnerConfig
            }
        }
        .glassSection()
    }

    @ViewBuilder private var serverConfig: some View {
        if serverReady, let host = SignerServer.baseURL?.host {
            GlassDetailRow(title: "Server", value: host, symbol: "server.rack")
            Text("Firma come contatto (come --mode people-who-know-me) con l'identità del tuo Apple ID configurata sul server.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { Task { error = nil; await signer.signOnServer(jobId) } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "signature")
                    Text("Firma sul server")
                }
            }
            .buttonStyle(LiquidGlassButtonStyle(prominent: true))
            NavigationLink { SignerServerSettingsView() } label: {
                Label("Impostazioni del server", systemImage: "gearshape")
            }
            .buttonStyle(LiquidGlassButtonStyle())
        } else {
            Text("Configura l'indirizzo e il token del tuo server di firma su Render.")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink { SignerServerSettingsView() } label: {
                Label("Configura il server", systemImage: "server.rack")
            }
            .buttonStyle(LiquidGlassButtonStyle(prominent: true))
        }
    }

    @ViewBuilder private var runnerConfig: some View {
        if let api {
            GlassFieldLabel("Repository")
            NavigationLink {
                RepoPickerView(api: api, suggestedName: ShortcutSignCenter.defaultRepoName) { r in repo = r.fullName }
            } label: {
                HStack {
                    Text(repo.isEmpty ? "Scegli o crea…" : repo)
                        .font(.system(.subheadline, design: .monospaced, weight: .medium))
                        .foregroundStyle(repo.isEmpty ? Color.secondary : Color.primary)
                    Spacer()
                    GlassChevron()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlassCard(cornerRadius: 17, borderOpacity: 0.11, shadow: false)
            }
            .buttonStyle(.plain)

            GlassFieldLabel("Branch")
            GlassTextFieldSurface {
                TextField(ShortcutSignCenter.defaultBranch, text: $branch)
                    .font(.system(.subheadline, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Text("Usa un branch dedicato: a ogni firma il suo contenuto viene sostituito dallo Shortcut e dal workflow di firma. Consigliato un repository privato.")
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if ["main", "master"].contains(branch.trimmingCharacters(in: .whitespaces)) {
                Label("Attenzione: il branch \(branch) verrebbe sostituito dai file di firma.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GlassFieldLabel("Runner (etichette runs-on)")
            GlassTextFieldSurface {
                TextField(ShortcutSignCenter.defaultRunnerLabels, text: $runner)
                    .font(.system(.subheadline, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            if ShortcutSignCenter.usesHostedRunner(runner) {
                Label("I Mac ospitati da GitHub non hanno iCloud: shortcuts sign lì fallisce sempre (\"you must be signed into iCloud\"). Usa un runner self-hosted.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            NavigationLink { RunnerSetupView(repo: repo) } label: {
                Label("Come collegare il Mac come runner", systemImage: "desktopcomputer")
            }
            .buttonStyle(LiquidGlassButtonStyle())

            GlassFieldLabel("Chi può importarlo")
            Picker("Modalità", selection: $mode) {
                ForEach(ShortcutSignMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(mode.detail).font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button { start() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "signature")
                    Text("Firma")
                }
            }
            .buttonStyle(LiquidGlassButtonStyle(prominent: true))
            .disabled(repo.isEmpty || branch.trimmingCharacters(in: .whitespaces).isEmpty)
        } else {
            Text("Serve un token GitHub (scope repo e workflow) per caricare lo Shortcut e avviare la firma.")
                .font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink { GitHubAccountView() } label: {
                Label("Collega GitHub", systemImage: "key.fill")
            }
            .buttonStyle(LiquidGlassButtonStyle(prominent: true))
        }
    }

    private func start() {
        guard let api else { return }
        error = nil
        do {
            _ = try signer.sign(jobId, repo: repo, branch: branch.trimmingCharacters(in: .whitespaces),
                                mode: mode, runner: runner.trimmingCharacters(in: .whitespaces), runs: runs, api: api)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Guida al runner

/// `shortcuts sign` richiede iCloud: la firma gira su un Mac (tuo o di un amico, anche un Mac in cloud)
/// collegato a iCloud e registrato come runner self-hosted del repository.
struct RunnerSetupView: View {
    let repo: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        GlassScreen(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                GlassSectionHeading(title: "Perché serve un Mac-runner",
                                    subtitle: "shortcuts sign firma con l'identità iCloud del Mac.",
                                    symbol: "icloud.fill")
                Text("Apple firma gli Shortcut solo da un Mac collegato a iCloud. I Mac ospitati da GitHub non hanno un account iCloud, quindi lì la firma fallisce. Basta registrare una volta un Mac con iCloud come runner self-hosted: poi firmi dall'iPhone ogni volta che quel Mac è acceso.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassSection()

            VStack(alignment: .leading, spacing: 12) {
                GlassSectionHeading(title: "Configurazione (una volta)", subtitle: "Sul Mac, dal Terminale.", symbol: "list.number")
                step(1, "Sul Mac: Impostazioni di Sistema → accedi con l'Apple ID (iCloud attivo) e apri una volta l'app Comandi.")
                step(2, "Apri la pagina dei runner del repository (pulsante qui sotto) → New self-hosted runner → macOS.")
                step(3, "Esegui nel Terminale i comandi di download e ./config.sh mostrati da GitHub, lasciando le etichette predefinite (self-hosted, macOS).")
                step(4, "Avvia ./run.sh dalla sessione utente del Mac (non come servizio di sistema: serve l'utente collegato a iCloud). Il runner deve risultare «Idle».")
                step(5, "Nell'app lascia le etichette «self-hosted, macOS» e tocca Firma.")
                if !repo.isEmpty, let url = URL(string: "https://github.com/\(repo)/settings/actions/runners/new") {
                    Button { openURL(url) } label: {
                        Label("Apri la pagina dei runner di \(repo)", systemImage: "safari")
                    }
                    .buttonStyle(LiquidGlassButtonStyle(prominent: true))
                } else {
                    Text("Scegli prima il repository per aprire direttamente la sua pagina dei runner.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .glassSection()

            VStack(alignment: .leading, spacing: 10) {
                GlassSectionHeading(title: "Sicurezza", subtitle: nil, symbol: "lock.shield")
                Text("Usa un repository privato: un runner self-hosted esegue il codice dei workflow del repository. Il workflow generato dall'app esegue solo shortcuts sign sui file in shortcuts/.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassSection()
        }
        .navigationTitle("Mac-runner")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.glassLine.opacity(0.10)))
            Text(text).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
