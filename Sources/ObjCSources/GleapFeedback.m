//
//  GleapFeedback.m
//  
//
//  Created by Lukas Boehler on 25.05.22.
//

#import "GleapFeedback.h"
#import "GleapConsoleLogHelper.h"
#import "GleapCustomDataHelper.h"
#import "GleapMetaDataHelper.h"
#import "GleapMetaDataHelper+Internal.h"
#import "GleapAttachmentHelper.h"
#import "GleapUploadManager.h"
#import "GleapEventLogHelper.h"
#import "GleapReplayHelper.h"
#import "GleapHttpTrafficRecorder.h"
#import "GleapCore.h"
#import "GleapSessionHelper.h"
#import "GleapExternalDataHelper.h"
#import "GleapTagHelper.h"
#import "GleapAPIClient.h"

// How long a report waits for the unified log before it is sent without it.
static NSTimeInterval const kGleapReportConsoleLogDeadline = 1.0;

@implementation GleapFeedback

- (id)init {
    self = [super init];
    if (self) {
        self.excludeData = [[NSDictionary alloc] init];
        self.data = [[NSMutableDictionary alloc] initWithDictionary: @{
            @"type": @"BUG"
        }];
    }
    return self;
}

/**
 Appends data to the bug report.
 */
- (void)appendData:(NSDictionary *)data {
    [self.data addEntriesFromDictionary: data];
}

/*
 Sends a bugreport to our backend.
 */
- (void)send: (void (^)(bool success, NSDictionary *data))completion {
    [self optionallyUploadReplaySteps:^(bool success) {
        [self optionallyUploadAttachments:^(bool success) {
            [self optionallyUploadScreenshot:^(bool success) {
                [self prepareDataAndSend:^(bool success, NSDictionary *data) {
                    // Handle Gleap delegate.
                    if (success) {
                        if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(feedbackSent:)]) {
                            [Gleap.sharedInstance.delegate feedbackSent: [self getFormData]];
                        }
                    } else {
                        if (Gleap.sharedInstance.delegate && [Gleap.sharedInstance.delegate respondsToSelector: @selector(feedbackSendingFailed:)]) {
                            [Gleap.sharedInstance.delegate feedbackSendingFailed: data];
                        }
                    }
                    
                    // Notify completion.
                    completion(success, data);
                }];
            }];
        }];
    }];
}

/*
 Optionally upload attachments (if any exist)
 */
- (void)optionallyUploadAttachments: (void (^)(bool success))completion {
    if ([self.excludeData objectForKey: @"attachments"] != nil && [[self.excludeData objectForKey: @"attachments"] boolValue] == YES) {
        completion(YES);
    } else {
        // A copy: the app may add or remove attachments while they upload.
        NSArray *customAttachments;
        GleapAttachmentHelper *attachmentHelper = [GleapAttachmentHelper sharedInstance];
        @synchronized (attachmentHelper) {
            customAttachments = [attachmentHelper.customAttachments copy];
        }
        if (customAttachments.count > 0) {
            [GleapUploadManager uploadFiles: customAttachments forEndpoint: @"attachments" andCompletion:^(bool success, NSArray *fileUrls) {
                if (success) {
                    // Attach attachments
                    NSMutableArray *attachmentsArray = [[NSMutableArray alloc] init];
                    
                    for (NSUInteger i = 0; i < customAttachments.count; i++) {
                        NSMutableDictionary *currentAttachment = [[customAttachments objectAtIndex: i] mutableCopy];
                        NSString *currentAttachmentURL = [fileUrls objectAtIndex: i];
                        [currentAttachment setObject: currentAttachmentURL forKey: @"url"];
                        [currentAttachment removeObjectForKey: @"data"];
                        [attachmentsArray addObject: currentAttachment];
                    }
                    
                    [self attachData: @{ @"attachments": attachmentsArray }];
                }
                
                completion(success);
            }];
        } else {
            completion(YES);
        }
    }
}

/*
 Optionally upload replays steps (if any exist)
 */
