#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "WordManager.h"

NS_ASSUME_NONNULL_BEGIN

@interface Util : NSObject

+ (void)extractVideoInfoFromNode:(id)node
                      completion:(void (^)(NSString *videoId, NSString *videoTitle, NSString *ownerName))completion;

+ (BOOL)nodeContainsBlockedVideo:(id)node;

// First inline player node at or below `node`
+ (nullable id)playerNodeInNode:(id)node;
// Channel name from the "Channel · views · age" line of a feed cell
+ (nullable NSString *)channelNameInNode:(id)node;
+ (UIImage *)createBlockChannelIconWithSize:(CGSize)size;
+ (UIImage *)createBlockVideoIconWithSize:(CGSize)size;

@end

NS_ASSUME_NONNULL_END
