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

    [nc addObserverForName:UIApplicationDidEnterBackgroundNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        [[MVIFloatingButton shared] detachForBackground];
    }];
}

static BOOL MVIIsAllowedHostProcess(void) {
    NSBundle *mainBundle = [NSBundle mainBundle];
    NSString *bundlePath = mainBundle.bundlePath ?: @"";
    if ([bundlePath hasSuffix:@".appex"] || [mainBundle objectForInfoDictionaryKey:@"NSExtension"] != nil) {
        return NO;
    }

    NSString *bundleID = mainBundle.bundleIdentifier ?: @"";
    if (bundleID.length == 0) {
        return NO;
    }
    NSString *lowerID = [bundleID lowercaseString];

    // Hard block Zalo & LabanKey
    if ([lowerID hasPrefix:@"vn.com.vng.labankey"] ||
        [lowerID containsString:@"zingalo"] ||
        [lowerID containsString:@"vng.zalo"] ||
        [lowerID containsString:@".zalo"]) {
        return NO;
    }

    // Allow all user-installed apps (/var/containers/Bundle/Application/...)
    if ([bundlePath containsString:@"/Bundle/Application/"]) {
        return YES;
    }

    // Strict allowlist for stock iOS apps (never inject into SpringBoard, InputUI,
    // Spotlight, PosterBoard, InCallService, WebContent, XPCServices, or system daemons)
    NSSet<NSString *> *allowedSystemApps = [NSSet setWithArray:@[
        @"com.apple.mobilesms",
        @"com.apple.mobilesafari",
        @"com.apple.mobilenotes",
        @"com.apple.mobilemail",
    ]];
    return [allowedSystemApps containsObject:lowerID];
}

__attribute__((constructor))
static void MVITweakInit(void) {
    // Keep dyld constructor minimal and zero-I/O so system daemons never watchdog/respring.
    if (!MVIIsAllowedHostProcess()) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        if ([[MVIConfig shared] isCurrentAppIgnored]) {
            return;
        }
        MVIInstallKeyboardObservers();
    });
}
