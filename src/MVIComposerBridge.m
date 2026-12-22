#import "MVIComposerBridge.h"

static __weak UIView<UITextInput> *gRememberedInput = nil;
static __weak id<UITextDocumentProxy> gActiveDocumentProxy = nil;
static __weak UIView *gExtensionHostView = nil;

static BOOL MVIIsDescendantOf(UIView *view, UIView *ancestor) {
    if (!view || !ancestor) return NO;
    UIView *cur = view;
    while (cur) {
        if (cur == ancestor) return YES;
        cur = cur.superview;
    }
    return NO;
}

static BOOL MVIIsVisibleView(UIView *v) {
    if (!v || v.hidden || v.alpha < 0.05) return NO;
    if (!v.window || v.window.hidden || v.window.alpha < 0.05) return NO;
    CGRect f = [v convertRect:v.bounds toView:nil];
    return f.size.width > 40.0 && f.size.height > 18.0;
}

@implementation MVIComposerBridge

+ (BOOL)isAppExtension {
    static BOOL isExt = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
        isExt = [bundlePath hasSuffix:@".appex"] ||
                ([[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSExtension"] != nil);
    });
    return isExt;
}

+ (nullable UIApplication *)safeSharedApplication {
    if ([self isAppExtension]) return nil;
    Class cls = NSClassFromString(@"UIApplication");
    SEL sel = NSSelectorFromString(@"sharedApplication");
    if (cls && [cls respondsToSelector:sel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        return [cls performSelector:sel];
#pragma clang diagnostic pop
    }
    return nil;
}

+ (BOOL)isSafeHostWindow:(nullable UIWindow *)window {
    if (!window || ![window isKindOfClass:[UIWindow class]]) return NO;
    if (window.hidden || window.alpha < 0.05) return NO;
    if (window.windowLevel < UIWindowLevelNormal || window.windowLevel >= UIWindowLevelStatusBar - 1.0) return NO;
    if (!window.rootViewController && !window.isKeyWindow) return NO;

    NSString *clsName = NSStringFromClass([window class]) ?: @"";
    if ([clsName containsString:@"TextEffects"] ||
        [clsName containsString:@"Keyboard"] ||
        [clsName containsString:@"StatusBar"] ||
        [clsName containsString:@"Snapshot"] ||
        [clsName containsString:@"Alert"]) {
        return NO;
    }
    return YES;
}

+ (nullable UIWindow *)activeHostWindow {
    if ([self isAppExtension]) {
        return gExtensionHostView.window;
    }

    UIApplication *app = [self safeSharedApplication];
    if (!app) return nil;

    if (@available(iOS 13.0, *)) {
        UIWindow *candidate = nil;
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (ws.activationState != UISceneActivationStateForegroundActive &&
                ws.activationState != UISceneActivationStateForegroundInactive) {
                continue;
            }
            for (UIWindow *w in ws.windows) {
                if (![self isSafeHostWindow:w]) continue;
                if (w.isKeyWindow) return w;
                if (!candidate) candidate = w;
            }
        }
        if (candidate) return candidate;
    }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if ([self isSafeHostWindow:app.keyWindow]) return app.keyWindow;
    for (UIWindow *w in app.windows) {
        if ([self isSafeHostWindow:w]) return w;
    }
    return nil;
#pragma clang diagnostic pop
}

+ (void)setActiveDocumentProxy:(nullable id<UITextDocumentProxy>)proxy {
    gActiveDocumentProxy = proxy;
}

+ (nullable id<UITextDocumentProxy>)activeDocumentProxy {
    return gActiveDocumentProxy;
}

+ (void)setExtensionHostView:(nullable UIView *)hostView {
    gExtensionHostView = hostView;
}

+ (void)rememberCurrentInputExcluding:(nullable UIView *)excludedView {
    UIView<UITextInput> *input = [self findComposerInputExcluding:excludedView];
    if (input) {
        gRememberedInput = input;
    }
}

+ (void)clearRememberedInput {
    gRememberedInput = nil;
}

+ (void)dismissKeyboardInWindow:(nullable UIWindow *)window {
    if ([self isAppExtension]) return;
    UIWindow *target = window ?: [self activeHostWindow];
    if (!target) return;
    [target endEditing:YES];
}

+ (nullable UIViewController *)topViewController {
    UIViewController *vc = [self activeHostWindow].rootViewController;
    while (vc) {
        if (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
            vc = vc.presentedViewController;
        } else if ([vc isKindOfClass:[UINavigationController class]]) {
            vc = ((UINavigationController *)vc).visibleViewController;
        } else if ([vc isKindOfClass:[UITabBarController class]]) {
            vc = ((UITabBarController *)vc).selectedViewController;
        } else {
            break;
        }
    }
    return vc;
}

+ (void)collectEditableInputsInView:(UIView *)root
                          excluding:(UIView *)excluded
                                into:(NSMutableArray<UIView<UITextInput> *> *)results {
    if (!root || root == excluded || root.hidden || root.alpha < 0.05) return;

    if ([root isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)root;
        if (tv.isEditable && tv.isUserInteractionEnabled && MVIIsVisibleView(tv)) {
            [results addObject:tv];
        }
    } else if ([root isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)root;
        if (tf.isEnabled && tf.isUserInteractionEnabled && MVIIsVisibleView(tf)) {
            [results addObject:tf];
        }
    }

    for (UIView *sub in root.subviews) {
        [self collectEditableInputsInView:sub excluding:excluded into:results];
    }
}

+ (nullable UIResponder *)findFirstResponderInView:(UIView *)root excluding:(UIView *)excluded {
    if (!root || root == excluded) return nil;
    if (root.isFirstResponder) return root;
    for (UIView *sub in root.subviews) {
        UIResponder *r = [self findFirstResponderInView:sub excluding:excluded];
        if (r) return r;
    }
    return nil;
}

+ (nullable UIView<UITextInput> *)findComposerInputExcluding:(nullable UIView *)excludedView {
    if ([self isAppExtension]) return nil;

    UIWindow *keyWindow = [self activeHostWindow];
    if (!keyWindow) return nil;

    NSArray<UIWindow *> *windows = keyWindow.windowScene ? keyWindow.windowScene.windows : @[keyWindow];
    for (UIWindow *w in windows) {
        UIResponder *fr = [self findFirstResponderInView:w excluding:excludedView];
        if ([fr isKindOfClass:[UIView class]] && !MVIIsDescendantOf((UIView *)fr, excludedView)) {
            if ([fr isKindOfClass:[UITextView class]] && ((UITextView *)fr).isEditable) {
                return (UIView<UITextInput> *)fr;
            }
            if ([fr isKindOfClass:[UITextField class]] && ((UITextField *)fr).isEnabled) {
                return (UIView<UITextInput> *)fr;
            }
            if ([fr conformsToProtocol:@protocol(UITextInput)]) {
                return (UIView<UITextInput> *)fr;
            }
        }
    }

    NSMutableArray<UIView<UITextInput> *> *candidates = [NSMutableArray array];
    for (UIWindow *w in windows) {
        if (w.hidden || w.windowLevel > UIWindowLevelNormal + 50) continue;
        [self collectEditableInputsInView:w excluding:excludedView into:candidates];
    }
    if (candidates.count == 0) return nil;

    UIView<UITextInput> *best = nil;
    CGFloat bestScore = -1.0;
    for (UIView<UITextInput> *input in candidates) {
        CGRect r = [input convertRect:input.bounds toView:nil];
        CGFloat score = CGRectGetMidY(r) * 1.5 + r.size.width * 0.5;
        if ([input isKindOfClass:[UITextView class]]) {
            score += 60.0;
        }
        if (score > bestScore) {
            bestScore = score;
            best = input;
        }
    }
    return best;
}

+ (BOOL)insertTextIntoComposer:(NSString *)text
                  excludingView:(nullable UIView *)excludedView
                   copyFallback:(BOOL)copyFallback {
    if (text.length == 0) return NO;

    // 1. Keyboard Extension mode (e.g., LabanKey .appex)
    id<UITextDocumentProxy> proxy = gActiveDocumentProxy;
    if (proxy) {
        NSString *before = proxy.documentContextBeforeInput ?: @"";
        NSString *toInsert = text;
        if (before.length > 0 && ![[NSCharacterSet whitespaceAndNewlineCharacterSet]
                                    characterIsMember:[before characterAtIndex:before.length - 1]]) {
            toInsert = [@" " stringByAppendingString:text];
        }
        [proxy insertText:toInsert];
        return YES;
    }

    // 2. Host App mode: prefer remembered input (saved before keyboard was hidden), else live search.
    UIView<UITextInput> *target = gRememberedInput;
    if (!target || !target.window || MVIIsDescendantOf(target, excludedView)) {
        target = [self findComposerInputExcluding:excludedView];
    }
    if (!target) {
        if (copyFallback) {
            [UIPasteboard generalPasteboard].string = text;
        }
        return NO;
    }

    NSString *toInsert = text;
    @try {
        if ([target isKindOfClass:[UITextView class]]) {
            UITextView *tv = (UITextView *)target;
            NSString *existing = tv.text ?: @"";
            NSRange sel = tv.selectedRange;
            if (sel.location == NSNotFound || sel.location > existing.length) {
                sel = NSMakeRange(existing.length, 0);
                tv.selectedRange = sel;
            }
            if (sel.location > 0 && sel.location <= existing.length) {
                unichar prev = [existing characterAtIndex:sel.location - 1];
                if (![[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:prev]) {
                    toInsert = [@" " stringByAppendingString:text];
                }
            }

            if (!tv.isFirstResponder) {
                [tv becomeFirstResponder];
            }
            NSUInteger beforeLen = existing.length;
            // UITextView -insertText: dispatches delegate & notification callbacks once cleanly.
            [tv insertText:toInsert];
            if ((tv.text ?: @"").length == beforeLen) {
                tv.text = [existing stringByReplacingCharactersInRange:sel withString:toInsert];
                tv.selectedRange = NSMakeRange(sel.location + toInsert.length, 0);
                [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
                if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
                    [tv.delegate textViewDidChange:tv];
                }
            }
            return YES;
        }

        if ([target isKindOfClass:[UITextField class]]) {
            UITextField *tf = (UITextField *)target;
            NSString *existing = tf.text ?: @"";
            NSUInteger beforeLen = existing.length;
            if (existing.length > 0 && ![[NSCharacterSet whitespaceAndNewlineCharacterSet]
                                          characterIsMember:[existing characterAtIndex:existing.length - 1]]) {
                toInsert = [@" " stringByAppendingString:text];
            }
            if (!tf.isFirstResponder) {
                [tf becomeFirstResponder];
            }
            [tf insertText:toInsert];
            if ((tf.text ?: @"").length == beforeLen) {
                tf.text = [existing stringByAppendingString:toInsert];
                [tf sendActionsForControlEvents:UIControlEventEditingChanged];
                [[NSNotificationCenter defaultCenter] postNotificationName:UITextFieldTextDidChangeNotification object:tf];
            }
            return YES;
        }

        if ([target conformsToProtocol:@protocol(UITextInput)]) {
            if (!target.isFirstResponder) {
                [target becomeFirstResponder];
            }
            [target insertText:toInsert];
            return YES;
        }
    } @catch (NSException *ignored) {
        if (copyFallback) {
            [UIPasteboard generalPasteboard].string = text;
        }
        return NO;
    }

    if (copyFallback) {
        [UIPasteboard generalPasteboard].string = text;
    }
    return NO;
}

+ (void)showToast:(NSString *)message {
    if (message.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *container = [self isAppExtension] ? gExtensionHostView : [self activeHostWindow];
        if (!container) return;

        UILabel *toast = [[UILabel alloc] init];
        toast.text = message;
        toast.textColor = UIColor.whiteColor;
        toast.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
        toast.textAlignment = NSTextAlignmentCenter;
        toast.numberOfLines = 2;
        toast.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.94];
        toast.layer.cornerRadius = 16.0;
        toast.layer.masksToBounds = YES;
        toast.layer.borderWidth = 0.5;
        toast.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
        toast.alpha = 0.0;

        CGFloat maxW = container.bounds.size.width - 48.0;
        CGSize fit = [toast sizeThatFits:CGSizeMake(maxW - 32.0, 80.0)];
        CGFloat w = MIN(maxW, fit.width + 32.0);
        CGFloat h = MAX(36.0, fit.height + 16.0);
        CGFloat topInset = [self isAppExtension] ? 10.0 : 54.0;
        if (![self isAppExtension]) {
            if (@available(iOS 11.0, *)) {
                topInset = MAX(container.safeAreaInsets.top + 10.0, 44.0);
            }
        }
        toast.frame = CGRectMake((container.bounds.size.width - w) * 0.5, topInset, w, h);
        [container addSubview:toast];

        [UIView animateWithDuration:0.20 animations:^{
            toast.alpha = 1.0;
        } completion:^(BOOL finished) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.25 animations:^{
                    toast.alpha = 0.0;
                } completion:^(BOOL f) {
                    [toast removeFromSuperview];
                }];
            });
        }];
    });
}

@end
