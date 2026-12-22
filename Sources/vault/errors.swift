import Foundation

enum vault_error: Error, LocalizedError {
    case bad_password
    case bad_vault(String)
    case bad_data(String)
    case store(String)
    case name(String)

    var errorDescription: String? {
        switch self {
        case .bad_password: return "wrong password"
        case .bad_vault(let text): return "vault: " + text
        case .bad_data(let text): return "data: " + text
        case .store(let text): return "storage: " + text
        case .name(let text): return "name: " + text
        }
    }
}
