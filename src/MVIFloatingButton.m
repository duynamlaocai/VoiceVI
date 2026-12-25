#import "MVIFloatingButton.h"
#import "MVIConfig.h"
#import "MVIComposerBridge.h"
#import "MVIIconView.h"
#import "MVIVoicePanel.h"

static const CGFloat kButtonSize = 48.0;

@interface MVIOverlayWindow : UIWindow
@end

@implementation MVIOverlayWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self || hit == self.rootViewController.view) {
        return nil;
    }
    return hit;
}
@end

@interface MVIFloatingButton ()
@property (nonatomic, strong) MVIOverlayWindow *overlayWindow;
@property (nonatomic, strong) MVIIconView *iconView;
@property (nonatomic, strong) UILabel *langBadge;
@property (nonatomic, strong) MVIVoicePanel *activePanel;
@property (nonatomic, weak) UIWindow *hostWindow;
@property (nonatomic, weak) UIInputViewController *extensionVC;
@property (nonatomic, assign) CGPoint dragStartCenter;
@property (nonatomic, strong) UIImpactFeedbackGenerator *haptic;
@end

@implementation MVIFloatingButton

+ (instancetype)shared {
    static MVIFloatingButton *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MVIFloatingButton alloc] initWithFrame:CGRectMake(0, 0, kButtonSize, kButtonSize)];
    });
    return instance;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.hidden = YES;
        _haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        self.backgroundColor = [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:0.92];
        self.layer.cornerRadius = kButtonSize * 0.5;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [UIColor colorWithRed:0.04 green:0.49 blue:1.0 alpha:0.70].CGColor;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.45;
        self.layer.shadowRadius = 8.0;
        self.layer.shadowOffset = CGSizeMake(0, 3);
        self.layer.zPosition = 9999.0;

        _iconView = [[MVIIconView alloc] initWithFrame:CGRectMake(9, 8, 30, 30)];
        _iconView.tintColorOverride = [UIColor colorWithRed:0.08 green:0.53 blue:1.0 alpha:1.0];
        _iconView.showTextBadge = YES;
        _iconView.useWaveStyle = NO;
        [self addSubview:_iconView];

        _langBadge = [[UILabel alloc] initWithFrame:CGRectMake(kButtonSize - 20, kButtonSize - 15, 22, 14)];
        _langBadge.backgroundColor = [UIColor colorWithRed:0.04 green:0.49 blue:1.0 alpha:1.0];
        _langBadge.textColor = UIColor.whiteColor;
        _langBadge.font = [UIFont systemFontOfSize:8.5 weight:UIFontWeightBold];
        _langBadge.textAlignment = NSTextAlignmentCenter;
        _langBadge.layer.cornerRadius = 7.0;
        _langBadge.layer.masksToBounds = YES;
        [self addSubview:_langBadge];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap)];
        [self addGestureRecognizer:tap];

        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
        lp.minimumPressDuration = 0.45;
        [self addGestureRecognizer:lp];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        [self addGestureRecognizer:pan];

        [self refreshBadge];
    }
    return self;
}

- (BOOL)isPanelOpen {
    return (self.activePanel != nil && self.activePanel.superview != nil);
}

- (void)refreshBadge {
    BOOL isEN = ([MVIConfig shared].language == MVILanguageEN);
    self.langBadge.text = isEN ? @"EN" : @"VI";
    UIColor *accent = isEN
        ? [UIColor colorWithRed:0.49 green:0.23 blue:0.93 alpha:1.0]
        : [UIColor colorWithRed:0.04 green:0.49 blue:1.0 alpha:1.0];
    self.layer.borderColor = [accent colorWithAlphaComponent:0.80].CGColor;
    self.iconView.tintColorOverride = isEN
        ? [UIColor colorWithRed:0.65 green:0.42 blue:1.0 alpha:1.0]
        : [UIColor colorWithRed:0.08 green:0.53 blue:1.0 alpha:1.0];
    self.langBadge.backgroundColor = accent;
}

