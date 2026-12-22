//
//  UIWindow+GleapTouchRecognizer.m
//  Gleap
//
//  Created by Lukas Boehler on 15.01.21.
//

#import "UIWindow+GleapTouchRecognizer.h"
#import "GleapTouchHelper.h"
#import "GleapReplayHelper.h"
#include <math.h>

// UIWindow has no touch methods of its own, so these category methods add them; calling super
// hands the touches on to UIResponder, which passes them along the responder chain.
@implementation UIWindow (GleapTouchRecognizer)

- (void)gleap_recordTouchFrom:(NSSet<UITouch *> *)touches type:(NSString *)type {
    if (![GleapReplayHelper sharedInstance].running) {
        return;
    }
    UITouch *touch = touches.allObjects.firstObject;
    CGSize boundsSize = self.bounds.size;
    if (touch == nil || boundsSize.width <= 0.0 || boundsSize.height <= 0.0) {
        return;
    }
    CGPoint point = [touch locationInView: self];
    float x = (float)(point.x / boundsSize.width);
    float y = (float)(point.y / boundsSize.height);
    if (!isfinite(x) || !isfinite(y)) {
        return;
    }
    [GleapTouchHelper addX: x andY: y andType: type];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self gleap_recordTouchFrom: touches type: @"TU"];
    [super touchesEnded: touches withEvent: event];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self gleap_recordTouchFrom: touches type: @"TD"];
    [super touchesBegan: touches withEvent: event];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self gleap_recordTouchFrom: touches type: @"TM"];
    [super touchesMoved: touches withEvent: event];
}

@end
