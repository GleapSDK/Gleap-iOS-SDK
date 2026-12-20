//
//  GleapUploadManager.m
//  
//
//  Created by Lukas Boehler on 27.05.22.
//

#import "GleapUploadManager.h"
#import "GleapSessionHelper.h"
#import "GleapCore.h"
#import "GleapAPIClient.h"

@implementation GleapUploadManager

/*
 Upload file
 */
+ (void)uploadFile: (NSData *)fileData andFileName: (NSString*)filename andContentType: (NSString*)contentType andCompletion: (void (^)(bool success, NSString *fileUrl))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        // A missing name or type is written as "(null)", as the multipart format string always did.
        NSArray *files = fileData != nil ? @[@{ @"data": fileData, @"name": filename ?: @"(null)", @"type": contentType ?: @"(null)" }] : @[];
        NSMutableURLRequest *request = [GleapAPIClient uploadRequestWithPath: @"/uploads/sdk" files: files];
        [GleapAPIClient sendUploadRequest: request completion:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
            if (error != NULL || data == nil || ![GleapAPIClient isSuccessResponse: response]) {
                return completion(false, nil);
            }
            
            // The answer has to name the uploaded file.
            id responseDict = [NSJSONSerialization JSONObjectWithData: (NSData * _Nonnull)data options: 0 error: nil];
            id fileUrl = [responseDict isKindOfClass: [NSDictionary class]] ? [responseDict objectForKey: @"fileUrl"] : nil;
            if (![fileUrl isKindOfClass: [NSString class]] || [fileUrl length] == 0) {
                return completion(false, nil);
            }
            return completion(true, fileUrl);
        }];
    });
}

/*
 Upload image
 */
+ (void)uploadImage: (UIImage *)image andCompletion: (void (^)(bool success, NSString *fileUrl))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *imageData = UIImageJPEGRepresentation(image, 0.8);
        NSString *contentType = @"image/jpeg";
        [self uploadFile: imageData andFileName: @"screenshot.jpeg" andContentType: contentType andCompletion: completion];
    });
}

/*
 Upload SDK steps
 */
+ (void)uploadStepImages: (NSArray *)steps andCompletion: (void (^)(bool success, NSArray *fileUrls))completion {
    // Prepare images for upload.
    NSMutableArray * files = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < steps.count; i++) {
        NSDictionary *currentStep = [steps objectAtIndex: i];
        // The replay keeps its frames already encoded (see GleapReplayHelper); a plain image is encoded here.
        NSData *imageData = [currentStep objectForKey: @"imageData"];
        if (![imageData isKindOfClass: [NSData class]]) {
            imageData = [self replayFrameDataForImage: [currentStep objectForKey: @"image"]];
        }
        NSString *filename = [NSString stringWithFormat: @"step_%lu", (unsigned long)i];
        
        if (imageData != nil) {
            [files addObject: @{
                @"name": filename,
                @"data": imageData,
                @"type": @"image/jpeg",
            }];
        }
    }
    
    [self uploadFiles: files forEndpoint: @"sdksteps" andCompletion:^(bool success, NSArray *fileUrls) {
        if (success) {
            NSMutableArray *replayArray = [[NSMutableArray alloc] init];
            
            for (NSUInteger i = 0; i < fileUrls.count && i < steps.count; i++) {
                NSMutableDictionary *currentStep = [[steps objectAtIndex: i] mutableCopy];
                NSString *currentImageUrl = [fileUrls objectAtIndex: i];
                [currentStep setObject: currentImageUrl forKey: @"url"];
                [currentStep removeObjectForKey: @"image"];
                [currentStep removeObjectForKey: @"imageData"];
                [replayArray addObject: currentStep];
            }
            
            return completion(true, replayArray);
        } else {
            return completion(false, nil);
        }
    }];
}

+ (NSData *)replayFrameDataForImage: (UIImage *)image {
    if (![image isKindOfClass: [UIImage class]]) {
        return nil;
    }
    // Resize screenshot to half its size in points, one pixel per point.
    CGSize size = CGSizeMake(image.size.width * 0.5, image.size.height * 0.5);
    if (!isfinite(size.width) || !isfinite(size.height) || size.width <= 0 || size.height <= 0) {
        return nil;
    }
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1.0;
    format.opaque = NO;
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize: size format: format];
    UIImage *destImage = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull rendererContext) {
        [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
    }];

    return UIImageJPEGRepresentation(destImage, 0.9);
}

/*
 Upload files
 */
+ (void)uploadFiles: (NSArray *)files forEndpoint:(NSString *)endpoint andCompletion: (void (^)(bool success, NSArray *fileUrls))completion {
    NSArray *filesSnapshot = [files copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableURLRequest *request = [GleapAPIClient uploadRequestWithPath: [NSString stringWithFormat: @"/uploads/%@", endpoint] files: filesSnapshot];
        [GleapAPIClient sendUploadRequest: request completion:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
            if (error != NULL || data == nil || ![GleapAPIClient isSuccessResponse: response]) {
                return completion(false, nil);
            }
            
            // The answer has to name every uploaded file, in the order they were sent: callers
            // match the URLs to their files by position.
            id responseDict = [NSJSONSerialization JSONObjectWithData: (NSData * _Nonnull)data options: 0 error: nil];
            id fileUrls = [responseDict isKindOfClass: [NSDictionary class]] ? [responseDict objectForKey: @"fileUrls"] : nil;
            if (![GleapUploadManager isFileUrlList: fileUrls forFiles: filesSnapshot]) {
                return completion(false, nil);
            }
            return completion(true, fileUrls);
        }];
    });
}

+ (BOOL)isFileUrlList:(id)fileUrls forFiles:(NSArray *)files {
    if (![fileUrls isKindOfClass: [NSArray class]] || [fileUrls count] != files.count) {
        return NO;
    }
    for (id fileUrl in fileUrls) {
        if (![fileUrl isKindOfClass: [NSString class]]) {
            return NO;
        }
    }
    return YES;
}

@end
