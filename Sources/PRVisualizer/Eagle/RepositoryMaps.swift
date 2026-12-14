import Foundation
import PRCore

/// Store only the bounded names, icons and order derived locally from a repository tree.
struct RepositoryMaps {
    let defaults: UserDefaults

    private func key(_ account: String, _ repository: String) -> String {
        "eagle.map.v1.\(account.lowercased())/\(repository.lowercased())"
    }

    func read(_ repository: String, account: String) -> RepositoryMap? {
        guard let data = defaults.data(forKey: key(account, repository)), data.count < 16_384,
              let map = try? JSONDecoder().decode(RepositoryMap.self, from: data),
              map.isValid, map.origin == .repository || map.origin == .partialTree else { return nil }
        return map
    }

    func save(_ map: RepositoryMap, for repository: String, account: String) {
        guard map.isValid, map.origin == .repository || map.origin == .partialTree,
              let data = try? JSONEncoder().encode(map) else { return }
        defaults.set(data, forKey: key(account, repository))
    }

    func remove(_ repository: String, account: String) {
        defaults.removeObject(forKey: key(account, repository))
    }
}
