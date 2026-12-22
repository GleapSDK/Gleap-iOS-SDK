//
//  GleapUIHelper+Internal.m
//  Gleap
//

#import "GleapUIHelper+Internal.h"

@implementation GleapUIHelper (Internal)

+ (nullable UIViewController *)topViewControllerForScene:(nullable UIWindowScene *)scene {
    if (scene == nil) {
        return nil;
    }
    UIWindow *sceneWindow = scene.keyWindow;
    if (sceneWindow == nil || sceneWindow.isHidden || sceneWindow.rootViewController == nil) {
        sceneWindow = nil;
        for (UIWindow *window in scene.windows) {
            if (!window.isHidden && window.rootViewController != nil) {
                sceneWindow = window;
                break;
            }
        }
    }
    UIViewController *root = sceneWindow.rootViewController;
    if (root == nil) {
        return nil;
    }
    return [self topViewControllerWith:(UIViewController *_Nonnull)root];
}

@end
