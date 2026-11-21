import Foundation

/// OAuth-учётка Claude Code, которую CLI хранит в Keychain ("Claude Code-credentials").
struct OAuthCredentials {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var scopes: [String]
    var subscriptionType: String?

    var isExpired: Bool { expiresAt.timeIntervalSinceNow < 60 }
}

enum CredentialsError: LocalizedError {
    case notFound
    case malformed
    case refreshFailed(String)
    case keychainWrite(String)

    var errorDescription: String? {
        switch self {
        case .notFound: return tr("Not signed in to Claude Code. Run `claude` → /login.", "Нет входа в Claude Code. Выполните `claude` → /login.")
        case .malformed: return tr("Could not parse Claude Code credentials.", "Не удалось разобрать учётные данные Claude Code.")
        case .refreshFailed(let m): return tr("Could not refresh the token: \(m). Run /login in Claude Code.", "Не удалось обновить токен: \(m). Выполните /login в Claude Code.")
        case .keychainWrite(let m): return tr("Could not save the token to Keychain: \(m)", "Не удалось сохранить токен в Keychain: \(m)")
        }
    }
}

/// Работа с Keychain через /usr/bin/security — так же, как это делает сам Claude Code,
/// поэтому доступ к записи не требует отдельного разрешения и не ломает CLI.
enum CredentialStore {
    static let service = "Claude Code-credentials"
    static let clientID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
    static let tokenURL = URL(string: "https://platform.claude.com/v1/oauth/token")!

    // MARK: Keychain

    @discardableResult
    private static func security(_ args: [String], stdin: String? = nil) throws -> (status: Int32, out: String, err: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        let inPipe = stdin != nil ? Pipe() : nil
        if let inPipe { p.standardInput = inPipe }
        try p.run()
        if let stdin, let inPipe {
            inPipe.fileHandleForWriting.write(Data(stdin.utf8))
            try? inPipe.fileHandleForWriting.close()
        }
        let o = out.fileHandleForReading.readDataToEndOfFile()
        let e = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: o, as: UTF8.self), String(decoding: e, as: UTF8.self))
    }

    private static func account() -> String {
        if let r = try? security(["find-generic-password", "-s", service]), r.status == 0,
           let line = r.out.split(separator: "\n").first(where: { $0.contains("\"acct\"") }),
           let start = line.range(of: "=\""), line.hasSuffix("\"") {
            return String(line[start.upperBound..<line.index(before: line.endIndex)])
        }
        return NSUserName()
    }

    private static func readRoot() throws -> [String: Any] {
        let r = try security(["find-generic-password", "-s", service, "-w"])
        guard r.status == 0 else { throw CredentialsError.notFound }
        let raw = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = raw.data(using: .utf8),
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CredentialsError.malformed
        }
        return root
    }

    static func load() throws -> OAuthCredentials {
        let root = try readRoot()
        guard let o = root["claudeAiOauth"] as? [String: Any],
              let access = o["accessToken"] as? String,
              let refresh = o["refreshToken"] as? String else { throw CredentialsError.notFound }
        let expMs = (o["expiresAt"] as? NSNumber)?.doubleValue ?? 0
        return OAuthCredentials(
            accessToken: access,
            refreshToken: refresh,
            expiresAt: Date(timeIntervalSince1970: expMs / 1000),
            scopes: o["scopes"] as? [String] ?? ["user:inference", "user:profile"],
            subscriptionType: o["subscriptionType"] as? String
        )
    }

    /// Сохраняет новые токены, не трогая остальные поля (mcpOAuth и т.д.).
    private static func save(access: String, refresh: String, expiresAt: Date) throws {
        var root = try readRoot()
        var o = root["claudeAiOauth"] as? [String: Any] ?? [:]
        o["accessToken"] = access
        o["refreshToken"] = refresh
        o["expiresAt"] = Int64(expiresAt.timeIntervalSince1970 * 1000)
        root["claudeAiOauth"] = o
        let json = try JSONSerialization.data(withJSONObject: root)
        let hex = json.map { String(format: "%02x", $0) }.joined()
        let acct = account()
        let quoted = acct.replacingOccurrences(of: "\"", with: "\\\"")
        let cmd = "add-generic-password -U -a \"\(quoted)\" -s \"\(service)\" -X \"\(hex)\"\n"
        // Как в Claude Code: короткая запись — через `security -i` (секрет не виден в argv),
        // длинная — через argv, т.к. интерактивный режим молча обрезает строки ~4 КБ.
        let r = cmd.utf8.count <= 4000
            ? try security(["-i"], stdin: cmd)
            : try security(["add-generic-password", "-U", "-a", acct, "-s", service, "-X", hex])
        guard r.status == 0 else {
            throw CredentialsError.keychainWrite(r.err.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        // Проверка чтением: значение в Keychain должно совпасть с тем, что мы записали.
        let back = try security(["find-generic-password", "-s", service, "-w"])
        let backData = Data(back.out.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        guard back.status == 0, backData == json else {
            throw CredentialsError.keychainWrite(tr("read-back check did not match", "проверка после записи не совпала"))
        }
    }

    // MARK: Refresh

    private struct TokenResponse: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Double
    }

    /// Возвращает действующие учётные данные, при необходимости обновляя токен.
    static func valid(forceRefresh: Bool = false) async throws -> OAuthCredentials {
        var creds = try load()
        if !forceRefresh && !creds.isExpired { return creds }

        var req = URLRequest(url: tokenURL, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "grant_type": "refresh_token",
            "refresh_token": creds.refreshToken,
            "client_id": clientID,
            "scope": creds.scopes.joined(separator: " "),
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            // Возможно, Claude Code параллельно уже обновил токен — перечитаем.
            if let again = try? load(), again.refreshToken != creds.refreshToken, !again.isExpired { return again }
            throw CredentialsError.refreshFailed("HTTP \(code)")
        }
        let t = try JSONDecoder().decode(TokenResponse.self, from: data)
        creds.accessToken = t.access_token
        creds.refreshToken = t.refresh_token ?? creds.refreshToken
        creds.expiresAt = Date().addingTimeInterval(t.expires_in)
        try save(access: creds.accessToken, refresh: creds.refreshToken, expiresAt: creds.expiresAt)
        return creds
    }
}
