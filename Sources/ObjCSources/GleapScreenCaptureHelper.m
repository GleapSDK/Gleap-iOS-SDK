#import "GleapScreenCaptureHelper.h"
#import "GleapWindowChecker.h"
#import "GleapCore.h"
#import "GleapCaptureRenderer.h"
#include <math.h>

static double const kGleapMaxScreenshotBytes = 100.0 * 1024.0 * 1024.0;

@implementation GleapScreenCaptureHelper

/*
 Captures the current screen as UIImage with comprehensive crash prevention.
 */
+ (UIImage *)captureScreen {
    return [self captureScreenWithRetryCount:3];
}

+ (UIImage *)captureScreenWithRetryCount:(NSInteger)retryCount {
    @try {
        // Ensure we're on the main thread
        if (![NSThread isMainThread]) {
            __block UIImage *capturedImage = nil;
            dispatch_sync(dispatch_get_main_queue(), ^{
                capturedImage = [self captureScreenWithRetryCount:retryCount];
            });
            return capturedImage;
        }
        
        // Check application state
        UIApplicationState appState = [UIApplication sharedApplication].applicationState;
        if (appState != UIApplicationStateActive) {
            NSLog(@"Gleap: Application is not active, skipping screenshot");
            return nil;
        }
        
        // Get key window with additional validation
        UIWindow *keyWindow = [self getValidKeyWindow];
        if (!keyWindow) {
            NSLog(@"Gleap: No valid key window found");
            return nil;
        }
        
        // Validate window bounds
        CGSize screenSize = keyWindow.bounds.size;
        if (CGSizeEqualToSize(screenSize, CGSizeZero) || 
            screenSize.width <= 0 || screenSize.height <= 0 ||
            screenSize.width > 10000 || screenSize.height > 10000) {
            NSLog(@"Gleap: Invalid screen size: %@", NSStringFromCGSize(screenSize));
            return nil;
        }
        
        // Compute a scale that stays within the memory budget (smoothly downscaling on 4K/5K displays).
        CGFloat captureScale = [self captureScaleForWindow:keyWindow size:screenSize];

        // Try primary capture method
        UIImage *capturedImage = [self performPrimaryCaptureForWindow:keyWindow withSize:screenSize scale:captureScale];
        
        // If primary method fails and we have retries left, try alternative methods
        if (!capturedImage && retryCount > 0) {
            NSLog(@"Gleap: Primary capture failed, trying alternative method (retries left: %ld)", (long)retryCount);
            
            // Try alternative capture method
            capturedImage = [self performAlternativeCaptureForWindow:keyWindow withSize:screenSize scale:captureScale];
            
            // If still failing, retry with reduced count
            if (!capturedImage) {
                return [self captureScreenWithRetryCount:retryCount - 1];
            }
        }
        
        // Validate the captured image
        if (capturedImage && [self isValidImage:capturedImage]) {
            return capturedImage;
        }
        
        NSLog(@"Gleap: Screenshot validation failed");
        return nil;
        
    } @catch (NSException *exception) {
        NSLog(@"Gleap: Exception in captureScreen: %@\n%@", exception.reason, exception.callStackSymbols);
        
        // If we have retries left, try again.
        if (retryCount > 0) {
            return [self captureScreenWithRetryCount:retryCount - 1];
        }
        
        return nil;
    }
}

+ (UIWindow *)getValidKeyWindow {
    UIWindow *keyWindow = [GleapWindowChecker getKeyWindow];

    if (keyWindow && keyWindow.rootViewController && !keyWindow.isHidden) {
        return keyWindow;
    }

    return nil;
}

+ (CGFloat)captureScaleForWindow:(UIWindow *)window size:(CGSize)size {
    CGFloat baseScale = window.traitCollection.displayScale;
    if (baseScale <= 0.0) {
        baseScale = window.windowScene.screen.scale;
    }
    if (baseScale <= 0.0) {
        baseScale = 1.0;
    }
    double pixelArea = (double)size.width * (double)size.height;
    if (pixelArea <= 0.0) {
        return baseScale;
    }
    double bytesAtBaseScale = pixelArea * (double)baseScale * (double)baseScale * 4.0;
    if (bytesAtBaseScale <= kGleapMaxScreenshotBytes) {
        return baseScale;
    }
    double maxScale = sqrt(kGleapMaxScreenshotBytes / (pixelArea * 4.0));
    return (CGFloat)MAX(0.1, MIN((double)baseScale, maxScale));
}

