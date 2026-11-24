// Controls the running Nurdlets app: swift Tools/nurdlets-ctl.swift edit|reload|peek|new
import Foundation
let cmd = CommandLine.arguments.dropFirst().first ?? "edit"
let names = ["edit": "at.local.nurdlets.toggleEdit", "reload": "at.local.nurdlets.reload", "peek": "at.local.nurdlets.peek", "new": "at.local.nurdlets.new"]
guard let name = names[cmd] else { print("usage: nurdlets-ctl edit|reload|peek|new"); exit(1) }
DistributedNotificationCenter.default().postNotificationName(.init(name), object: nil, userInfo: nil, deliverImmediately: true)
