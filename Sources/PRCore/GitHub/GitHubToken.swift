import Foundation
import Security

extension GitHubClient {
    /// Verify a candidate before replacing a working credential.
    public static func connect(token: String) async throws -> String {
        let login = try await GitHubClient { try await GitHubToken.request($0, token: token) }.login()
        try Task.checkCancellation()
        let data = Data(try GitHubToken.checked(token).utf8)
        let query = GitHubToken.query
        let value = [kSecValueData: data] as CFDictionary
        var status = SecItemUpdate(query as CFDictionary, value)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData] = data
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw GitHubFailure("Couldn’t save the token in Keychain.") }
        return login
    }

    public static func deleteToken() async throws {
        let status = SecItemDelete(GitHubToken.query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw GitHubFailure("Couldn’t remove the token from Keychain.")
        }
    }
}

enum GitHubToken {
    // Reuse connections across pages without sharing credentials, cookies or cached PR content.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }()

    static var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "pr-visualizer.github.com",
         kSecAttrAccount: "fine-grained-token"]
    }

    static func read() throws -> String {
        var query = query
        query[kSecReturnData] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let token = String(data: data, encoding: .utf8) else {
            throw GitHubFailure("Couldn’t read the token from Keychain. Reconnect GitHub.")
        }
        return token
    }

    static func checked(_ input: String) throws -> String {
        let token = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.wholeMatch(of: /github_pat_[A-Za-z0-9_-]+/) != nil else {
            throw GitHubFailure("Enter a fine-grained GitHub token starting with github_pat_.")
        }
        return token
    }

    static func request(_ path: String, token: String, put: [String: String]? = nil) async throws -> Data {
        guard let url = URL(string: "https://api.github.com/\(path)") else {
            throw GitHubFailure("Invalid GitHub request.")
        }
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.setValue("Bearer \(try checked(token))", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("PR-Visualizer", forHTTPHeaderField: "User-Agent")
        if let put {
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(put)
        }
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        case 202 where put != nil: return data
        case 409, 422: throw GitHubFailure.changed
        case 405: throw GitHubFailure("GitHub blocked the merge. Check required reviews, checks and squash settings.")
        case _ where put != nil: throw GitHubFailure.writeFailed
        case 401: throw GitHubFailure("GitHub rejected the token. Check its value and expiration.")
        case 403, 404:
            throw GitHubFailure("Check the repository name, token access, Pull requests read permission and rate limit.")
        case 429: throw GitHubFailure("GitHub’s rate limit was reached. Try again later.")
        default: throw GitHubFailure("Couldn’t load data from GitHub. Try refreshing.")
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}