+ (UIImage *)performPrimaryCaptureForWindow:(UIWindow *)keyWindow withSize:(CGSize)screenSize scale:(CGFloat)scale {
    @try {
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
        format.scale = scale;
        format.opaque = NO; // Allow transparency
        
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:screenSize format:format];
        
        UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull rendererContext) {
            [GleapCaptureRenderer drawMaskedWindow:keyWindow context:rendererContext.CGContext with:^{
                @try {
                    if (Gleap.sharedInstance.applicationType == FLUTTER) {
                        [self drawFlutterViewsInWindow:keyWindow withContext:rendererContext];
                    } else {
                        [self drawStandardViewInWindow:keyWindow withContext:rendererContext];
                    }
                } @catch (NSException *innerException) {
                    NSLog(@"Gleap: Exception during view drawing: %@", innerException.reason);
                    // Fill with a solid color as fallback
                    [[UIColor lightGrayColor] setFill];
                    UIRectFill(CGRectMake(0, 0, screenSize.width, screenSize.height));
                }
            }];
        }];
        
        return img;
    } @catch (NSException *exception) {
        NSLog(@"Gleap: Exception in primary capture: %@", exception.reason);
        return nil;
    }
}

+ (UIImage *)performAlternativeCaptureForWindow:(UIWindow *)keyWindow withSize:(CGSize)screenSize scale:(CGFloat)scale {
    @try {
        // Alternative method: render the window's layer instead of the view hierarchy.
        // An empty size gets no image, as the old bitmap context gave none.
        if (!isfinite(screenSize.width) || !isfinite(screenSize.height) || screenSize.width <= 0 || screenSize.height <= 0) {
            return nil;
        }
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.scale = scale;
        format.opaque = NO;
        format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:screenSize format:format];

        UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull rendererContext) {
            CGContextRef context = rendererContext.CGContext;
            [GleapCaptureRenderer drawMaskedWindow:keyWindow context:context with:^{
                @try {
                    [keyWindow.layer renderInContext:context];
                } @catch (NSException *exception) {
                    NSLog(@"Gleap: Exception in alternative capture: %@", exception.reason);
                    // Fill with placeholder
                    CGContextSetFillColorWithColor(context, [UIColor lightGrayColor].CGColor);
                    CGContextFillRect(context, CGRectMake(0, 0, screenSize.width, screenSize.height));
                }
            }];
        }];

        return image;
    } @catch (NSException *exception) {
        NSLog(@"Gleap: Exception in alternative capture method: %@", exception.reason);
        return nil;
    }
}

+ (void)drawFlutterViewsInWindow:(UIWindow *)keyWindow withContext:(UIGraphicsImageRendererContext *)rendererContext {
    NSArray *views = keyWindow.subviews;
    for (UIView *view in views) {
        @try {
            // Additional validation for each view
            if ([self isViewSafeToRender:view] && 
                CGRectIntersectsRect(keyWindow.bounds, view.frame)) {
                
                // Each view at its real place in the window: drawn at its bounds origin, every view smaller
                // than the window ended up in the top left corner.
                CGRect drawRect = [view convertRect:view.bounds toView:keyWindow];
                if (!CGRectIsEmpty(drawRect) && !CGRectIsInfinite(drawRect)) {
                    [view drawViewHierarchyInRect:drawRect afterScreenUpdates:NO];
                }
            }
        } @catch (NSException *viewException) {
            NSLog(@"Gleap: Exception drawing Flutter view: %@", viewException.reason);
            // Continue with next view
        }
    }
}

+ (void)drawStandardViewInWindow:(UIWindow *)keyWindow withContext:(UIGraphicsImageRendererContext *)rendererContext {
    @try {
        BOOL success = [keyWindow drawViewHierarchyInRect:keyWindow.bounds afterScreenUpdates:NO];
        if (!success) {
            NSLog(@"Gleap: drawViewHierarchyInRect failed, trying layer rendering");
            // Fallback to layer rendering
            [keyWindow.layer renderInContext:rendererContext.CGContext];
        }
    } @catch (NSException *exception) {
        NSLog(@"Gleap: Exception in standard view drawing: %@", exception.reason);
        // Fallback to layer rendering
        @try {
            [keyWindow.layer renderInContext:rendererContext.CGContext];
        } @catch (NSException *layerException) {
            NSLog(@"Gleap: Layer rendering also failed: %@", layerException.reason);
        }
    }
}

+ (BOOL)isViewSafeToRender:(UIView *)view {
    if (!view || view.isHidden || view.alpha <= 0.0) {
        return NO;
    }
    
    // Check for valid frame
    CGRect frame = view.frame;
    if (CGRectIsEmpty(frame) || CGRectIsInfinite(frame) || CGRectIsNull(frame)) {
        return NO;
    }
    
    // Check for reasonable size limits
    if (frame.size.width > 10000 || frame.size.height > 10000) {
        return NO;
    }
    
    return YES;
}

+ (BOOL)isValidImage:(UIImage *)image {
    if (!image) {
        return NO;
    }
    
    CGSize size = image.size;
    if (CGSizeEqualToSize(size, CGSizeZero) || 
        size.width <= 0 || size.height <= 0) {
        return NO;
    }
    
    // Check if image has valid CGImage
    if (!image.CGImage) {
        return NO;
    }
    
    return YES;
}

@end
