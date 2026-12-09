#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
// Main-thread-only owner of IOUserClient and the WPA2 supplicant.
@interface AthDriver : NSObject
@property(nonatomic, copy) NSString *status;
@property(nonatomic, copy) NSString *password;
@property(nonatomic, copy) NSString *diagnostics;
@property(nonatomic, copy) NSArray<NSDictionary<NSString *,id> *> *networks;
@property(nonatomic) NSInteger selectedIndex;
@property(nonatomic) BOOL canConnect;
@property(nonatomic) BOOL canDisconnect;
@property(nonatomic) BOOL canCancel;
@property(nonatomic) BOOL editingEnabled;
@property(nonatomic) BOOL linkUp;
@property(nonatomic) BOOL available;
@property(nonatomic) BOOL extensionsAvailable;
@property(nonatomic) BOOL scanning;
@property(nonatomic) BOOL scanSucceeded;
@property(nonatomic) NSUInteger scanCompletionSerial;
@property(nonatomic) BOOL autoRecover;
@property(nonatomic) BOOL powerSaving;
@property(nonatomic) BOOL radioOptionsAvailable;
@property(nonatomic) BOOL stationDFSAvailable;
@property(nonatomic) BOOL hiddenSSIDAvailable;
@property(nonatomic, copy) NSString *hiddenSSID;
@property(nonatomic, copy) NSString *interfaceName;
@property(nonatomic, copy) NSString *connectedSSID;
@property(nonatomic, copy) NSString *connectedBSSID;
@property(nonatomic, copy) NSString *driverVersion;
@property(nonatomic) NSInteger channel;
@property(nonatomic) NSInteger signalDbm;
@property(nonatomic) NSInteger channelWidth;
@property(nonatomic) NSInteger spatialStreams;
@property(nonatomic, copy) NSString *connectionPHY;
@property(nonatomic, readonly) BOOL sessionActive;
@property(nonatomic, readonly) BOOL sessionFailed;
- (void)start;
- (BOOL)refresh;
- (void)connect;
- (void)disconnect;
- (BOOL)disconnectForRoaming;
- (void)cancel;
- (void)recover;
- (void)suspend;
- (void)resume;
- (void)shutdown;
@end
NS_ASSUME_NONNULL_END