- (NSArray<UIWindow *> *)allKnownWindows {
    NSMutableOrderedSet<UIWindow *> *set = [NSMutableOrderedSet orderedSet];
    @try {
        SEL allWinSel = NSSelectorFromString(@"allWindowsIncludingInternalWindows:onlyVisibleWindows:");
        if ([UIWindow respondsToSelector:allWinSel]) {
            typedef NSArray<UIWindow *> *(*AllWinFn)(id, SEL, BOOL, BOOL);
            AllWinFn fn = (AllWinFn)[UIWindow methodForSelector:allWinSel];
            NSArray<UIWindow *> *internalWins = fn([UIWindow class], allWinSel, YES, YES);
            if ([internalWins isKindOfClass:[NSArray class]]) {
                [set addObjectsFromArray:internalWins];
            }
        }
        if (UIApplication.sharedApplication.windows.count > 0) {
            [set addObjectsFromArray:UIApplication.sharedApplication.windows];
        }
        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if ([scene isKindOfClass:[UIWindowScene class]]) {
                    [set addObjectsFromArray:((UIWindowScene *)scene).windows];
                }
            }
        }
    } @catch (NSException *ignored) {}
    return set.array;
}

- (CGFloat)highestVisibleWindowLevel {
    CGFloat maxLevel = 10000005.0;
    for (UIWindow *w in [self allKnownWindows]) {
        if (w != self.overlayWindow && !w.hidden) {
            maxLevel = MAX(maxLevel, w.windowLevel);
        }
    }
    return maxLevel;
}

- (UIWindow *)activeKeyboardWindow {
    for (UIWindow *w in [self allKnownWindows]) {
        if (w == self.overlayWindow || w.hidden || w.bounds.size.height <= 0) continue;
        NSString *cls = NSStringFromClass([w class]);
        if ([cls isEqualToString:@"UIRemoteKeyboardWindow"]) {
            return w;
        }
    }
    return nil;
}

- (void)raiseOverlayAboveAllWindows {
    UIWindow *kbWin = [self activeKeyboardWindow];
    if (kbWin) {
        if (self.superview != kbWin) {
            CGPoint prevCenter = self.center;
            BOOL hadPos = (self.superview != nil);
            [self removeFromSuperview];
            [kbWin addSubview:self];
            if (hadPos) {
                self.center = prevCenter;
            } else {
                [self restoreOrPlaceDefaultPositionInWindow:kbWin];
            }
        }
        if (self.overlayWindow) {
            self.overlayWindow.hidden = YES;
        }
        self.layer.zPosition = 999999.0;
        [kbWin bringSubviewToFront:self];
        return;
    }

    if (!self.overlayWindow) return;
    CGFloat targetLevel = [self highestVisibleWindowLevel] + 1000.0;
    self.overlayWindow.windowLevel = targetLevel;
    self.overlayWindow.layer.zPosition = 999999.0;
    if (self.superview) {
        [self.superview bringSubviewToFront:self];
    }
}

- (void)ensureOverlayWindowForHost:(UIWindow *)hostWindow {
    if (!self.overlayWindow) {
        if (@available(iOS 13.0, *)) {
            if (hostWindow.windowScene) {
                self.overlayWindow = [[MVIOverlayWindow alloc] initWithWindowScene:hostWindow.windowScene];
            } else {
                self.overlayWindow = [[MVIOverlayWindow alloc] initWithFrame:hostWindow.bounds];
            }
        } else {
            self.overlayWindow = [[MVIOverlayWindow alloc] initWithFrame:hostWindow.bounds];
        }
        self.overlayWindow.backgroundColor = UIColor.clearColor;
        self.overlayWindow.opaque = NO;
        UIViewController *rootVC = [[UIViewController alloc] init];
        rootVC.view.backgroundColor = UIColor.clearColor;
        self.overlayWindow.rootViewController = rootVC;
    } else if (@available(iOS 13.0, *)) {
        if (hostWindow.windowScene && self.overlayWindow.windowScene != hostWindow.windowScene) {
            self.overlayWindow.windowScene = hostWindow.windowScene;
        }
    }
    self.overlayWindow.frame = hostWindow.bounds;
    self.overlayWindow.hidden = NO;
    [self raiseOverlayAboveAllWindows];
}

