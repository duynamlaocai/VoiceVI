#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVIIconView : UIView

@property (nonatomic, strong) UIColor *tintColorOverride;
@property (nonatomic, assign) BOOL showTextBadge;
@property (nonatomic, assign) BOOL useWaveStyle;
@property (nonatomic, assign) BOOL isRecording;
@property (nonatomic, assign) float audioLevel;

@end

NS_ASSUME_NONNULL_END
