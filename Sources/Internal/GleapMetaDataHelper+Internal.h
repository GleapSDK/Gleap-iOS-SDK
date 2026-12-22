//
//  GleapMetaDataHelper+Internal.h
//  Gleap
//

#import "GleapMetaDataHelper.h"

NS_ASSUME_NONNULL_BEGIN

@interface GleapMetaDataHelper (Internal)

/// Collects environment metadata, omitting disk-space queries when `includeDiskSpace` is NO
/// (e.g. silent crash reports and background remote captures, to align with privacy reason 7D9E.1).
- (NSDictionary *)getMetaDataIncludingDiskSpace:(BOOL)includeDiskSpace;

@end

NS_ASSUME_NONNULL_END