- (void)setOverlayHidden:(BOOL)hidden {
    self.hidden = hidden;
    if (hidden) {
        if (self.superview && [NSStringFromClass([self.superview class]) isEqualToString:@"UIRemoteKeyboardWindow"]) {
            [self removeFromSuperview];
        }
        if (self.overlayWindow) {
            self.overlayWindow.hidden = YES;
        }
    } else if (![self activeKeyboardWindow] && self.overlayWindow) {
        self.overlayWindow.hidden = NO;
    }
}

- (void)detachForBackground {
    self.keyboardVisible = NO;
    if (self.activePanel) {
        [self.activePanel dismissPanel];
    }
    self.hidden = YES;
    if (self.superview) {
        [self removeFromSuperview];
    }
    if (self.overlayWindow) {
        self.overlayWindow.hidden = YES;
        self.overlayWindow.rootViewController = nil;
        self.overlayWindow = nil;
    }
}

- (void)attachToWindowIfNeeded:(UIWindow *)window {
    if (![MVIComposerBridge isSafeHostWindow:window]) return;
    self.hostWindow = window;

    UIWindow *kbWin = [self activeKeyboardWindow];
    if (kbWin) {
        if (self.overlayWindow) {
            self.overlayWindow.hidden = YES;
        }
        if (self.superview != kbWin) {
            [self removeFromSuperview];
            [kbWin addSubview:self];
            [self restoreOrPlaceDefaultPositionInWindow:kbWin];
        } else {
            [kbWin bringSubviewToFront:self];
        }
        self.layer.zPosition = 999999.0;
        [self refreshBadge];
        return;
    }

    [self ensureOverlayWindowForHost:window];
    UIView *container = self.overlayWindow.rootViewController.view;
    if (self.superview != container) {
        [self removeFromSuperview];
        [container addSubview:self];
        [self restoreOrPlaceDefaultPositionInWindow:container];
    } else {
        [container bringSubviewToFront:self];
    }
    [self refreshBadge];
}

- (void)attachToExtensionViewController:(UIInputViewController *)inputVC {
    if (!inputVC) return;
    UIView *container = inputVC.view ?: inputVC.inputView;
    if (!container) return;
    self.extensionVC = inputVC;
    [MVIComposerBridge setActiveDocumentProxy:inputVC.textDocumentProxy];
    [MVIComposerBridge setExtensionHostView:container];

    if (self.superview != container) {
        [self removeFromSuperview];
        [container addSubview:self];
        CGFloat w = container.bounds.size.width > 0 ? container.bounds.size.width : 390.0;
        self.center = CGPointMake(w - kButtonSize * 0.5 - 8.0, kButtonSize * 0.5 + 36.0);
    }
    [container bringSubviewToFront:self];
    [self refreshBadge];
}

- (CGFloat)clampedMaxYInBounds:(CGRect)bounds safeBottom:(CGFloat)safeBottom {
    CGFloat maxY = bounds.size.height - MAX(safeBottom + kButtonSize * 0.5 + 12.0, kButtonSize * 0.5 + 24.0);
    return MAX(maxY, 96.0);
}

- (void)restoreOrPlaceDefaultPositionInWindow:(UIView *)container {
    MVIConfig *cfg = [MVIConfig shared];
    CGRect bounds = container.bounds;
    CGFloat safeBottom = 0.0;
    CGFloat minY = 96.0;
    if (@available(iOS 11.0, *)) {
        minY = MAX(container.safeAreaInsets.top + 56.0, 90.0);
        safeBottom = container.safeAreaInsets.bottom;
    }
    CGFloat maxY = [self clampedMaxYInBounds:bounds safeBottom:safeBottom];

    if (cfg.hasSavedFloatingPosition) {
        CGFloat x = MIN(MAX((CGFloat)cfg.floatingX, kButtonSize * 0.5 + 8.0), bounds.size.width - kButtonSize * 0.5 - 8.0);
        CGFloat y = MIN(MAX((CGFloat)cfg.floatingY, minY), maxY);
        self.center = CGPointMake(x, y);
    } else {
        CGFloat defaultY = (self.keyboardTopY > 120.0 && self.keyboardTopY < bounds.size.height - 40.0)
            ? MAX(self.keyboardTopY - kButtonSize * 0.5 - 56.0, minY)
            : MIN(bounds.size.height * 0.72, maxY);
        self.center = CGPointMake(bounds.size.width - kButtonSize * 0.5 - 10.0, defaultY);
    }
}