- (void)optionallyUploadReplaySteps: (void (^)(bool success))completion {
    if ([self.excludeData objectForKey: @"replays"] != nil && [[self.excludeData objectForKey: @"replays"] boolValue] == YES) {
        completion(YES);
    } else {
        NSArray *replaySteps = [[GleapReplayHelper sharedInstance].replaySteps copy];
        if (replaySteps != nil && replaySteps.count > 0) {
            NSNumber *replayInterval = [NSNumber numberWithInt: GleapReplayHelper.sharedInstance.timerInterval * 1000];
            [GleapUploadManager uploadStepImages: replaySteps andCompletion:^(bool success, NSArray * _Nonnull fileUrls) {
                if (success) {
                    // Attach replay
                    [self attachData: @{ @"replay": @{
                        @"interval": replayInterval,
                        @"frames": fileUrls
                    } }];
                }
                
                completion(success);
            }];
        } else {
            completion(YES);
        }
    }
}

- (void)optionallyUploadScreenshot: (void (^)(bool success))completion {
    if (self.screenshot == nil || ([self.excludeData objectForKey: @"screenshot"] != nil && [[self.excludeData objectForKey: @"screenshot"] boolValue] == YES)) {
        completion(YES);
    } else {
        // Process with image upload
        [GleapUploadManager uploadImage: self.screenshot andCompletion:^(bool success, NSString *fileUrl) {
            if (!success) {
                return completion(false);
            }
            
            // Set screenshot url.
            NSMutableDictionary *dataToAppend = [[NSMutableDictionary alloc] init];
            [dataToAppend setValue: fileUrl forKey: @"screenshotUrl"];
            [self attachData: dataToAppend];
            
            return completion(YES);
        }];
    }
}

- (void)prepareMainThreadData {
    // GleapMetaDataHelper reads UIScreen/UIDevice which require the main thread.
    // Disk space is only included for interactive user-submitted reports (privacy reason 7D9E.1).
    BOOL isSilent = [[self.data objectForKey: @"isSilent"] boolValue];
    [self attachData: @{ @"metaData": [[GleapMetaDataHelper sharedInstance] getMetaDataIncludingDiskSpace: !isSilent] }];
}

/*
 Builds the merged console log without touching self.data, so it can be collected
 off the main thread while the rest of the report is already assembled.
 */
- (NSArray *)collectConsoleLog {
    return [self mergeExternalConsoleLog: [[GleapConsoleLogHelper sharedInstance] getConsoleLogs]];
}

/*
 The console log without the unified log (os_log): instant, for reports that cannot wait.
 */
- (NSArray *)collectBufferedConsoleLog {
    return [self mergeExternalConsoleLog: [[GleapConsoleLogHelper sharedInstance] getBufferedConsoleLogs]];
}

- (NSArray *)mergeExternalConsoleLog:(NSArray *)logs {
    NSMutableArray *consoleLogs = [[NSMutableArray alloc] initWithArray: logs ?: @[]];
    NSArray *existingConsoleLogs = [[GleapExternalDataHelper sharedInstance] objectForKey: @"consoleLog"];
    if ([existingConsoleLogs isKindOfClass: [NSArray class]] && existingConsoleLogs.count > 0) {
        [consoleLogs addObjectsFromArray: existingConsoleLogs];
    }
    return consoleLogs;
}

- (void)prepareBackgroundData {
    // Attach and merge console log. getConsoleLogs can block for hundreds of ms
    // on iOS 15+ while OSLogStore builds its enumerator — hence this half runs off main.
    [self attachData: @{ @"consoleLog": [self collectConsoleLog] }];

    [self prepareInMemoryData];
}

/*
 Everything except the console log. All of it is read from in-memory state and
 returns immediately.
 */
