#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface NSBundle (YTPlus)

// Returns YTPlus default bundle (supports rootless/roothide)
@property (class, nonatomic, readonly) NSBundle *ytp_defaultBundle;

// String for `key` in the user's language, else in English, else the key itself
+ (NSString *)ytp_localizedString:(NSString *)key;

@end

NS_ASSUME_NONNULL_END
