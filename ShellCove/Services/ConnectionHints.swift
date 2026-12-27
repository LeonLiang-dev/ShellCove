import Foundation

/// 把 ssh 的常见英文错误翻译成可操作的中文提示（PRD FR-05）。
enum ConnectionHints {
    static func message(for output: String, authMode: AuthMode) -> String? {
        let text = output.lowercased()

        if text.contains("permission denied") {
            switch authMode {
            case .keyAgent:
                return "认证被拒绝。请确认 ssh-agent 已加载对应密钥，或填写正确的私钥路径。"
            case .password:
                return "认证被拒绝。请检查已保存的密码。"
            }
        }

        // 只匹配 ssh/私钥相关的文件缺失，避免把用户命令的报错当成连接问题。
        if text.contains("no such identity")
            || (text.contains("no such file or directory")
                && (text.contains("identity file") || text.contains("load key") || text.contains("ssh:"))) {
            return "私钥文件不存在或不可读，请检查私钥路径。"
        }

        if text.contains("host key verification failed") {
            return "主机指纹校验失败。请核对指纹后手动更新 known_hosts。"
        }

        if text.contains("could not resolve hostname") {
            return "无法解析主机名，请检查主机地址或 DNS。"
        }

        if text.contains("connection refused") {
            return "目标端口未开放或被拒绝，请检查端口与服务状态。"
        }

        if text.contains("connection timed out") || text.contains("operation timed out") {
            return "连接超时，请检查网络、防火墙或端口。"
        }

        return nil
    }

    /// 判断一段输出是否只是 ssh 自身的连接噪声（此时还不能认为会话已建立）。
    /// 警告信息可能与远端提示符混在同一段输出里，只有除警告外没有任何内容时才算噪声。
    static func isConnectNoise(_ output: String, authMode: AuthMode) -> Bool {
        if message(for: output, authMode: authMode) != nil { return true }
        guard output.lowercased().contains("warning:") else { return false }
        // 用 isNewline 分行：Swift 里 "\r\n" 是一个字素，不能用 "\n" 直接切分。
        let remaining = output
            .split(whereSeparator: \.isNewline)
            .filter { !$0.lowercased().contains("warning:") }
            .joined()
        return remaining.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
