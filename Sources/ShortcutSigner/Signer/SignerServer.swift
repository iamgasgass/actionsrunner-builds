import Foundation
import SwiftUI

/// Server di firma su Render (cartella server/ del repository): firma su Linux con shortcut-sign,
/// usando la chiave del tuo Apple ID configurata sul server. Niente Mac né GitHub.
enum SignerServer {
    static let urlKey = "signer.server.url"
    static let tokenAccount = "signer-server-token"

    static var baseURL: URL? {
        guard var s = UserDefaults.standard.string(forKey: urlKey)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !s.isEmpty else { return nil }
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let u = URL(string: s), u.scheme?.lowercased() == "https", u.host != nil else { return nil }
        return u
    }

    static var token: String? { Keychain.get(tokenAccount) }
    static var isConfigured: Bool { baseURL != nil && !(token ?? "").isEmpty }

    struct Health: Decodable {
        let ok: Bool
        let version: String?
        let signingReady: Bool
        let signingError: String?
        let tokenConfigured: Bool?
        let tool: String?
    }

    struct ServerError: Decodable { let error: String; let detail: String? }

    /// Errore mostrato all'utente (non un errore di GitHub).
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { "Server di firma: \(message)" }
    }

    struct SignResult {
        let data: Data
        let verified: Bool
    }

    /// Render free si addormenta: il primo avvio può richiedere circa un minuto.
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 120
        c.timeoutIntervalForResource = 180
        c.waitsForConnectivity = true
        return URLSession(configuration: c)
    }()

    private static func message(_ data: Data, status: Int) -> String {
        if let e = try? JSONDecoder().decode(ServerError.self, from: data) {
            return e.detail.map { "\(e.error) (\($0.suffix(300)))" } ?? e.error
        }
        switch status {
        case 401: return "token errato"
        case 404: return "indirizzo del server errato (404)"
        case 502, 503, 504: return "il server si sta avviando o non risponde (\(status)): riprova tra poco"
        default: return "errore del server (HTTP \(status))"
        }
    }

    static func health(base: URL) async throws -> Health {
        let (data, resp) = try await session.data(from: base.appendingPathComponent("health"))
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure(message: message(data, status: status)) }
        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        return try dec.decode(Health.self, from: data)
    }

    static func sign(file: URL, name: String) async throws -> SignResult {
        guard let base = baseURL, let token, !token.isEmpty else {
            throw Failure(message: "configuralo in Impostazioni → Server di firma")
        }
        var comps = URLComponents(url: base.appendingPathComponent("sign"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "name", value: name)]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.setValue("ShortcutSigner-iOS", forHTTPHeaderField: "User-Agent")
        let body = try Data(contentsOf: file)
        let (data, resp) = try await session.upload(for: req, from: body)
        let http = resp as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        guard status == 200 else { throw Failure(message: message(data, status: status)) }
        guard data.prefix(4) == Data("AEA1".utf8) else {
            throw Failure(message: "la risposta non è uno Shortcut firmato")
        }
        let verified = http?.value(forHTTPHeaderField: "X-Signature-Verified") == "true"
        return SignResult(data: data, verified: verified)
    }
}

// MARK: - Impostazioni

struct SignerServerSettingsView: View {
    @State private var url = UserDefaults.standard.string(forKey: SignerServer.urlKey) ?? ""
    @State private var token = SignerServer.token ?? ""
    @State private var testing = false
    @State private var result: String?
    @State private var error: String?

    var body: some View {
        GlassScreen(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                GlassSectionHeading(title: "Server di firma",
                                    subtitle: "Il tuo server su Render firma gli Shortcut senza Mac.",
                                    symbol: "server.rack")
                GlassFieldLabel("Indirizzo")
                GlassTextFieldSurface {
                    TextField("https://shortcut-signer.onrender.com", text: $url)
                        .font(.system(.subheadline, design: .monospaced))
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                GlassFieldLabel("Token (SIGN_API_TOKEN)")
                GlassTextFieldSurface {
                    SecureField("token", text: $token)
                        .font(.system(.subheadline, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Text("Il token resta nel portachiavi del dispositivo e viene inviato solo a questo server (HTTPS).")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { Task { await test() } } label: {
                    HStack(spacing: 9) {
                        if testing { ProgressView().tint(Color.glassInk) } else { Image(systemName: "checkmark.shield") }
                        Text(testing ? "Connessione… (fino a 1 minuto se dorme)" : "Salva e prova")
                    }
                }
                .buttonStyle(LiquidGlassButtonStyle(prominent: true))
                .disabled(testing || url.trimmingCharacters(in: .whitespaces).isEmpty)
                if let result { GlassStatusPill(title: result, symbol: "checkmark.seal.fill") }
                if let error { GlassErrorText(message: error) }
            }
            .glassSection()

            VStack(alignment: .leading, spacing: 10) {
                GlassSectionHeading(title: "Come si configura", subtitle: nil, symbol: "list.number")
                Text("""
                1. Render → New → Blueprint → questo repository (file render.yaml, piano free).
                2. Nelle variabili del servizio imposta SIGNING_KEY_B64 (la chiave del tuo Apple ID) e SIGNING_AUTH_B64 oppure SIGNING_TEMPLATE_B64 (uno Shortcut firmato da te). Istruzioni in server/README.md.
                3. Copia qui l'indirizzo del servizio e il valore di SIGN_API_TOKEN.
                """)
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .glassSection()
        }
        .navigationTitle("Server di firma")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func test() async {
        error = nil
        result = nil
        UserDefaults.standard.set(url.trimmingCharacters(in: .whitespacesAndNewlines), forKey: SignerServer.urlKey)
        Keychain.set(token.trimmingCharacters(in: .whitespacesAndNewlines), for: SignerServer.tokenAccount)
        guard let base = SignerServer.baseURL else {
            error = "indirizzo non valido: serve https://…"
            return
        }
        testing = true
        defer { testing = false }
        do {
            let h = try await SignerServer.health(base: base)
            if !h.signingReady {
                error = "Server raggiungibile, ma la firma non è configurata: \(h.signingError ?? "controlla le variabili")"
            } else if h.tokenConfigured == false {
                error = "Server raggiungibile, ma SIGN_API_TOKEN non è impostato sul server"
            } else {
                result = "Pronto · \(h.tool ?? "shortcut-sign") · v\(h.version ?? "?")"
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
