#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVIVoicePanel : UIView

@property (nonatomic, copy, nullable) void (^onDismiss)(void);

- (void)presentInWindow:(UIWindow *)window;
- (void)dismissPanel;

@end

NS_ASSUME_NONNULL_END
