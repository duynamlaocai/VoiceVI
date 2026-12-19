#import "MVIComposerBridge.h"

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

+ (nullable UIWindow *)activeHostWindow {
    UIApplication *app = [UIApplication sharedApplication];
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
                if (w.hidden || w.alpha < 0.05) continue;
                if (w.windowLevel > UIWindowLevelNormal + 50) continue;
                if (w.isKeyWindow) return w;
                if (!candidate) candidate = w;
            }
        }
        if (candidate) return candidate;
    }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return app.keyWindow ?: app.windows.firstObject;
#pragma clang diagnostic pop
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
    UIWindow *keyWindow = [self activeHostWindow];
    if (!keyWindow) return nil;

    // 1. Check current first responder across normal windows.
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
        }
    }

    // 2. Fallback: scan visible editable inputs and favor the lowest wide input (composer bar).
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
        // Favor wide inputs positioned in the lower area of the screen.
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

    UIView<UITextInput> *target = [self findComposerInputExcluding:excludedView];
    if (!target) {
        if (copyFallback) {
            [UIPasteboard generalPasteboard].string = text;
        }
        return NO;
    }

    // Ensure smart spacing if there is already text before the insertion cursor.
    NSString *toInsert = text;
    if ([target isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)target;
        NSString *existing = tv.text ?: @"";
        NSRange sel = tv.selectedRange;
        if (sel.location == NSNotFound) {
            sel = NSMakeRange(existing.length, 0);
            tv.selectedRange = sel;
        }
        if (sel.location > 0 && sel.location <= existing.length) {
            unichar prev = [existing characterAtIndex:sel.location - 1];
            if (![[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:prev]) {
                toInsert = [@" " stringByAppendingString:text];
            }
        }

        // Focus composer so React Native / Messenger internal listeners are active.
        if (!tv.isFirstResponder) {
            [tv becomeFirstResponder];
        }

        BOOL allowed = YES;
        if ([tv.delegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementText:)]) {
            allowed = [tv.delegate textView:tv shouldChangeTextInRange:sel replacementText:toInsert];
        }
        if (allowed) {
            [tv insertText:toInsert];
            if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
                [tv.delegate textViewDidChange:tv];
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification
                                                                object:tv];
        } else {
            NSMutableString *updated = [existing mutableCopy];
            [updated replaceCharactersInRange:sel withString:toInsert];
            tv.text = updated;
            tv.selectedRange = NSMakeRange(sel.location + toInsert.length, 0);
            if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
                [tv.delegate textViewDidChange:tv];
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification
                                                                object:tv];
        }
        return YES;
    }

    if ([target isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)target;
        NSString *existing = tf.text ?: @"";
        if (existing.length > 0 && ![[NSCharacterSet whitespaceAndNewlineCharacterSet]
                                      characterIsMember:[existing characterAtIndex:existing.length - 1]]) {
            toInsert = [@" " stringByAppendingString:text];
        }
        if (!tf.isFirstResponder) {
            [tf becomeFirstResponder];
        }
        [tf insertText:toInsert];
        [tf sendActionsForControlEvents:UIControlEventEditingChanged];
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextFieldTextDidChangeNotification
                                                            object:tf];
        return YES;
    }

    if (copyFallback) {
        [UIPasteboard generalPasteboard].string = text;
    }
    return NO;
}

+ (void)showToast:(NSString *)message {
    if (message.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = [self activeHostWindow];
        if (!win) return;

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

        CGFloat maxW = win.bounds.size.width - 48.0;
        CGSize fit = [toast sizeThatFits:CGSizeMake(maxW - 32.0, 80.0)];
        CGFloat w = MIN(maxW, fit.width + 32.0);
        CGFloat h = MAX(36.0, fit.height + 16.0);
        CGFloat topInset = 54.0;
        if (@available(iOS 11.0, *)) {
            topInset = MAX(win.safeAreaInsets.top + 10.0, 44.0);
        }
        toast.frame = CGRectMake((win.bounds.size.width - w) * 0.5, topInset, w, h);
        [win addSubview:toast];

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