- (void)prepareInMemoryData {
    // Attach custom data.
    [self attachData: @{ @"customData": [GleapCustomDataHelper getCustomData] }];

    // Attach ticket attributes.
    NSDictionary * existingFormData = [self.data objectForKey: @"formData"];
    if (existingFormData != nil) {
        NSMutableDictionary * formDataDict = [[GleapCustomDataHelper getTicketAttributes] mutableCopy];
        [formDataDict addEntriesFromDictionary: existingFormData];
        [self attachData: @{ @"formData": formDataDict }];
    } else {
        [self attachData: @{ @"formData": [GleapCustomDataHelper getTicketAttributes] }];
    }

    // Attach custom event log.
    [self attachData: @{ @"customEventLog": [[GleapEventLogHelper sharedInstance] getLogs] }];

    // Attach and merge network logs: the SDK's own recording (while it runs) and the logs a
    // wrapper SDK (React Native, Flutter, Capacitor) attached, both sanitized.
    NSArray *recordedNetworkLogs = [GleapHttpTrafficRecorder sharedRecorder].isRecording ? [[GleapHttpTrafficRecorder sharedRecorder] networkLogs] : @[];
    NSArray *existingNetworkLogs = [[GleapExternalDataHelper sharedInstance] objectForKey: @"networkLogs"];
    NSArray *networkLogs = [GleapHttpTrafficRecorder mergeNetworkLogs: recordedNetworkLogs withExternalNetworkLogs: existingNetworkLogs];
    if ([networkLogs count] > 0) {
        [self attachData: @{ @"networkLogs": [[GleapHttpTrafficRecorder sharedRecorder] filterNetworkLogs: networkLogs] }];
    }

    // Add outbound ID if set.
    if (self.outboundId != nil) {
        [self attachData: @{ @"outbound": self.outboundId }];
    }

    // Add tags.
    NSArray *tags = [GleapTagHelper getTags];
    if (tags != nil && tags.count > 0) {
        [self attachData: @{ @"tags": tags }];
    }

    // Set the feedback type.
    if (self.feedbackType != nil) {
        [self attachData: @{ @"type": self.feedbackType }];
    }

    // Exclude data that should not be sent.
    [self excludeExcludedData];
}

- (void)prepareData {
    [self prepareMainThreadData];
    [self prepareBackgroundData];
}

- (void)prepareDataWithDeadline:(NSTimeInterval)deadline completion:(void (^)(void))completion {
    // Must be called from the main thread — prepareMainThreadData reads UIKit.
    // Everything but the unified log (os_log) is in-memory and returns right away, so
    // the report already carries the captured console output; the os_log entries are
    // added when they arrive before the deadline.
    [self prepareMainThreadData];
    [self prepareInMemoryData];
    [self attachData: @{ @"consoleLog": [self collectBufferedConsoleLog] }];
    [self excludeExcludedData];

    __block BOOL finished = NO;
    // Only ever invoked on the main queue, so `finished` and self.data stay
    // serialised against the collection running on the background queue.
    void (^finish)(NSArray * _Nullable) = ^(NSArray * _Nullable consoleLog) {
        if (finished) { return; }
        finished = YES;

        if (consoleLog != nil) {
            [self attachData: @{ @"consoleLog": consoleLog }];
            [self excludeExcludedData];
        }

        if (completion) { completion(); }
    };

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *consoleLog = [self collectConsoleLog];
        dispatch_async(dispatch_get_main_queue(), ^{
            finish(consoleLog);
        });
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(deadline * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        finish(nil);
    });
}

- (void)prepareDataAndSend: (void (^)(bool success, NSDictionary *data))completion {
    // The upload callbacks before this run on the main queue. Reading the unified log there
    // (OSLogStore, seconds on a busy React Native app) froze the app and the widget with it:
    // no loading state after Submit, then the thank-you screen many seconds later. The log
    // is collected off the main thread and left out when it misses the deadline.
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self prepareDataAndSend: completion];
        });
        return;
    }

    [self prepareDataWithDeadline: kGleapReportConsoleLogDeadline completion:^{
        // Sending report to server.
        [self sendReportToServer:^(bool success, NSDictionary *data) {
            completion(success, data);
        }];
    }];
}

- (void)excludeExcludedData {
    if (self.excludeData == nil) {
        return;
    }
    
    for (NSUInteger i = 0; i < self.excludeData.allKeys.count; i++) {
        NSString *key = [self.excludeData.allKeys objectAtIndex: i];
        if ([[self.excludeData objectForKey: key] boolValue] == YES) {
            [self.data removeObjectForKey: key];
        }
    }
}

/*
 Sends a bugreport to our backend.
 */
