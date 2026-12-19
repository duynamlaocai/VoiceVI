#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"

static BOOL gInstalled = NO;
static NSMutableSet<NSString *> *gSwizzledAppear = nil;
static NSMutableSet<NSString *> *gSwizzledLayout = nil;

static BOOL MVIClassIsSubclassOf(Class cls, Class baseCls) {
    for (Class s = cls; s != Nil; s = class_getSuperclass(s)) {
        if (s == baseCls) return YES;
    }
    return NO;
}

static void MVISwizzleInputVCClass(Class cls) {
    if (!cls) return;
    NSString *clsName = NSStringFromClass(cls);
    if (!clsName) return;

    // Swizzle viewDidAppear: with per-class captured IMP (prevents super-call recursion).
    if (![gSwizzledAppear containsObject:clsName]) {
        Method mAppear = class_getInstanceMethod(cls, @selector(viewDidAppear:));
        Class superCls = class_getSuperclass(cls);
        Method superAppear = superCls ? class_getInstanceMethod(superCls, @selector(viewDidAppear:)) : NULL;
        if (mAppear && (cls == [UIInputViewController class] || mAppear != superAppear)) {
            [gSwizzledAppear addObject:clsName];
            IMP orig = method_getImplementation(mAppear);
            IMP replacement = imp_implementationWithBlock(^(UIInputViewController *vc, BOOL animated) {
                if (orig) {
                    ((void (*)(id, SEL, BOOL))orig)(vc, @selector(viewDidAppear:), animated);
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    [[MVIFloatingButton shared] attachToExtensionViewController:vc];
                });
            });
            method_setImplementation(mAppear, replacement);
        }
    }

    // Swizzle viewDidLayoutSubviews with per-class captured IMP.
    if (![gSwizzledLayout containsObject:clsName]) {
        Method mLayout = class_getInstanceMethod(cls, @selector(viewDidLayoutSubviews));
        Class superCls = class_getSuperclass(cls);
        Method superLayout = superCls ? class_getInstanceMethod(superCls, @selector(viewDidLayoutSubviews)) : NULL;
        if (mLayout && (cls == [UIInputViewController class] || mLayout != superLayout)) {
            [gSwizzledLayout addObject:clsName];
            IMP orig = method_getImplementation(mLayout);
            IMP replacement = imp_implementationWithBlock(^(UIInputViewController *vc) {
                if (orig) {
                    ((void (*)(id, SEL))orig)(vc, @selector(viewDidLayoutSubviews));
                }
                MVIFloatingButton *btn = [MVIFloatingButton shared];
                UIView *host = vc.view ?: vc.inputView;
                if (host) {
                    if (btn.superview == host) {
                        [host bringSubviewToFront:btn];
                    } else if (!btn.superview) {
                        [[MVIFloatingButton shared] attachToExtensionViewController:vc];
                    }
                }
            });
            method_setImplementation(mLayout, replacement);
        }
    }
}

static void MVIInstallExtensionHooks(void) {
    if (!gSwizzledAppear) gSwizzledAppear = [NSMutableSet set];
    if (!gSwizzledLayout) gSwizzledLayout = [NSMutableSet set];

    Class baseCls = [UIInputViewController class];
    MVISwizzleInputVCClass(baseCls);

    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    if (classes) {
        for (unsigned int i = 0; i < count; i++) {
            Class c = classes[i];
            if (c != baseCls && MVIClassIsSubclassOf(c, baseCls)) {
                MVISwizzleInputVCClass(c);
            }
        }
        free(classes);
    }
}

static void MVIAttachMainAppButton(void) {
    if ([MVIComposerBridge isAppExtension]) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = [MVIComposerBridge activeHostWindow];
        if (![MVIComposerBridge isSafeHostWindow:win]) return;
        [[MVIFloatingButton shared] attachToWindowIfNeeded:win];
    });
}

static void MVIInstallObservers(void) {
    if (gInstalled) return;
    gInstalled = YES;

    if ([MVIComposerBridge isAppExtension]) {
        MVIInstallExtensionHooks();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MVIInstallExtensionHooks();
        });
        return;
    }

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
        MVIAttachMainAppButton();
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
    for (int i = 1; i <= 4; i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(i * 0.7 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MVIAttachMainAppButton();
        });
    }
}

__attribute__((constructor))
static void MVITweakInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MVIInstallObservers();
    });
}
