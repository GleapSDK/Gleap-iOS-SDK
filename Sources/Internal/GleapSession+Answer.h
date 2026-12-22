//
//  GleapSession+Answer.h
//  Gleap
//
//  Builds a session from the server's session answer (session start, identify, contact update,
//  the widget's session handover). A field of another type (null, a number for a string) is
//  left out, so the app never reads a value it cannot use.
//

#import "GleapSession.h"

NS_ASSUME_NONNULL_BEGIN

@interface GleapSession (Answer)

/// The session in `answer`; nil when its gleapId or gleapHash is not a string.
+ (nullable GleapSession *)sessionFromAnswer:(NSDictionary *)answer;

@end

NS_ASSUME_NONNULL_END
