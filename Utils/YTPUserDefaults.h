#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface YTPUserDefaults : NSUserDefaults

@property (class, readonly, strong) YTPUserDefaults *standardUserDefaults;

- (void)reset;
+ (void)resetUserDefaults;   // YTPlus and bundled-tweak switches; blocked lists and the SponsorBlock user ID stay

// Settings as property-list text, and back. Import returns NO when the text is not such an export.
+ (NSString *)exportedSettings;
+ (BOOL)importSettings:(nullable NSString *)text;

@end

NS_ASSUME_NONNULL_END
