#import "AthAgentSecurity.h"
#import <Security/Security.h>
#include <unistd.h>
BOOL AthAgentPeerTrusted(NSXPCConnection *connection) {
    if(connection.effectiveUserIdentifier!=geteuid() || connection.processIdentifier<=0)return NO;
    SecCodeRef own=nullptr,peer=nullptr;SecStaticCodeRef ownStatic=nullptr,peerStatic=nullptr;
    CFDictionaryRef ownInfo=nullptr,peerInfo=nullptr;
    BOOL trusted=NO;
    NSDictionary *attributes=@{(__bridge NSString *)kSecGuestAttributePid:@(connection.processIdentifier)};
    if(SecCodeCopySelf(kSecCSDefaultFlags,&own)==errSecSuccess &&
       SecCodeCopyGuestWithAttributes(nullptr,(__bridge CFDictionaryRef)attributes,kSecCSDefaultFlags,&peer)==errSecSuccess &&
       SecCodeCheckValidity(own,kSecCSDefaultFlags,nullptr)==errSecSuccess &&
       SecCodeCheckValidity(peer,kSecCSDefaultFlags,nullptr)==errSecSuccess &&
       SecCodeCopyStaticCode(own,kSecCSDefaultFlags,&ownStatic)==errSecSuccess &&
       SecCodeCopyStaticCode(peer,kSecCSDefaultFlags,&peerStatic)==errSecSuccess &&
       SecCodeCopySigningInformation(ownStatic,kSecCSSigningInformation,&ownInfo)==errSecSuccess &&
       SecCodeCopySigningInformation(peerStatic,kSecCSSigningInformation,&peerInfo)==errSecSuccess) {
        id left=((__bridge NSDictionary *)ownInfo)[(__bridge NSString *)kSecCodeInfoUnique];
        id right=((__bridge NSDictionary *)peerInfo)[(__bridge NSString *)kSecCodeInfoUnique];
        trusted=[left isKindOfClass:[NSData class]] && [right isKindOfClass:[NSData class]] && [left isEqual:right];
    }
    if(ownInfo)CFRelease(ownInfo);if(peerInfo)CFRelease(peerInfo);
    if(own)CFRelease(own);if(peer)CFRelease(peer);
    if(ownStatic)CFRelease(ownStatic);if(peerStatic)CFRelease(peerStatic);
    return trusted;
}
