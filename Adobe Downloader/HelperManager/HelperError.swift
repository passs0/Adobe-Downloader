import Foundation

enum HelperError: LocalizedError, Codable {
    case connectionFailed
    case connectionTimeout
    case proxyCreationFailed
    case notInstalled
    case notAuthorized
    case invalidPath(String)
    case securityValidationFailed
    case operationFailed(String)
    case processExecutionFailed(exitCode: Int32, output: String)
    case installationFailed(String)
    case unsupportedOperation
    case cancelled

    var errorDescription: String? {
        switch self {
        case .connectionFailed:
            return "Unable to connect to Helper service"
        case .connectionTimeout:
            return "Connection to Helper service timed out"
        case .proxyCreationFailed:
            return "Unable to create Helper proxy object"
        case .notInstalled:
            return "Helper service is not installed"
        case .notAuthorized:
            return "Helper service is not authorized"
        case .invalidPath(let path):
            return "Invalid path: \(path)"
        case .securityValidationFailed:
            return "Security validation failed"
        case .operationFailed(let reason):
            return "Operation failed: \(reason)"
        case .processExecutionFailed(let exitCode, let output):
            return "Process execution failed (exit code: \(exitCode)): \(output)"
        case .installationFailed(let reason):
            return "Installation failed: \(reason)"
        case .unsupportedOperation:
            return "Unsupported operation"
        case .cancelled:
            return "Operation cancelled"
        }
    }
}
