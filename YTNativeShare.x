/* YouTube Native Share — adapted for YTPlus rebuild.
 * Original: https://github.com/jkhsjdhjs/youtube-native-share (GPL-3.0-or-later)
 * Thanks to @jkhsjdhjs for the original implementation.
 */

#include <UIKit/UIActivityViewController.h>
#import "YTPlus.h"

// ─── GoogleProtocolBuffers base class stubs ───────────────────────────────────
// GPB classes are loaded at runtime from YouTube's binary; we only need
// minimal declarations so the compiler accepts the category extensions below.

@interface GPBMessage : NSObject
@end

@interface GPBUnknownFieldSet : NSObject
@end

@interface GPBUnknownField : NSObject
@end

// protobuf ≥ 4.28 replacement for GPBUnknownFieldSet (YouTube 21.41.5)
@interface GPBUnknownFields : NSObject
- (instancetype)initFromMessage:(GPBMessage *)message;
- (NSArray<GPBUnknownField *> *)fields:(int32_t)fieldNumber;
@end

@interface GPBMessage (YTPlus)
+ (instancetype)deserializeFromString:(NSString *)string;
+ (instancetype)parseFromData:(NSData *)data error:(NSError **)error;
@property (nonatomic, strong, readonly) GPBUnknownFieldSet *unknownFields;
- (BOOL)hasExtension:(id)extension;
- (id)getExtension:(id)extension;
// YouTube category: resolves a field number from declared fields, unknown fields or set extensions
- (id)messageForFieldNumber:(NSUInteger)fieldNumber messageClass:(Class)messageClass;
@end

@interface GPBUnknownFieldSet (YTPlus)
- (BOOL)hasField:(NSInteger)fieldNumber;
- (id)getField:(NSInteger)fieldNumber;
@end

@interface GPBUnknownField (YTPlus)
@property (nonatomic, readonly) NSArray *lengthDelimitedList;   // GPBUnknownFieldSet era
@property (nonatomic, readonly) uint8_t type;                    // GPBUnknownFields era
@property (nonatomic, readonly) NSData *lengthDelimited;         // GPBUnknownFields era
@end

@interface YTICommand : GPBMessage
@end

@interface ELMPBCommand : GPBMessage
@end

@interface ELMPBShowActionSheetCommand : GPBMessage
@property (nonatomic, strong, readwrite) ELMPBCommand *onAppear;
@property (nonatomic, assign, readwrite) BOOL hasOnAppear;
@end

@interface YTIUpdateShareSheetCommand : GPBMessage
@property (nonatomic, assign, readwrite) BOOL hasSerializedShareEntity;
@property (nonatomic, copy, readwrite) NSString *serializedShareEntity;
+ (id)updateShareSheetCommand;
@end

@interface YTIInnertubeCommandExtensionRoot : NSObject
+ (id)innertubeCommand;
@end

typedef NS_ENUM(NSInteger, ShareEntityType) {
    ShareEntityFieldVideo    = 1,
    ShareEntityFieldPlaylist = 2,
    ShareEntityFieldChannel  = 3,
    ShareEntityFieldClip     = 8
};

// Extension field numbers, read from the GPBExtensionDescription structs in YouTube 21.41.5.
// From that version the descriptor accessors are stripped C functions instead of ObjC class
// methods (+[YTIInnertubeCommandExtensionRoot innertubeCommand], +[YTIUpdateShareSheetCommand
// updateShareSheetCommand]), so the messages are looked up by field number instead.
static const NSUInteger kInnertubeCommandExtensionField = 169495254;        // ELMPBCommand -> YTICommand
static const NSUInteger kUpdateShareSheetCommandExtensionField = 387863284; // YTICommand -> YTIUpdateShareSheetCommand
static const uint8_t kGPBUnknownFieldTypeLengthDelimited = 3;

static id extensionMessage(GPBMessage *message, id (^legacyDescriptor)(void), NSUInteger fieldNumber, Class messageClass) {
    id descriptor = legacyDescriptor();
    if (descriptor)
        return [message hasExtension:descriptor] ? [message getExtension:descriptor] : nil;
    if ([message respondsToSelector:@selector(messageForFieldNumber:messageClass:)])
        return [message messageForFieldNumber:fieldNumber messageClass:messageClass];
    return nil;
}

