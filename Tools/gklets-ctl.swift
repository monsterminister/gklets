// Controls the running Gklets app: swift Tools/gklets-ctl.swift edit|reload|peek|new
import Foundation
let cmd = CommandLine.arguments.dropFirst().first ?? "edit"
let names = ["edit": "at.local.gklets.toggleEdit", "reload": "at.local.gklets.reload", "peek": "at.local.gklets.peek", "new": "at.local.gklets.new"]
guard let name = names[cmd] else { print("usage: gklets-ctl edit|reload|peek|new"); exit(1) }
DistributedNotificationCenter.default().postNotificationName(.init(name), object: nil, userInfo: nil, deliverImmediately: true)
