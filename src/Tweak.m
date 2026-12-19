#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"

static BOOL gInstalled = NO;
static NSMutableSet<NSString *> *gSwizzledClasses = nil;
static NSMutableDictionary<NSString *, NSValue *> *gOrigViewDidAppear = nil;
static NSMutableDictionary<NSString *, NSValue *> *gOrigViewDidLayout = nil;

static void MVIInputVC_viewDidAppear(UIInputViewController *self, SEL _cmd, BOOL animated) {
    NSString *clsName = NSStringFromClass([self class]);
    NSValue *val = gOrigViewDidAppear[clsName];
    if (val) {
        IMP orig = [val pointerValue];
        if (orig) ((void (*)(id, SEL, BOOL))orig)(self, _cmd, animated);
    }
    if ([self isKindOfClass:[UIInputViewController class]]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[MVIFloatingButton shared] attachToExtensionViewController:self];
        });
    }
}

static void MVIInputVC_viewDidLayoutSubviews(UIInputViewController *self, SEL _cmd) {
    NSString *clsName = NSStringFromClass([self class]);
    NSValue *val = gOrigViewDidLayout[clsName];
    if (val) {
        IMP orig = [val pointerValue];
        if (orig) ((void (*)(id, SEL))orig)(self, _cmd);
    }
    if ([self isKindOfClass:[UIInputViewController class]]) {
        MVIFloatingButton *btn = [MVIFloatingButton shared];
        UIView *host = self.view ?: self.inputView;
        if (host && btn.superview == host) {
            [host bringSubviewToFront:btn];
        } else if (host && !btn.superview) {
            [[MVIFloatingButton shared] attachToExtensionViewController:self];
        }
    }
}

static void MVISwizzleInputVCClass(Class cls) {
    if (!cls) return;
    NSString *clsName = NSStringFromClass(cls);
    if (!clsName || [gSwizzledClasses containsObject:clsName]) return;
    [gSwizzledClasses addObject:clsName];

    Method mAppear = class_getInstanceMethod(cls, @selector(viewDidAppear:));
    if (mAppear && method_getImplementation(mAppear) != (IMP)MVIInputVC_viewDidAppear) {
        // Only swizzle if this class actually implements viewDidAppear: or is base UIInputViewController
        if (cls == [UIInputViewController class] ||
            class_getInstanceMethod(class_getSuperclass(cls), @selector(viewDidAppear:)) != mAppear) {
            IMP orig = method_setImplementation(mAppear, (IMP)MVIInputVC_viewDidAppear);
            if (orig) gOrigViewDidAppear[clsName] = [NSValue valueWithPointer:orig];
        }
    }

    Method mLayout = class_getInstanceMethod(cls, @selector(viewDidLayoutSubviews));
    if (mLayout && method_getImplementation(mLayout) != (IMP)MVIInputVC_viewDidLayoutSubviews) {
        if (cls == [UIInputViewController class] ||
            class_getInstanceMethod(class_getSuperclass(cls), @selector(viewDidLayoutSubviews)) != mLayout) {
            IMP orig = method_setImplementation(mLayout, (IMP)MVIInputVC_viewDidLayoutSubviews);
            if (orig) gOrigViewDidLayout[clsName] = [NSValue valueWithPointer:orig];
        }
    }
}

static void MVIInstallExtensionHooks(void) {
    if (!gSwizzledClasses) gSwizzledClasses = [NSMutableSet set];
    if (!gOrigViewDidAppear) gOrigViewDidAppear = [NSMutableDictionary dictionary];
    if (!gOrigViewDidLayout) gOrigViewDidLayout = [NSMutableDictionary dictionary];

    Class baseCls = [UIInputViewController class];
    MVISwizzleInputVCClass(baseCls);

    unsigned int count = 0;
    Class *classes = objc_copyClassList(&count);
    if (classes) {
        for (unsigned int i = 0; i < count; i++) {
            Class c = classes[i];
            if (class_getSuperclass(c) == baseCls || [c isSubclassOfClass:baseCls]) {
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
        // Re-scan shortly after in case LabanKey loads Swift/ObjC keyboard classes lazily.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MVIInstallExtensionHooks();
        });
        return;
    }

    // Main LabanKey container app (for testing, downloading offline pack, configuring API/settings).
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
