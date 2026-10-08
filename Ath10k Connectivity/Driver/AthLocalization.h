#pragma once
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

// The GUI passes its effective language to launchd, so the headless engine
// produces status/diagnostic text in that same language. No protocol IDs or
// actual network names are passed through this lookup.
static inline NSString *AthL(NSString *key) {
    static NSBundle *stringsBundle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSBundle *root = [NSBundle mainBundle];
        NSArray<NSString *> *supported = @[@"en", @"pt-BR", @"es"];
        NSString *language = [NSProcessInfo processInfo].environment[@"ATH10K_APP_LANGUAGE"];
        if (![supported containsObject:language]) {
            language = @"en";
            for (NSString *candidate in root.preferredLocalizations) {
                if ([supported containsObject:candidate]) { language = candidate; break; }
            }
        }
        NSString *path = [root pathForResource:language ofType:@"lproj"];
        stringsBundle = path ? [NSBundle bundleWithPath:path] : root;
        if (!stringsBundle) stringsBundle = root;
    });
    return [stringsBundle localizedStringForKey:key value:nil table:@"Localizable"];
}
