import Foundation
import Security

enum Vault {
  private static var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Bundle.main.bundleIdentifier ?? "DuoRemote",
      kSecAttrAccount as String: "paired-macs-v1",
    ]
  }

  static func load() throws -> [Ticket] {
    var request = query
    request[kSecReturnData as String] = true
    var value: CFTypeRef?
    let result = SecItemCopyMatching(request as CFDictionary, &value)
    if result == errSecItemNotFound { return [] }
    guard result == errSecSuccess, let data = value as? Data else { throw RemoteError.storage }
    let items = try JSONDecoder().decode([Ticket].self, from: data)
    guard items.allSatisfy(\.isValid) else { throw RemoteError.invalid }
    return items
  }

  static func store(_ tickets: [Ticket]) throws {
    guard tickets.allSatisfy(\.isValid) else { throw RemoteError.invalid }
    if tickets.isEmpty {
      let status = SecItemDelete(query as CFDictionary)
      guard status == errSecSuccess || status == errSecItemNotFound else {
        throw RemoteError.storage
      }
      return
    }
    var fields: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(tickets)]
    #if os(iOS)
      fields[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    #endif
    var status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
    if status == errSecItemNotFound {
      status = SecItemAdd(query.merging(fields) { _, new in new } as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw RemoteError.storage }
  }
}