- (void)handleTap {
    if ([MVIComposerBridge isAppExtension]) {
        UIInputViewController *vc = self.extensionVC;
        UIView *container = vc.view ?: (vc.inputView ?: self.superview);
        if (!container) return;
        [MVIComposerBridge setActiveDocumentProxy:vc.textDocumentProxy];
        [self.haptic impactOccurred];
        if (self.activePanel && self.activePanel.superview) {
            [self.activePanel dismissPanel];
            return;
        }
        MVIVoicePanel *panel = [[MVIVoicePanel alloc] initWithFrame:container.bounds];
        __weak typeof(self) weakSelf = self;
        panel.onDismiss = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.activePanel = nil;
            self.hidden = NO;
            [self refreshBadge];
        };
        self.activePanel = panel;
        self.hidden = YES;
        [panel presentInExtensionView:container];
        return;
    }

    UIWindow *win = [MVIComposerBridge activeHostWindow] ?: self.hostWindow;
    if (![MVIComposerBridge isSafeHostWindow:win]) return;

    [self.haptic impactOccurred];
    if (self.activePanel && self.activePanel.superview) {
        [self.activePanel dismissPanel];
        return;
    }

    MVIVoicePanel *panel = [[MVIVoicePanel alloc] initWithFrame:win.bounds];
    __weak typeof(self) weakSelf = self;
    panel.onDismiss = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.activePanel = nil;
        [self setOverlayHidden:!self.keyboardVisible];
        [self refreshBadge];
    };
    self.activePanel = panel;
    self.hidden = YES;
    [panel presentInWindow:win];
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)lp {
    if (lp.state != UIGestureRecognizerStateBegan) return;
    MVIConfig *cfg = [MVIConfig shared];
    cfg.language = (cfg.language == MVILanguageVI) ? MVILanguageEN : MVILanguageVI;
    [self refreshBadge];
    [self.haptic impactOccurred];
    [MVIComposerBridge showToast:(cfg.language == MVILanguageVI ? @"Đã chuyển sang Tiếng Việt (VI)" : @"Switched to English (EN)")];
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    UIView *container = self.superview;
    if (!container) return;

    if (pan.state == UIGestureRecognizerStateBegan) {
        self.dragStartCenter = self.center;
        [self raiseOverlayAboveAllWindows];
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        CGPoint delta = [pan translationInView:container];
        self.center = CGPointMake(self.dragStartCenter.x + delta.x,
                                  self.dragStartCenter.y + delta.y);
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        CGRect bounds = container.bounds;
        CGFloat minY = 90.0;
        CGFloat safeBottom = 0.0;
        if (@available(iOS 11.0, *)) {
            minY = MAX(container.safeAreaInsets.top + 56.0, 90.0);
            safeBottom = container.safeAreaInsets.bottom;
        }
        CGFloat maxY = [self clampedMaxYInBounds:bounds safeBottom:safeBottom];
        CGFloat snapX = (self.center.x < bounds.size.width * 0.5)
            ? (kButtonSize * 0.5 + 8.0)
            : (bounds.size.width - kButtonSize * 0.5 - 8.0);
        CGFloat snapY = MIN(MAX(self.center.y, minY), maxY);

        [UIView animateWithDuration:0.24
                              delay:0
             usingSpringWithDamping:0.82
              initialSpringVelocity:0.4
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            self.center = CGPointMake(snapX, snapY);
        } completion:^(BOOL finished) {
            MVIConfig *cfg = [MVIConfig shared];
            cfg.floatingX = snapX;
            cfg.floatingY = snapY;
            cfg.hasSavedFloatingPosition = YES;
        }];
    }
}

@end
