#pragma once
#import <UIKit/UIKit.h>
@class SponsorSegment;
@interface YTModularPlayerBarView : UIView
@property (nonatomic, strong) NSMutableArray *sponsorMarkerViews;
@property (nonatomic, strong) NSMutableArray *skipSegments;
@property (nonatomic, assign) CGFloat totalTime;
@property (nonatomic, assign, readonly) CGRect barFrame;
- (void)removeSponsorMarkers;
- (void)maybeCreateMarkerViewsISB;
@end
