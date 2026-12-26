// One generic password, written, read back and deleted.
import Foundation
import Security

let base: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "basalt-probe-swift",
    kSecAttrAccount as String: "probe",
]
SecItemDelete(base as CFDictionary)
let add = SecItemAdd(base.merging([kSecValueData as String: Data("round-trip".utf8)]) { $1 } as CFDictionary, nil)
var out: CFTypeRef?
let read = SecItemCopyMatching(base.merging([kSecReturnData as String: true]) { $1 } as CFDictionary, &out)
let value = (out as? Data).map { String(decoding: $0, as: UTF8.self) } ?? ""
let gone = SecItemDelete(base as CFDictionary)
Probe.say("SecItemAdd \(add), SecItemCopyMatching \(read) -> \"\(value)\", SecItemDelete \(gone)")
Probe.finish(value == "round-trip" ? 0 : 1)
