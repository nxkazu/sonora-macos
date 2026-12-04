import Foundation
import ServiceManagement

@MainActor
final class LaunchAtLoginManager: ObservableObject {
    @Published var isEnabled: Bool = false
    @Published var statusMessage: String?

    init() {
        refresh()
    }

    func refresh() {
        let status = SMAppService.mainApp.status
        isEnabled = (status == .enabled)
        switch status {
        case .enabled:
            statusMessage = "Автозапуск активен"
        case .requiresApproval:
            statusMessage = "Требуется подтверждение в «Системные настройки -> Объекты входа»"
        case .notRegistered, .notFound:
            statusMessage = nil
        @unknown default:
            statusMessage = nil
        }
    }

    func setEnabled(_ enable: Bool) {
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refresh()
        } catch {
            statusMessage = "Доступно при запуске установленного SONORA.app: \(error.localizedDescription)"
            isEnabled = (SMAppService.mainApp.status == .enabled)
        }
    }
}
