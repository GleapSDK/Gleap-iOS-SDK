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

/// Updates the shared network path telemetry from a live NWPathMonitor callback.
+ (void)updateWithNetworkPath:(nw_path_t)path;

/// Updates the shared network path telemetry directly (used by unit tests).
+ (void)updateNetworkStatus:(nullable NSString *)status expensive:(BOOL)expensive constrained:(BOOL)constrained;

/// Collects lightweight RAM, CPU, thermal, network and UI context telemetry without
/// adding frameworks or required-reason APIs. Call on the main thread.
+ (NSDictionary<NSString *, id> *)collectTelemetryForWindow:(nullable UIWindow *)window;

@end

NS_ASSUME_NONNULL_END
