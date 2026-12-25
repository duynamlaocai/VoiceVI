#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVIFloatingButton : UIView

@property (nonatomic, assign) BOOL keyboardVisible;
@property (nonatomic, assign) CGFloat keyboardTopY;
@property (nonatomic, readonly) BOOL isPanelOpen;

+ (instancetype)shared;
- (void)attachToWindowIfNeeded:(UIWindow *)window;
- (void)attachToExtensionViewController:(UIInputViewController *)inputVC;
- (void)setOverlayHidden:(BOOL)hidden;
- (void)detachForBackground;
- (void)raiseOverlayAboveAllWindows;
- (void)refreshBadge;

@end

NS_ASSUME_NONNULL_END
