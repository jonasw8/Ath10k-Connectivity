import Foundation
import Carbon

@main enum LaunchPolicyTests {
    static func event(_ origin: OSType? = nil, id: AEEventID = kAEOpenApplication,
                      eventClass: AEEventClass = kCoreEventClass) -> NSAppleEventDescriptor {
        let value = NSAppleEventDescriptor(eventClass: eventClass, eventID: id, targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let origin { value.setParam(NSAppleEventDescriptor(enumCode: origin), forKeyword: keyAEPropData) }
        return value
    }
    static func main() {
        let manual = event(), login = event(keyAELaunchedAsLogInItem), service = event(keyAELaunchedAsServiceItem)
        precondition(!AppLaunchPolicy.startsInBackground(arguments: ["app"], event: nil))
        precondition(!AppLaunchPolicy.startsInBackground(arguments: ["app"], event: manual))
        precondition(!AppLaunchPolicy.startsInBackground(arguments: ["app", "-psn_0_123"], event: manual))
        precondition(AppLaunchPolicy.startsInBackground(arguments: ["app"], event: login))
        precondition(AppLaunchPolicy.startsInBackground(arguments: ["app"], event: service))
        precondition(AppLaunchPolicy.startsInBackground(arguments: ["app", "--background"], event: nil))
        precondition(AppLaunchPolicy.startsInBackground(arguments: ["app", "--agent"], event: nil))
        // Only an actual launch/reopen event's origin authorizes suppression.
        precondition(!AppLaunchPolicy.isAutomaticEvent(event(keyAELaunchedAsLogInItem, id: kAEOpenDocuments)))
        precondition(!AppLaunchPolicy.isAutomaticEvent(event(keyAELaunchedAsLogInItem, eventClass: 0)))
        precondition(!AppLaunchPolicy.isAutomaticEvent(event(0)))
        precondition(!AppLaunchPolicy.isAutomaticEvent(nil))
        // Reopen deliberately does not consult persistent process arguments.
        precondition(!AppLaunchPolicy.isAutomaticEvent(event(id: kAEReopenApplication)))
        precondition(AppLaunchPolicy.isAutomaticEvent(event(keyAELaunchedAsLogInItem, id: kAEReopenApplication)))
        print("Launch policy passed: manual/Finder, login/service, background/agent and explicit reopen; real Apple Event descriptors, no GUI lifecycle test.")
    }
}
