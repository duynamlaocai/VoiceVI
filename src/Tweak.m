#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"

static BOOL gInstalled = NO;

@interface UIInputViewController (MVIVoiceHooks)
- (void)mvi_viewDidAppear:(BOOL)animated;
- (void)mvi_viewDidLayoutSubviews;
@end

@implementation UIInputViewController (MVIVoiceHooks)

- (void)mvi_viewDidAppear:(BOOL)animated {
    [self mvi_viewDidAppear:animated];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[MVIFloatingButton shared] attachToExtensionViewController:self];
    });
}

- (void)mvi_viewDidLayoutSubviews {
    [self mvi_viewDidLayoutSubviews];
    MVIFloatingButton *btn = [MVIFloatingButton shared];
    UIView *host = self.view ?: self.inputView;
    if (host) {
        if (btn.superview == host) {
            [host bringSubviewToFront:btn];
        } else if (!btn.superview) {
            [[MVIFloatingButton shared] attachToExtensionViewController:self];
        }
    }
}

@end

static void MVIExchangeSelector(Class cls, SEL origSel, SEL swizzledSel) {
    if (!cls) return;
    Method origMethod = class_getInstanceMethod(cls, origSel);
    Method swizMethod = class_getInstanceMethod(cls, swizzledSel);
    if (!origMethod || !swizMethod) return;

    BOOL added = class_addMethod(cls,
                                 origSel,
                                 method_getImplementation(swizMethod),
                                 method_getTypeEncoding(swizMethod));
    if (added) {
        class_replaceMethod(cls,
                            swizzledSel,
                            method_getImplementation(origMethod),
                            method_getTypeEncoding(origMethod));
    } else {
        method_exchangeImplementations(origMethod, swizMethod);
    }
}

static void MVIInstallExtensionHooks(void) {
    if (gInstalled) return;
    gInstalled = YES;

    // Hook pure UIKit UIInputViewController (never touch Swift subclasses directly)
    Class target = [UIInputViewController class];
    MVIExchangeSelector(target, @selector(viewDidAppear:), @selector(mvi_viewDidAppear:));
    MVIExchangeSelector(target, @selector(viewDidLayoutSubviews), @selector(mvi_viewDidLayoutSubviews));
}

__attribute__((constructor))
static void MVITweakInit(void) {
    if (![MVIComposerBridge isAppExtension]) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            MVIInstallExtensionHooks();
        } @catch (NSException *ignored) {}
    });
}
