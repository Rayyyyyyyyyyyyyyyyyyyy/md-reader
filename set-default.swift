import Foundation
import CoreServices

let uti = "net.daringfireball.markdown" as CFString
let id = "local.mdreader" as CFString
let status = LSSetDefaultRoleHandlerForContentType(uti, .all, id)
let now = LSCopyDefaultRoleHandlerForContentType(uti, .all)?.takeRetainedValue() as String?
print("set default: status \(status), .md now opens with \(now ?? "nil")")
assert(now == "local.mdreader", "default handler was not set")
