#pragma once
#import <UIKit/UIKit.h>
@interface YTPlayerViewController : UIViewController
- (NSString *)contentVideoID;
- (id)playerView;
- (id)contentVideoPlayerOverlay;
- (BOOL)isCurrentVideoVertical;
@end