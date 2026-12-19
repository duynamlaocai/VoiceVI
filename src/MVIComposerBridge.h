#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVIComposerBridge : NSObject

/// Returns YES if running inside an iOS App Extension (.appex, e.g. LabanKey keyboard).
+ (BOOL)isAppExtension;

/// Returns YES if `window` is a normal app window safe for attaching UI overlays.
+ (BOOL)isSafeHostWindow:(nullable UIWindow *)window;

/// Returns the active foreground key window belonging to the host app (nil in .appex).
+ (nullable UIWindow *)activeHostWindow;

/// Optional active keyboard extension proxy when running inside UIInputViewController.
+ (void)setActiveDocumentProxy:(nullable id<UITextDocumentProxy>)proxy;
+ (nullable id<UITextDocumentProxy>)activeDocumentProxy;

/// Optional host container window/view for toasts inside .appex.
+ (void)setExtensionHostView:(nullable UIView *)hostView;

/// Saves the currently focused/visible input before hiding the keyboard.
+ (void)rememberCurrentInputExcluding:(nullable UIView *)excludedView;
+ (void)clearRememberedInput;

/// Hides the software keyboard cleanly so the voice panel takes its place.
+ (void)dismissKeyboardInWindow:(nullable UIWindow *)window;

/// Returns the topmost view controller suitable for presenting alerts/sheets.
+ (nullable UIViewController *)topViewController;

/// Finds the best chat composer input (UITextView or UITextField) while skipping
/// any view subtree under `excludedView`.
+ (nullable UIView<UITextInput> *)findComposerInputExcluding:(nullable UIView *)excludedView;

/// Inserts text into the active/remembered composer (or UITextDocumentProxy in .appex).
/// If no input is found, copies to UIPasteboard when `copyFallback` is YES.
+ (BOOL)insertTextIntoComposer:(NSString *)text
                  excludingView:(nullable UIView *)excludedView
                   copyFallback:(BOOL)copyFallback;

/// Shows a subtle floating toast notification in the active host window/view.
+ (void)showToast:(NSString *)message;

@end

NS_ASSUME_NONNULL_END
