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
    [btn setOverlayHidden:NO];
    [btn raiseOverlayAboveAllWindows];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [btn raiseOverlayAboveAllWindows];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [btn raiseOverlayAboveAllWindows];
    });

    if (kbEndFrame.size.height > 40.0 && ![MVIConfig shared].hasSavedFloatingPosition) {
        CGFloat maxAllowedY = kbEndFrame.origin.y - btn.bounds.size.height * 0.5 - 56.0;
        CGFloat x = win.bounds.size.width - btn.bounds.size.width * 0.5 - 12.0;
        CGFloat y = MAX(maxAllowedY, 90.0);
        [UIView animateWithDuration:0.20 animations:^{
            btn.center = CGPointMake(x, y);
        }];
    }
}

static void MVIHandleKeyboardShowNotification(NSNotification *note, BOOL strictFrameCheck) {
    if ([MVIConfig shared].isCurrentAppIgnored) {
        [[MVIFloatingButton shared] setOverlayHidden:YES];
        return;
    }
    if ([MVIFloatingButton shared].isPanelOpen) {
        return;
    }
    CGRect kbFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat screenH = UIScreen.mainScreen.bounds.size.height;
    if (strictFrameCheck && (kbFrame.size.height < 80.0 || kbFrame.origin.y >= screenH - 30.0)) {
        return;
    }
    UIWindow *win = [MVIComposerBridge activeHostWindow];
    if (![MVIComposerBridge isSafeHostWindow:win]) return;
    [MVIComposerBridge rememberCurrentInputExcluding:[MVIFloatingButton shared]];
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
        if (!btn.isPanelOpen) {
            [btn setOverlayHidden:YES];
        }
    }];

    [nc addObserverForName:UIKeyboardDidHideNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        MVIFloatingButton *btn = [MVIFloatingButton shared];
        btn.keyboardVisible = NO;
        if (!btn.isPanelOpen) {
            [btn setOverlayHidden:YES];
        }
    }];
}

__attribute__((constructor))
static void MVITweakInit(void) {
    if ([MVIComposerBridge isAppExtension]) {
        return;
    }
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    NSString *lowerID = [bundleID lowercaseString];
    if ([lowerID hasPrefix:@"com.apple.springboard"] ||
        [lowerID hasPrefix:@"com.apple.backboardd"] ||
        [lowerID hasPrefix:@"com.apple.mediaserverd"] ||
        [lowerID hasPrefix:@"vn.com.vng.labankey"] ||
        [lowerID containsString:@"zingalo"] ||
        [lowerID containsString:@"vng.zalo"] ||
        [lowerID containsString:@".zalo"] ||
        [[MVIConfig shared] isCurrentAppIgnored]) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        MVIInstallKeyboardObservers();
    });
}
