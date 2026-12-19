#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVIComposerBridge : NSObject

/// Returns the active foreground key window belonging to the host app.
+ (nullable UIWindow *)activeHostWindow;

/// Returns the topmost view controller suitable for presenting alerts/sheets.
+ (nullable UIViewController *)topViewController;

/// Finds the best chat composer input (UITextView or UITextField) while skipping
/// any view subtree under `excludedView`.
+ (nullable UIView<UITextInput> *)findComposerInputExcluding:(nullable UIView *)excludedView;

/// Inserts text into Messenger's composer. If no input is found, copies to
/// UIPasteboard when `copyFallback` is YES.
/// Returns YES if inserted directly into a text input.
+ (BOOL)insertTextIntoComposer:(NSString *)text
                  excludingView:(nullable UIView *)excludedView
                   copyFallback:(BOOL)copyFallback;

/// Shows a subtle floating toast notification in the active host window.
+ (void)showToast:(NSString *)message;

@end

NS_ASSUME_NONNULL_END
