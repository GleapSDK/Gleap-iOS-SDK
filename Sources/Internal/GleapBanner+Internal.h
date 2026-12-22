//
//  GleapBanner+Internal.h
//  Gleap
//
//  Private state of the banner, shared with the overlay controller that shows it.
//

#import "GleapBanner.h"

NS_ASSUME_NONNULL_BEGIN

@interface GleapBanner ()

/// The banner's page has its data and the banner may be on screen (until it closes).
@property (nonatomic, assign) BOOL shown;

@end

NS_ASSUME_NONNULL_END
