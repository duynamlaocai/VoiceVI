#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Draws the vector microphone + "A" badge matching the voice-to-text UI icon.
@interface MVIIconView : UIView

@property (nonatomic, strong) UIColor *tintColorOverride;
@property (nonatomic, assign) BOOL showTextBadge;

@end

NS_ASSUME_NONNULL_END
