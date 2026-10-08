#import <Foundation/Foundation.h>
#import "AthLocalization.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 2) return 2;
        NSString *language = [NSString stringWithUTF8String:argv[1]];
        NSDictionary *networks = @{@"en": @"Networks", @"pt-BR": @"Redes", @"es": @"Redes"};
        if (![AthL(@"Redes") isEqualToString:networks[language]]) return 3;
        NSString *ssid = @"Rede oculta %n %@ café \"测试\"";
        NSString *title = [NSString stringWithFormat:AthL(@"Esquecer %@?"), ssid];
        if (![title containsString:ssid]) return 4;
        NSString *status = [NSString stringWithFormat:AthL(@"Kext interrompida: %s."), "runtime-irq-mask"];
        if (![status containsString:@"runtime-irq-mask"]) return 5;
        if (![language isEqualToString:@"pt-BR"] && [status hasPrefix:@"Kext interrompida:"]) return 6;
        NSString *radio = [NSString stringWithFormat:AthL(@"Canal %ld · %ld MHz · %ld fluxo(s)"), 112L, 80L, 2L];
        if (![radio containsString:@"112"] || ![radio containsString:@"80"]) return 7;
        NSLog(@"PASS: native Objective-C localization for %@", language);
    }
    return 0;
}
