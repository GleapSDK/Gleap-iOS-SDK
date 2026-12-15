//
//  GleapWindowSizeProbe.m
//  Gleap
//

#import "GleapWindowSizeProbe.h"

@interface GleapWindowSizeProbe ()

@property (nonatomic, assign) CGSize lastSize;
@property (nonatomic, assign) BOOL hasSize;

@end

@implementation GleapWindowSizeProbe

+ (instancetype)probeFillingView:(UIView *)view {
    GleapWindowSizeProbe *probe = [[GleapWindowSizeProbe alloc] initWithFrame:view.bounds];
    probe.backgroundColor = [UIColor clearColor];
    probe.userInteractionEnabled = NO;
    probe.translatesAutoresizingMaskIntoConstraints = NO;
    [view insertSubview:probe atIndex:0];
    [NSLayoutConstraint activateConstraints:@[
        [probe.topAnchor constraintEqualToAnchor:view.topAnchor],
        [probe.bottomAnchor constraintEqualToAnchor:view.bottomAnchor],
        [probe.leadingAnchor constraintEqualToAnchor:view.leadingAnchor],
        [probe.trailingAnchor constraintEqualToAnchor:view.trailingAnchor],
    ]];
    return probe;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    if (!self.hasSize) {
        self.hasSize = YES;
        self.lastSize = size;
        return;
    }
    if (CGSizeEqualToSize(size, self.lastSize)) {
        return;
    }
    self.lastSize = size;
    void (^onSizeChange)(void) = self.onSizeChange;
    if (onSizeChange != nil) {
        // After this layout pass: the callback changes the view tree.
        dispatch_async(dispatch_get_main_queue(), onSizeChange);
    }
}

@end