- (void)sendReportToServer: (void (^)(bool success, NSDictionary * data))completion {
    if (Gleap.sharedInstance.projectId == NULL || [Gleap.sharedInstance.projectId isEqualToString: @""]) {
        NSDictionary *errorInfo = @{ @"error": @"Token is null or empty" };
        return completion(false, errorInfo);
    }
    
    @try {
        // Remove invalid keys from _data recursively
        NSDictionary *cleanedData = [self dictionaryByRemovingInvalidKeysRecursivelyFromDictionary:_data];
        
        NSError *error;
        NSData *jsonBodyData = [NSJSONSerialization dataWithJSONObject: cleanedData options: kNilOptions error: &error];
        
        // Check for parsing error.
        if (error != nil) {
            NSDictionary *errorInfo = @{ @"error": @"JSON serialization error", @"details": error.localizedDescription };
            return completion(false, errorInfo);
        }
        
        NSMutableURLRequest *request = [GleapAPIClient JSONRequestWithMethod: @"POST" path: @"/bugs/v2" identity: GleapRequestIdentityCurrentSession];
        [request setHTTPBody: jsonBodyData];
        
        [GleapAPIClient sendReportRequest: request completion:^(NSData * _Nullable data,
                                                                NSURLResponse * _Nullable response,
                                                                NSError * _Nullable error) {
            if (error != nil) {
                NSDictionary *errorInfo = @{ @"error": @"Network error", @"details": error.localizedDescription };
                return completion(false, errorInfo);
            }
            
            // Only a 2xx creates the ticket; the server also answers errors with a JSON body.
            if (![GleapAPIClient isSuccessResponse: response]) {
                NSInteger statusCode = [GleapAPIClient statusCodeOfResponse: response];
                NSDictionary *errorInfo = @{ @"error": @"Server error", @"statusCode": @(statusCode) };
                return completion(false, errorInfo);
            }
            
            NSError *parseError = nil;
            NSDictionary *responseDict = [NSJSONSerialization JSONObjectWithData: data options: 0 error:&parseError];
            if (!parseError) {
                return completion(true, responseDict);
            } else {
                NSDictionary *errorInfo = @{ @"error": @"Response parsing error", @"details": parseError.localizedDescription };
                return completion(false, errorInfo);
            }
        }];
    } @catch (NSException *exp) {
        NSLog(@"[GLEAP] Failed sending feedback: %@", NSThread.callStackSymbols);
        NSDictionary *errorInfo = @{ @"error": @"Exception occurred", @"details": exp.reason };
        return completion(false, errorInfo);
    }
}

- (NSDictionary *)getFormData {
    @try {
        return @{
            @"formData": [self.data objectForKey: @"formData"],
            @"type": [self.data objectForKey: @"type"]
        };
    }
    @catch (NSException *exception) {
        return @{};
    }
}

- (void)attachData: (NSDictionary *)data {
    [self.data addEntriesFromDictionary: data];
}

// Method to remove invalid keys recursively from a dictionary
- (NSDictionary *)dictionaryByRemovingInvalidKeysRecursivelyFromDictionary:(NSDictionary *)dictionary {
    NSMutableDictionary *validDictionary = [NSMutableDictionary new];
    
    for (id key in dictionary) {
        if ([key isKindOfClass:[NSString class]]) {
            id value = dictionary[key];
            if ([value isKindOfClass:[NSDictionary class]]) {
                // Recursively clean nested dictionary
                value = [self dictionaryByRemovingInvalidKeysRecursivelyFromDictionary:value];
            } else if ([value isKindOfClass:[NSArray class]]) {
                // Recursively clean nested arrays
                value = [self arrayByRemovingInvalidKeysRecursivelyFromArray:value];
            }
            validDictionary[key] = value;
        } else {
            NSLog(@"[GLEAP] Removed invalid key: %@", key);
        }
    }
    
    return [validDictionary copy];
}

// Method to remove invalid keys recursively from an array
- (NSArray *)arrayByRemovingInvalidKeysRecursivelyFromArray:(NSArray *)array {
    NSMutableArray *validArray = [NSMutableArray new];
    
    for (id element in array) {
        if ([element isKindOfClass:[NSDictionary class]]) {
            // Recursively clean nested dictionary
            [validArray addObject:[self dictionaryByRemovingInvalidKeysRecursivelyFromDictionary:element]];
        } else if ([element isKindOfClass:[NSArray class]]) {
            // Recursively clean nested array
            [validArray addObject:[self arrayByRemovingInvalidKeysRecursivelyFromArray:element]];
        } else {
            [validArray addObject:element];
        }
    }
    
    return [validArray copy];
}

@end
