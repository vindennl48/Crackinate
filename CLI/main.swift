import Foundation

let args = Array(CommandLine.arguments.dropFirst())

guard let command = args.first else {
    printUsage()
    exit(1)
}
let argument = args.dropFirst().first

switch command {
case "--help", "help", "-h":
    printUsage()

case "activate":
    perform(notificationActivate, expecting: Expectation(screen: true, lid: true, timer: false))

case "deactivate":
    perform(notificationDeactivate, expecting: Expectation(screen: false, lid: false))

case "screen":
    switch argument {
    case "on":  perform(notificationScreenOn, expecting: Expectation(screen: true))
    case "off": perform(notificationScreenOff, expecting: Expectation(screen: false))
    default:    fail("Usage: crackinate screen on|off")
    }

case "lid":
    switch argument {
    case "on":  perform(notificationLidOn, expecting: Expectation(lid: true))
    case "off": perform(notificationLidOff, expecting: Expectation(lid: false))
    default:    fail("Usage: crackinate lid on|off")
    }

case "status":
    guard let status = getStatus() else { fail("Could not reach Crackinate. Is it running?") }
    print(status.text)

case "timer":
    guard let argument, let seconds = parseDuration(argument) else {
        fail("Usage: crackinate timer 5m|15m|30m|1h|2h|forever")
    }
    perform(
        notificationTimer,
        userInfo: ["duration": seconds],
        expecting: Expectation(screen: true, lid: true, timer: seconds > 0)
    )

default:
    fail("Unknown command: \(command). Run 'crackinate --help' for usage.")
}
