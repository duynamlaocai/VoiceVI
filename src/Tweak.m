#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"

static BOOL gInstalled = NO;
static IMP gOrigInputVCViewDidAppear = NULL;

static void MVIAttachFloatingButton(void) {
    if ([MVIComposerBridge isAppExtension]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = [MVIComposerBridge activeHostWindow];
        if (![MVIComposerBridge isSafeHostWindow:win]) return;
        [[MVIFloatingButton shared] attachToWindowIfNeeded:win];
    });
}

static void MVIInputVC_viewDidAppear(UIInputViewController *self, SEL _cmd, BOOL animated) {
    if (gOrigInputVCViewDidAppear) {
        ((void (*)(id, SEL, BOOL))gOrigInputVCViewDidAppear)(self, _cmd, animated);
    }
    if ([self isKindOfClass:[UIInputViewController class]]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[MVIFloatingButton shared] attachToExtensionViewController:self];
        });
    }
}

static void MVIInstallExtensionHooks(void) {
    Class cls = NSClassFromString(@"UIInputViewController");
    if (!cls) return;
    Method m = class_getInstanceMethod(cls, @selector(viewDidAppear:));
    if (m) {
        gOrigInputVCViewDidAppear = method_setImplementation(m, (IMP)MVIInputVC_viewDidAppear);
    }
}

static void MVIInstallObservers(void) {
    if (gInstalled) return;
    gInstalled = YES;

    if ([MVIComposerBridge isAppExtension]) {
        MVIInstallExtensionHooks();
        return;
    }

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
        if ([MVIComposerBridge isSafeHostWindow:w]) {
            [[MVIFloatingButton shared] attachToWindowIfNeeded:w];
        }
    }];

    for (int i = 1; i <= 5; i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.8 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MVIAttachFloatingButton();
        });
    }
}

__attribute__((constructor))
static void MVITweakInit(void) {
    // Skip non-UI system daemons while allowing any UIKit app or Keyboard Extension (.appex).
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if ([bundleID hasPrefix:@"com.apple.springboard"] ||
        [bundleID hasPrefix:@"com.apple.backboardd"] ||
        [bundleID hasPrefix:@"com.apple.mediaserverd"]) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        MVIInstallObservers();
    });
}
