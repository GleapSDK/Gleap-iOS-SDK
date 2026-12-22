//
//  GleapSystemTelemetry.h
//  Gleap
//

#import <Foundation/Foundation.h>
#import <Network/Network.h>
#import <UIKit/UIKit.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

GLEAP_INTERNAL
@interface GleapSystemTelemetry : NSObject

/// Remembers the current network path (from the socket helper's path monitor) for the next report.
+ (void)updateWithNetworkPath:(nw_path_t)path;

/// RAM, CPU, thermal state, network, orientation, color scheme, time zone and app state for the
/// environment data. Takes well under a millisecond; call on the main thread.
+ (NSDictionary<NSString *, id> *)collectTelemetryForWindow:(nullable UIWindow *)window;

@end

NS_ASSUME_NONNULL_END
