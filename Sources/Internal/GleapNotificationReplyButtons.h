//
//  GleapNotificationReplyButtons.h
//  Gleap
//
//  What a chat message's notification card shows and what its reply buttons do: the buttons
//  worth drawing, the message text, a sender's initials, and the answer a reply or workflow
//  button sends to the Gleap API.
//

#import <Foundation/Foundation.h>
#import "GleapInternal.h"

NS_ASSUME_NONNULL_BEGIN

/// What a tap on a notification button does. The values are the Server's; one it adds later is
/// ignored.
typedef NSString *GleapNotificationButtonAction NS_TYPED_ENUM;
GLEAP_INTERNAL extern GleapNotificationButtonAction const GleapNotificationButtonActionReply;
GLEAP_INTERNAL extern GleapNotificationButtonAction const GleapNotificationButtonActionWorkflow;
GLEAP_INTERNAL extern GleapNotificationButtonAction const GleapNotificationButtonActionLink;
GLEAP_INTERNAL extern GleapNotificationButtonAction const GleapNotificationButtonActionClose;

GLEAP_INTERNAL
@interface GleapNotificationReplyButtons : NSObject

/// The buttons of a notification (`data.buttons`) a tap can act on, at most three, in the
/// server's order: dictionaries with a non-empty string `id` and `label` and a known `action`; a
/// `link` also needs an http(s) `url`, a `reply` or `workflow` the conversation's share token.
+ (NSArray<NSDictionary *> *)usableButtonsFromNotification:(nullable NSDictionary *)notification;

/// The message a card shows: `fullText` when it is a non-empty string, else `text`, else "".
+ (NSString *)cardTextFromNotificationData:(nullable NSDictionary *)data;

/// The preview a news card shows under its title: `previewText` when the server sends it as a
/// string that is not blank, trimmed; "" otherwise, and the card shows the sender.
+ (NSString *)newsPreviewFromNotificationData:(nullable NSDictionary *)data;

/// How many lines of a message a card shows when `height` points are free for its text: the
/// whole 19.6 point lines that fit, at least 2 and at most 15.
+ (NSInteger)messageLineLimitForAvailableHeight:(CGFloat)height;

/// Up to two initials of a name (the first letter or digit of its first two words), uppercased;
/// "" without any.
+ (NSString *)initialsFromName:(nullable NSString *)name;

/// The conversation's share token of a notification (`data.conversation.shareToken`), or nil.
+ (nullable NSString *)shareTokenOfNotification:(nullable NSDictionary *)notification;

/// Whether a button's action is answered by the server (reply and workflow).
+ (BOOL)isAnsweredByServer:(NSDictionary *)button;

/// Whether an answer sent as the session `sentAs` (its gleapId, nil without a session) still
/// belongs to the session `current`: NO after a logout or when another contact signed in.
+ (BOOL)isAnswerSentAs:(nullable NSString *)sentAs stillForContact:(nullable NSString *)current;

/// How long an answer may take before the card gives up waiting: 8 seconds.
+ (NSTimeInterval)answerTimeout;

/// Sends the tapped button as the contact's answer to the conversation, with the current
/// session's identity. `completion` runs once on the main queue, whether the answer was taken,
/// refused, failed or took longer than answerTimeout.
+ (void)sendAnswerWithShareToken:(NSString *)shareToken
                        buttonId:(NSString *)buttonId
                      completion:(void (^)(void))completion;

/// Like sendAnswerWithShareToken:buttonId:completion:, giving up after `timeout` seconds.
+ (void)sendAnswerWithShareToken:(NSString *)shareToken
                        buttonId:(NSString *)buttonId
                         timeout:(NSTimeInterval)timeout
                      completion:(void (^)(void))completion;

@end

NS_ASSUME_NONNULL_END
