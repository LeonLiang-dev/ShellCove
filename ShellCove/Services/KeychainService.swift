import Foundation
import Security

/// 密码凭据的唯一存放位置：系统 Keychain。
/// 服务器数据库里只记录认证方式，不保存任何密码。
enum KeychainService {
    static let serviceName = "dev.leon.shellcove.password"
    private static let service = serviceName

    /// security CLI 写入失败时抛出。
    struct SecurityCLIError: LocalizedError {
        let stderr: String
        let terminationStatus: Int32

        var errorDescription: String? {
            let trimmed = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty
                ? "security 写入钥匙串失败（退出码 \(terminationStatus)）"
                : trimmed
        }
    }

    /// 保存或更新密码。account 使用服务器 UUID，避免与名称重名冲突。
    ///
    /// 通过 /usr/bin/security CLI 写入，并把 askpass 脚本用到的 security 工具
    /// 与 App 自身一起加入 ACL 信任列表：SecItemAdd 创建的条目只信任 App，
    /// askpass 里的 security 命令每次读取都会弹钥匙串授权窗口。
    static func save(_ password: String, account: String) throws {
        delete(account: account)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = [
            "add-generic-password",
            "-s", serviceName,
            "-a", account,
            "-T", "/usr/bin/security",
            "-T", Bundle.main.bundleURL.path,
            "-w", password
        ]

        let stderrPipe = Pipe()
        process.standardError = stderrPipe
        process.standardOutput = Pipe()

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let stderr = String(
                data: stderrPipe.fileHandleForReading.readDataToEndOfFile(),
                encoding: .utf8
            ) ?? ""
            throw SecurityCLIError(stderr: stderr, terminationStatus: process.terminationStatus)
        }
    }

    static func password(account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        return value
    }

    static func hasPassword(account: String) -> Bool {
        password(account: account) != nil
    }

    @discardableResult
    static func delete(account: String) -> Bool {
        SecItemDelete(baseQuery(account: account) as CFDictionary) == errSecSuccess
    }

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
