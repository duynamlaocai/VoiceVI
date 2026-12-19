#import <UIKit/UIKit.h>
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"

static BOOL gInstalled = NO;

static void MVIAttachFloatingButton(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = [MVIComposerBridge activeHostWindow];
        if (!win) return;
        [[MVIFloatingButton shared] attachToWindowIfNeeded:win];
    });
}

static void MVIInstallObservers(void) {
    if (gInstalled) return;
    gInstalled = YES;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

    [nc addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        MVIAttachFloatingButton();
    }];

    [nc addObserverForName:UIWindowDidBecomeKeyNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        UIWindow *w = (UIWindow *)note.object;
        if ([w isKindOfClass:[UIWindow class]] && w.windowLevel <= UIWindowLevelNormal + 50) {
            [[MVIFloatingButton shared] attachToWindowIfNeeded:w];
        }
    }];

    // Retry briefly during initial cold launch while Messenger initializes its root scene.
    for (int i = 1; i <= 5; i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.8 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MVIAttachFloatingButton();
        });
    }
}

__attribute__((constructor))
static void MVITweakInit(void) {
    // Only activate inside Facebook Messenger (safe when packaged as Sileo deb or TrollFools dylib).
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
    if (bundleID.length > 0 &&
        ![bundleID isEqualToString:@"com.facebook.Messenger"] &&
        ![bundleID hasPrefix:@"com.facebook.Messenger."]) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        MVIInstallObservers();
    });
}
