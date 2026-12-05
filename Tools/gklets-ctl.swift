// Controls the running Gklets app: swift Tools/gklets-ctl.swift edit|reload|peek|new|settings
import Foundation
let cmd = CommandLine.arguments.dropFirst().first ?? "edit"
let names = ["edit": "at.local.gklets.toggleEdit", "reload": "at.local.gklets.reload", "peek": "at.local.gklets.peek", "new": "at.local.gklets.new", "settings": "at.local.gklets.settings"]
guard let name = names[cmd] else { print("usage: gklets-ctl edit|reload|peek|new|settings"); exit(1) }
DistributedNotificationCenter.default().postNotificationName(.init(name), object: nil, userInfo: nil, deliverImmediately: true)
