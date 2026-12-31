import Combine
import ServiceManagement

enum LoginStatus: Equatable {
    case off, on, approval, unavailable

    var registered: Bool { self == .on || self == .approval }

    init(_ status: SMAppService.Status) {
        switch status {
        case .notRegistered: self = .off
        case .enabled: self = .on
        case .requiresApproval: self = .approval
        case .notFound: self = .unavailable
        @unknown default: self = .unavailable
        }
    }
}

/// Read the authoritative status from macOS after every request. Register only
/// in response to an explicit settings action, never at launch or on refresh.
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var status: LoginStatus
    @Published private(set) var failed = false

    private let read: () -> LoginStatus
    private let change: (Bool) throws -> Void

    init(read: @escaping () -> LoginStatus = { LoginStatus(SMAppService.mainApp.status) },
         change: @escaping (Bool) throws -> Void = { enabled in
             if enabled { try SMAppService.mainApp.register() }
             else { try SMAppService.mainApp.unregister() }
         }) {
        self.read = read
        self.change = change
        status = read()
    }

    func refresh() {
        let next = read()
        if status != next { failed = false }
        status = next
    }

    func setEnabled(_ enabled: Bool) {
        refresh()
        failed = false
        guard status != .unavailable, status.registered != enabled else { return }
        do {
            try change(enabled)
            refresh()
            failed = status.registered != enabled || status == .unavailable
        } catch {
            refresh()
            failed = true
        }
    }

    func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
