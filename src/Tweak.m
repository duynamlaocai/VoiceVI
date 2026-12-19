#import <UIKit/UIKit.h>
#import "MVIConfig.h"
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"

static BOOL gInstalled = NO;

static void MVIPositionButtonAboveKeyboard(UIWindow *win, CGRect kbEndFrame) {
    MVIFloatingButton *btn = [MVIFloatingButton shared];
    btn.keyboardVisible = YES;
    if (kbEndFrame.size.height > 40.0) {
        btn.keyboardTopY = kbEndFrame.origin.y;
    }
    [btn attachToWindowIfNeeded:win];
    btn.hidden = NO;

    if (kbEndFrame.size.height > 40.0) {
        CGFloat maxAllowedY = kbEndFrame.origin.y - btn.bounds.size.height * 0.5 - 56.0;
        if (![MVIConfig shared].hasSavedFloatingPosition) {
            CGFloat x = win.bounds.size.width - btn.bounds.size.width * 0.5 - 12.0;
            CGFloat y = MAX(maxAllowedY, 90.0);
            [UIView animateWithDuration:0.20 animations:^{
                btn.center = CGPointMake(x, y);
            }];
        } else if (btn.center.y > maxAllowedY) {
            CGFloat clampedY = MAX(maxAllowedY, 90.0);
            [UIView animateWithDuration:0.20 animations:^{
                btn.center = CGPointMake(btn.center.x, clampedY);
            }];
        }
    }
}

static void MVIHandleKeyboardShowNotification(NSNotification *note, BOOL strictFrameCheck) {
    CGRect kbFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat screenH = UIScreen.mainScreen.bounds.size.height;
    if (strictFrameCheck && (kbFrame.size.height < 80.0 || kbFrame.origin.y >= screenH - 30.0)) {
        return;
    }
    UIWindow *win = [MVIComposerBridge activeHostWindow];
    if (![MVIComposerBridge isSafeHostWindow:win]) return;
    MVIPositionButtonAboveKeyboard(win, kbFrame);
}

static void MVIInstallKeyboardObservers(void) {
    if (gInstalled) return;
    gInstalled = YES;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

    [nc addObserverForName:UIKeyboardWillShowNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        MVIHandleKeyboardShowNotification(note, NO);
    }];

    [nc addObserverForName:UIKeyboardDidShowNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        MVIHandleKeyboardShowNotification(note, NO);
    }];

    [nc addObserverForName:UIKeyboardDidChangeFrameNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        MVIHandleKeyboardShowNotification(note, YES);
    }];

    [nc addObserverForName:UIKeyboardWillHideNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        CGRect kbFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
        CGFloat screenH = UIScreen.mainScreen.bounds.size.height;
        if (!CGRectIsEmpty(kbFrame) && kbFrame.origin.y < screenH - 20.0 && kbFrame.size.height > 40.0) {
            return;
        }
        MVIFloatingButton *btn = [MVIFloatingButton shared];
        btn.keyboardVisible = NO;
        if (btn.superview) {
            btn.hidden = YES;
        }
    }];

    [nc addObserverForName:UIKeyboardDidHideNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        MVIFloatingButton *btn = [MVIFloatingButton shared];
        btn.keyboardVisible = NO;
        if (btn.superview) {
            btn.hidden = YES;
        }
    }];
}

__attribute__((constructor))
static void MVITweakInit(void) {
    if ([MVIComposerBridge isAppExtension]) {
        return;
    }
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if ([bundleID hasPrefix:@"com.apple.springboard"] ||
        [bundleID hasPrefix:@"com.apple.backboardd"] ||
        [bundleID hasPrefix:@"com.apple.mediaserverd"] ||
        [bundleID hasPrefix:@"vn.com.vng.labankey"]) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        MVIInstallKeyboardObservers();
    });
}
