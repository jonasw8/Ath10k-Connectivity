import Foundation
import Carbon

enum AppLaunchPolicy {
    // Launch Services supplies the launch origin in the open Apple event.
    // Do not infer a login from process age, parent PID or the saved preference:
    // those would also suppress an explicit Finder launch after quitting.
    static func isAutomaticEvent(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == kCoreEventClass,
              event.eventID == kAEOpenApplication || event.eventID == kAEReopenApplication,
              let origin = event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue else { return false }
        return origin == keyAELaunchedAsLogInItem || origin == keyAELaunchedAsServiceItem
    }

    static func startsInBackground(arguments: [String], event: NSAppleEventDescriptor?) -> Bool {
        arguments.contains("--background") || arguments.contains("--agent") || isAutomaticEvent(event)
    }
}
