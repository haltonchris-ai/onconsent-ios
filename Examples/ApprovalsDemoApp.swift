// A complete, minimal approvals screen. In Xcode: File > New > Project > iOS App (SwiftUI), add the OnConsent package,
// replace the generated App file with this one, and add NSFaceIDUsageDescription to Info.plist.
// Replace fetchToken() with a call to YOUR server, which calls POST /issuer/v1/customers (or .../token) with your issuer key.
import SwiftUI
import OnConsent

@main
struct ApprovalsDemoApp: App {
    var body: some Scene { WindowGroup { ApprovalsView() } }
}

func fetchToken() async throws -> String {
    // Sandbox shortcut for trying the SDK only. NEVER ship an issuer key in an app.
    throw NSError(domain: "demo", code: 0, userInfo: [NSLocalizedDescriptionKey: "Return the customer token from your server here."])
}

@MainActor final class Model: ObservableObject {
    let oc = OnConsent(tokenProvider: fetchToken)
    @Published var waiting: [Approval] = []
    @Published var message = ""
    @Published var connection: AgentConnection?

    func load() async {
        do { _ = try await oc.registerDevice(name: UIDevice.current.name); waiting = try await oc.pendingApprovals(); message = "" }
        catch { message = error.localizedDescription }
    }
    func approve(_ a: Approval) async {
        do { _ = try await oc.approve(a, prompt: "Approve \(a.tool)"); await load() } catch { message = error.localizedDescription }
    }
    func deny(_ a: Approval) async { do { _ = try await oc.deny(a); await load() } catch { message = error.localizedDescription } }
    func connect() async { do { connection = try await oc.connectAgent(name: "My assistant") } catch { message = error.localizedDescription } }
}

struct ApprovalsView: View {
    @StateObject private var m = Model()
    var body: some View {
        NavigationView {
            List {
                if !m.message.isEmpty { Text(m.message).foregroundColor(.red) }
                Section("Waiting for you") {
                    if m.waiting.isEmpty { Text("Nothing waiting.") }
                    ForEach(m.waiting) { a in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(a.tool).font(.headline)
                            if let amt = a.amount { Text("$" + amt) }
                            HStack {
                                Button("Approve") { Task { await m.approve(a) } }.buttonStyle(.borderedProminent)
                                Button("Deny", role: .destructive) { Task { await m.deny(a) } }.buttonStyle(.bordered)
                            }
                        }
                    }
                }
                Section("AI assistant") {
                    Button("Connect my AI assistant") { Task { await m.connect() } }
                    if let c = m.connection {
                        Text("Add this address to your assistant's connectors. It is shown once.").font(.footnote)
                        Text(c.urlWithToken).font(.footnote.monospaced()).textSelection(.enabled)
                        Button("Copy") { UIPasteboard.general.string = c.urlWithToken }
                        if let img = c.qrImage() { Image(uiImage: img).interpolation(.none) }
                    }
                }
                Section { Button("Pause all agents", role: .destructive) { Task { try? await m.oc.pauseAllAgents() } } }
            }
            .navigationTitle("Approvals")
            .task { await m.load() }
            .refreshable { await m.load() }
        }
    }
}