// The single length-delimited payload of an unknown field, or nil if absent or repeated.
static NSData *singleLengthDelimited(GPBMessage *message, NSInteger fieldNumber) {
    Class unknownFieldsClass = %c(GPBUnknownFields);
    if (unknownFieldsClass) {
        GPBUnknownFields *fields = [[unknownFieldsClass alloc] initFromMessage:message];
        NSArray<GPBUnknownField *> *matches = [fields fields:(int32_t)fieldNumber];
        if (matches.count != 1 || matches.firstObject.type != kGPBUnknownFieldTypeLengthDelimited) return nil;
        return matches.firstObject.lengthDelimited;
    }
    if (![message respondsToSelector:@selector(unknownFields)]) return nil;
    GPBUnknownFieldSet *fields = message.unknownFields;
    if (![fields hasField:fieldNumber]) return nil;
    GPBUnknownField *field = [fields getField:fieldNumber];
    if ([field.lengthDelimitedList count] != 1) return nil;
    return [field.lengthDelimitedList firstObject];
}

static inline NSString *extractIdWithFormat(GPBMessage *message, NSInteger fieldNumber, NSString *format) {
    NSData *data = singleLengthDelimited(message, fieldNumber);
    if (!data) return nil;
    NSString *entityId = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return entityId.length ? [NSString stringWithFormat:format, entityId] : nil;
}

%hook ELMPBShowActionSheetCommand
- (void)executeWithCommandContext:(id)context handler:(id)handler {
    if (!ytpBool(@"nativeShare")) return %orig;
    if (!self.hasOnAppear)       return %orig;

    YTICommand *innertubeCommand = extensionMessage(self.onAppear, ^id {
        Class root = %c(YTIInnertubeCommandExtensionRoot);
        return [root respondsToSelector:@selector(innertubeCommand)] ? [root innertubeCommand] : nil;
    }, kInnertubeCommandExtensionField, %c(YTICommand));
    if (!innertubeCommand) return %orig;

    YTIUpdateShareSheetCommand *updateShareSheetCommand = extensionMessage(innertubeCommand, ^id {
        Class command = %c(YTIUpdateShareSheetCommand);
        return [command respondsToSelector:@selector(updateShareSheetCommand)] ? [command updateShareSheetCommand] : nil;
    }, kUpdateShareSheetCommandExtensionField, %c(YTIUpdateShareSheetCommand));
    if (![updateShareSheetCommand isKindOfClass:%c(YTIUpdateShareSheetCommand)]) return %orig;
    if (!updateShareSheetCommand.hasSerializedShareEntity) return %orig;

    GPBMessage *shareEntity = [%c(GPBMessage) deserializeFromString:updateShareSheetCommand.serializedShareEntity];
    if (!shareEntity) return %orig;
    NSString *shareUrl = nil;

    // Clip
    NSData *clipData = singleLengthDelimited(shareEntity, ShareEntityFieldClip);
    if (clipData) {
        GPBMessage *clipMsg = [%c(GPBMessage) parseFromData:clipData error:nil];
        if (clipMsg) shareUrl = extractIdWithFormat(clipMsg, 1, @"https://youtube.com/clip/%@");
    }

    // Channel
    if (!shareUrl) shareUrl = extractIdWithFormat(shareEntity, ShareEntityFieldChannel, @"https://youtube.com/channel/%@");

    // Playlist
    if (!shareUrl) {
        shareUrl = extractIdWithFormat(shareEntity, ShareEntityFieldPlaylist, @"%@");
        if (shareUrl) {
            if (![shareUrl hasPrefix:@"PL"] && ![shareUrl hasPrefix:@"FL"])
                shareUrl = [shareUrl stringByAppendingString:@"&playnext=1"];
            shareUrl = [@"https://youtube.com/playlist?list=" stringByAppendingString:shareUrl];
        }
    }

    // Video
    if (!shareUrl) shareUrl = extractIdWithFormat(shareEntity, ShareEntityFieldVideo, @"https://youtube.com/watch?v=%@");

    if (!shareUrl) return %orig;

    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[shareUrl] applicationActivities:nil];
    UIViewController *presenter = [%c(YTUIUtils) topViewControllerForPresenting];
    // iPad presents this as a popover and throws without a source
    UIPopoverPresentationController *popover = avc.popoverPresentationController;
    popover.sourceView = presenter.view;
    popover.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds), CGRectGetMaxY(presenter.view.bounds), 0, 0);
    popover.permittedArrowDirections = 0;
    [presenter presentViewController:avc animated:YES completion:nil];
}
%end
