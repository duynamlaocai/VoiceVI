#import "MVIVoicePanel.h"
#import "MVIConfig.h"
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"
#import "MVIIconView.h"
#import "MVISpeechEngine.h"
#import "MVIOfflinePackManager.h"
#import "MVIHabitMemory.h"
#import "MVISettingsViewController.h"
#import "MVIWaveformView.h"

@interface MVIVoicePanel () <MVISpeechEngineDelegate, UIGestureRecognizerDelegate, UITextFieldDelegate>

@property (nonatomic, strong) MVISpeechEngine *engine;

@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) UIView *sheetView;
@property (nonatomic, strong) UIView *handleView;

@property (nonatomic, strong) UIButton *langVIButton;
@property (nonatomic, strong) UIButton *langENButton;
@property (nonatomic, strong) UIButton *smartPunctButton;
@property (nonatomic, strong) UIButton *aiChatButton;
@property (nonatomic, strong) UIButton *settingsButton;
@property (nonatomic, strong) UIButton *closeButton;

@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *timerLabel;
@property (nonatomic, strong) UIScrollView *habitScrollView;
@property (nonatomic, strong) NSMutableArray<UIView *> *hiddenExtensionSiblings;

@property (nonatomic, strong) UIView *transcriptContainer;
@property (nonatomic, strong) UIScrollView *transcriptScrollView;
@property (nonatomic, strong) UILabel *transcriptLabel;
@property (nonatomic, strong) UILabel *placeholderLabel;
@property (nonatomic, strong) UIButton *clearButton;
@property (nonatomic, strong) UIButton *btnCopy;
@property (nonatomic, strong) UIButton *insertButton;
@property (nonatomic, strong) UIView *aiInputBar;
@property (nonatomic, strong) UITextField *aiTextField;
@property (nonatomic, strong) UIButton *aiSendButton;
@property (nonatomic, assign) CGFloat aiKeyboardLift;

@property (nonatomic, strong) UIView *audioActionRow;
@property (nonatomic, strong) UIButton *playAudioButton;
@property (nonatomic, strong) UIButton *sendAudioButton;
@property (nonatomic, strong) UIButton *shareAudioButton;

@property (nonatomic, strong) MVIWaveformView *waveformView;
@property (nonatomic, strong) UIView *pulseRingView;
@property (nonatomic, strong) UIButton *micButton;
@property (nonatomic, strong) MVIIconView *micIcon;

@property (nonatomic, strong) UIView *segmentTrack;
@property (nonatomic, strong) UIView *segmentThumb;
@property (nonatomic, strong) UIButton *audioModeButton;
@property (nonatomic, strong) UIButton *textModeButton;

@property (nonatomic, assign) BOOL isHoldSession;
@property (nonatomic, assign) BOOL holdThresholdReached;
@property (nonatomic, assign) BOOL isAnimatingOut;
@property (nonatomic, assign) CFTimeInterval pressDownTime;
@property (nonatomic, strong) UIImpactFeedbackGenerator *haptic;
@property (nonatomic, copy) NSString *pendingInsertText;
@property (nonatomic, strong) UIWindow *panelWindow;
@property (nonatomic, weak) UIWindow *originHostWindow;

@end

static UIColor *MVIColorHex(uint32_t hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                           green:((hex >> 8) & 0xFF) / 255.0
                            blue:(hex & 0xFF) / 255.0
                           alpha:alpha];
}

@implementation MVIVoicePanel

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _engine = [[MVISpeechEngine alloc] init];
        _engine.delegate = self;
        _haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [self buildUI];
        [self refreshControlsFromConfigAnimated:NO];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleAIKeyboardChange:) name:UIKeyboardWillChangeFrameNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleAIKeyboardHide:) name:UIKeyboardWillHideNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildUI {
    self.backgroundColor = UIColor.clearColor;

    // Dim backdrop
    self.backdropView = [[UIView alloc] initWithFrame:self.bounds];
    self.backdropView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.42];
    self.backdropView.alpha = 0.0;
    UITapGestureRecognizer *bgTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleBackdropTap)];
    [self.backdropView addGestureRecognizer:bgTap];
    [self addSubview:self.backdropView];

    // Dark bottom sheet matching screenshot
    self.sheetView = [[UIView alloc] init];
    self.sheetView.backgroundColor = MVIColorHex(0x141416, 1.0);
    self.sheetView.layer.cornerRadius = 24.0;
    if (@available(iOS 11.0, *)) {
        self.sheetView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    }
    self.sheetView.layer.borderWidth = 0.5;
    self.sheetView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.09].CGColor;
    [self addSubview:self.sheetView];

    // Drag handle (hidden)
    self.handleView = [[UIView alloc] init];
    self.handleView.hidden = YES;
    [self.sheetView addSubview:self.handleView];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleSheetPan:)];
    pan.cancelsTouchesInView = NO;
    pan.delaysTouchesBegan = NO;
    pan.delegate = self;
    [self.sheetView addGestureRecognizer:pan];

    // Top control pills: VI | EN | Dấu | Hỏi AI | Gear | Close
    self.langVIButton = [self makePillButton:@"VI" action:@selector(didTapVI)];
    self.langENButton = [self makePillButton:@"EN" action:@selector(didTapEN)];
    self.smartPunctButton = [self makePillButton:@"Dấu tự động" action:@selector(didTapSmartPunct)];
    self.smartPunctButton.hidden = YES;
    self.aiChatButton = [self makePillButton:@"Hỏi AI" action:@selector(didTapAIChat)];
    self.aiChatButton.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.aiChatButton.titleLabel.minimumScaleFactor = 0.78;
    [self.sheetView addSubview:self.langVIButton];
    [self.sheetView addSubview:self.langENButton];
    [self.sheetView addSubview:self.smartPunctButton];
    [self.sheetView addSubview:self.aiChatButton];

    self.settingsButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.settingsButton.tintColor = [UIColor colorWithWhite:0.82 alpha:1.0];
    if (@available(iOS 13.0, *)) {
        [self.settingsButton setImage:[UIImage systemImageNamed:@"gearshape"] forState:UIControlStateNormal];
    } else {
        [self.settingsButton setTitle:@"*" forState:UIControlStateNormal];
    }
    [self.settingsButton addTarget:self action:@selector(didTapSettings) forControlEvents:UIControlEventTouchUpInside];
    [self.sheetView addSubview:self.settingsButton];

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeButton.hidden = YES;
    [self.sheetView addSubview:self.closeButton];

    // Top-bar status + timer (placed in the top gap between "Dấu tự động" and gear icon)
    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.text = @"";
    self.statusLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    self.statusLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.adjustsFontSizeToFitWidth = YES;
    self.statusLabel.minimumScaleFactor = 0.75;
    self.statusLabel.numberOfLines = 1;
    self.statusLabel.hidden = YES;
    [self.sheetView addSubview:self.statusLabel];

    self.timerLabel = [[UILabel alloc] init];
    self.timerLabel.text = @"";
    self.timerLabel.textColor = MVIColorHex(0x64A8FF, 1.0);
    self.timerLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightBold];
    self.timerLabel.textAlignment = NSTextAlignmentCenter;
    self.timerLabel.hidden = YES;
    [self.sheetView addSubview:self.timerLabel];

    // Live transcript box
    self.transcriptContainer = [[UIView alloc] init];
    self.transcriptContainer.backgroundColor = MVIColorHex(0x1E1E22, 1.0);
    self.transcriptContainer.layer.cornerRadius = 14.0;
    self.transcriptContainer.layer.borderWidth = 0.5;
    self.transcriptContainer.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.08].CGColor;
    [self.sheetView addSubview:self.transcriptContainer];

    self.habitScrollView = [[UIScrollView alloc] init];
    self.habitScrollView.showsHorizontalScrollIndicator = NO;
    self.habitScrollView.alwaysBounceHorizontal = YES;
    [self.sheetView addSubview:self.habitScrollView];

    self.transcriptScrollView = [[UIScrollView alloc] init];
    self.transcriptScrollView.showsVerticalScrollIndicator = YES;
    self.transcriptScrollView.alwaysBounceVertical = NO;
    [self.transcriptContainer addSubview:self.transcriptScrollView];

    self.transcriptLabel = [[UILabel alloc] init];
    self.transcriptLabel.textColor = UIColor.whiteColor;
    self.transcriptLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightRegular];
    self.transcriptLabel.numberOfLines = 0;
    [self.transcriptScrollView addSubview:self.transcriptLabel];

    self.placeholderLabel = [[UILabel alloc] init];
    self.placeholderLabel.text = @"";
    self.placeholderLabel.hidden = YES;
    [self.transcriptContainer addSubview:self.placeholderLabel];

    self.clearButton = [self makeMiniActionButton:@"Xóa" color:[UIColor colorWithWhite:0.70 alpha:1.0] action:@selector(didTapClear)];
    self.clearButton.hidden = YES;
    self.btnCopy = [self makeMiniActionButton:@"Sao chép" color:[UIColor colorWithWhite:0.86 alpha:1.0] action:@selector(didTapCopy)];
    self.btnCopy.hidden = YES;
    self.insertButton = [self makeMiniActionButton:@"Chèn vào chat" color:MVIColorHex(0x3B9EFF, 1.0) action:@selector(didTapInsert)];
    self.insertButton.hidden = YES;
    [self.transcriptContainer addSubview:self.clearButton];
    [self.transcriptContainer addSubview:self.btnCopy];
    [self.transcriptContainer addSubview:self.insertButton];

    // Direct text input bar inside transcript box when Hỏi AI mode is ON
    self.aiInputBar = [[UIView alloc] init];
    self.aiInputBar.backgroundColor = MVIColorHex(0x141418, 1.0);
    self.aiInputBar.layer.cornerRadius = 10.0;
    self.aiInputBar.layer.borderWidth = 0.8;
    self.aiInputBar.layer.borderColor = MVIColorHex(0x7C3AED, 0.55).CGColor;
    self.aiInputBar.hidden = YES;
    [self.transcriptContainer addSubview:self.aiInputBar];

    self.aiTextField = [[UITextField alloc] init];
    self.aiTextField.textColor = UIColor.whiteColor;
    self.aiTextField.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
    self.aiTextField.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"Nhập câu hỏi cho AI..."
            attributes:@{ NSForegroundColorAttributeName: [UIColor colorWithWhite:0.50 alpha:1.0] }];
    self.aiTextField.returnKeyType = UIReturnKeySend;
    self.aiTextField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.aiTextField.delegate = self;
    [self.aiInputBar addSubview:self.aiTextField];

    self.aiSendButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.aiSendButton setTitle:@"Gửi" forState:UIControlStateNormal];
    [self.aiSendButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.aiSendButton.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    self.aiSendButton.backgroundColor = MVIColorHex(0x7C3AED, 1.0);
    self.aiSendButton.layer.cornerRadius = 8.0;
    [self.aiSendButton addTarget:self action:@selector(didTapAISend) forControlEvents:UIControlEventTouchUpInside];
    [self.aiInputBar addSubview:self.aiSendButton];

    // Audio mode action row (Play / Share voice note)
    self.audioActionRow = [[UIView alloc] init];
    self.audioActionRow.hidden = YES;
    [self.sheetView addSubview:self.audioActionRow];

    self.playAudioButton = [self makePillButton:@"Nghe lại" action:@selector(didTapPlayAudio)];
    self.sendAudioButton = [self makePillButton:@"Gửi ngay" action:@selector(didTapSendAudioNow)];
    self.sendAudioButton.backgroundColor = MVIColorHex(0x0A7CFF, 1.0);
    [self.sendAudioButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.shareAudioButton = [self makePillButton:@"Chia sẻ .m4a" action:@selector(didTapShareAudio)];
    for (UIButton *b in @[self.playAudioButton, self.sendAudioButton, self.shareAudioButton]) {
        b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.78;
    }
    [self.audioActionRow addSubview:self.playAudioButton];
    [self.audioActionRow addSubview:self.sendAudioButton];
    [self.audioActionRow addSubview:self.shareAudioButton];

    // Wide reactive waveform behind the mic button
    self.waveformView = [[MVIWaveformView alloc] initWithFrame:CGRectZero];
    [self.sheetView addSubview:self.waveformView];

    // Pulsing ring + main blue mic button (tap OR press-and-hold)
    self.pulseRingView = [[UIView alloc] init];
    self.pulseRingView.backgroundColor = MVIColorHex(0xFF4F6E, 0.24);
    self.pulseRingView.layer.borderWidth = 1.8;
    self.pulseRingView.layer.borderColor = MVIColorHex(0xFF9E3D, 0.75).CGColor;
    self.pulseRingView.userInteractionEnabled = NO;
    self.pulseRingView.alpha = 0.0;
    [self.sheetView addSubview:self.pulseRingView];

    self.micButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.micButton.backgroundColor = MVIColorHex(0x0A7CFF, 1.0);
    self.micButton.layer.shadowColor = MVIColorHex(0x0A7CFF, 1.0).CGColor;
    self.micButton.layer.shadowOpacity = 0.45;
    self.micButton.layer.shadowRadius = 14.0;
    self.micButton.layer.shadowOffset = CGSizeMake(0, 4);
    [self.micButton addTarget:self action:@selector(micTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.micButton addTarget:self action:@selector(micTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.sheetView addSubview:self.micButton];

    self.micIcon = [[MVIIconView alloc] initWithFrame:CGRectZero];
    self.micIcon.tintColorOverride = UIColor.whiteColor;
    self.micIcon.showTextBadge = YES;
    self.micIcon.useWaveStyle = NO;
    [self.micButton addSubview:self.micIcon];

    // Segmented mode toggle matching screenshot: "Gửi bản ghi âm" | "Gửi dạng văn bản"
    self.segmentTrack = [[UIView alloc] init];
    self.segmentTrack.backgroundColor = MVIColorHex(0x2F2F33, 1.0);
    [self.sheetView addSubview:self.segmentTrack];

    self.segmentThumb = [[UIView alloc] init];
    self.segmentThumb.backgroundColor = MVIColorHex(0x050507, 1.0);
    [self.segmentTrack addSubview:self.segmentThumb];

    self.audioModeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.audioModeButton setTitle:@"Gửi bản ghi âm" forState:UIControlStateNormal];
    self.audioModeButton.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    [self.audioModeButton addTarget:self action:@selector(didTapAudioMode) forControlEvents:UIControlEventTouchUpInside];
    [self.segmentTrack addSubview:self.audioModeButton];

    self.textModeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.textModeButton setTitle:@"Gửi dạng văn bản" forState:UIControlStateNormal];
    self.textModeButton.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    [self.textModeButton addTarget:self action:@selector(didTapTextMode) forControlEvents:UIControlEventTouchUpInside];
    [self.segmentTrack addSubview:self.textModeButton];
}

- (UIButton *)makePillButton:(NSString *)title action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    b.backgroundColor = MVIColorHex(0x27272B, 1.0);
    [b setTitleColor:[UIColor colorWithWhite:0.82 alpha:1.0] forState:UIControlStateNormal];
    b.layer.cornerRadius = 14.0;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UIButton *)makeMiniActionButton:(NSString *)title color:(UIColor *)color action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:color forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.backdropView.frame = self.bounds;

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat safeBottom = [MVIComposerBridge isAppExtension] ? 0.0 : 20.0;
    if (![MVIComposerBridge isAppExtension]) {
        if (@available(iOS 11.0, *)) {
            safeBottom = MAX(self.safeAreaInsets.bottom, 16.0);
        }
    }

    CGFloat sheetH = 404.0 + safeBottom;
    if ([MVIComposerBridge isAppExtension]) {
        sheetH = h;
    } else if (sheetH > h * 0.85) {
        sheetH = h * 0.85;
    }
    if (!self.isAnimatingOut) {
        self.sheetView.frame = CGRectMake(0, MAX(20.0, h - sheetH - self.aiKeyboardLift), w, sheetH);
    }

    BOOL compact = [MVIComposerBridge isAppExtension] || (sheetH <= 400.0);
    if (compact) {
        self.handleView.hidden = YES;
        CGFloat topY = 8.0;
        self.langVIButton.frame = CGRectMake(12, topY, 42, 26);
        self.langENButton.frame = CGRectMake(58, topY, 42, 26);
        self.smartPunctButton.frame = CGRectZero;
        self.smartPunctButton.hidden = YES;
        self.closeButton.frame = CGRectMake(w - 40, topY - 2, 30, 30);
        self.settingsButton.frame = CGRectMake(w - 74, topY - 2, 30, 30);
        self.aiChatButton.frame = CGRectMake(CGRectGetMinX(self.settingsButton.frame) - 62.0, topY, 56, 26);

        self.statusLabel.frame = CGRectMake(14, 37, w - 28, 18);
        self.timerLabel.frame = CGRectMake(w - 64, 37, 50, 18);

        BOOL showHabits = [MVIConfig shared].habitMemoryEnabled && ([MVIConfig shared].mode == MVIModeText);
        self.habitScrollView.hidden = !showHabits;
        self.habitScrollView.frame = CGRectMake(12, 57, w - 24, showHabits ? 24 : 0);

        CGFloat boxY = showHabits ? 84.0 : 59.0;
        CGFloat segH = 32.0;
        CGFloat segY = sheetH - safeBottom - segH - 6.0;
        CGFloat micSize = 54.0;
        CGFloat micCenterY = segY - micSize * 0.5 - 8.0;
        CGFloat boxH = MAX(48.0, (micCenterY - micSize * 0.5 - 6.0) - boxY);

        self.transcriptContainer.frame = CGRectMake(12, boxY, w - 24, boxH);
        self.transcriptScrollView.frame = CGRectMake(0, 0, self.transcriptContainer.bounds.size.width, MAX(20.0, boxH - 28.0));
        [self layoutTranscriptLabel];
        self.placeholderLabel.frame = CGRectMake(10, 8, self.transcriptContainer.bounds.size.width - 20, 32);

        CGFloat btnY = boxH - 26.0;
        self.clearButton.frame = CGRectMake(10, btnY, 44, 22);
        self.insertButton.frame = CGRectMake(self.transcriptContainer.bounds.size.width - 102, btnY, 92, 22);
        self.btnCopy.frame = CGRectMake(CGRectGetMinX(self.insertButton.frame) - 70, btnY, 64, 22);

        self.audioActionRow.frame = CGRectMake(12, boxY + 12, w - 24, 36);
        CGFloat halfW = (self.audioActionRow.bounds.size.width - 10) * 0.5;
        self.playAudioButton.frame = CGRectMake(0, 0, halfW, 34);
        self.playAudioButton.layer.cornerRadius = 17.0;
        self.shareAudioButton.frame = CGRectMake(halfW + 10, 0, halfW, 34);
        self.shareAudioButton.layer.cornerRadius = 17.0;

        CGFloat micCenterX = w * 0.5;
        self.micButton.frame = CGRectMake(micCenterX - micSize * 0.5, micCenterY - micSize * 0.5, micSize, micSize);
        self.micButton.layer.cornerRadius = micSize * 0.5;
        CGFloat ringSize = micSize + 18.0;
        self.pulseRingView.frame = CGRectMake(micCenterX - ringSize * 0.5, micCenterY - ringSize * 0.5, ringSize, ringSize);
        self.pulseRingView.layer.cornerRadius = ringSize * 0.5;
        CGFloat iconSize = 30.0;
        self.micIcon.frame = CGRectMake((micSize - iconSize) * 0.5, (micSize - iconSize) * 0.5, iconSize, iconSize);

        CGFloat segW = MIN(w - 32.0, 300.0);
        CGFloat segX = (w - segW) * 0.5;
        self.segmentTrack.frame = CGRectMake(segX, segY, segW, segH);
        self.segmentTrack.layer.cornerRadius = segH * 0.5;
        CGFloat itemW = (segW - 6.0) * 0.5;
        self.audioModeButton.frame = CGRectMake(3.0, 3.0, itemW, segH - 6.0);
        self.textModeButton.frame = CGRectMake(3.0 + itemW, 3.0, itemW, segH - 6.0);
        self.segmentThumb.layer.cornerRadius = (segH - 6.0) * 0.5;
        BOOL isText = ([MVIConfig shared].mode == MVIModeText);
        self.segmentThumb.frame = isText ? self.textModeButton.frame : self.audioModeButton.frame;
        return;
    }

    self.handleView.hidden = YES;

    // Top row pushed up near top edge: VI | EN  ... status/timer ...  Hỏi AI | Gear
    CGFloat topY = 12.0;
    self.langVIButton.frame = CGRectMake(16, topY, 44, 28);
    self.langENButton.frame = CGRectMake(66, topY, 44, 28);
    self.smartPunctButton.frame = CGRectZero;
    self.smartPunctButton.hidden = YES;
    self.settingsButton.frame = CGRectMake(w - 46, topY - 2, 32, 32);
    self.aiChatButton.frame = CGRectMake(CGRectGetMinX(self.settingsButton.frame) - 64.0, topY, 58, 28);

    // Status + Timer inside the center gap between EN and Hỏi AI
    CGFloat statusX = CGRectGetMaxX(self.langENButton.frame) + 6.0;
    CGFloat statusW = MAX(40.0, CGRectGetMinX(self.aiChatButton.frame) - statusX - 6.0);
    self.statusLabel.frame = CGRectMake(statusX, topY - 2, statusW, 16);
    self.timerLabel.frame = CGRectMake(statusX, topY + 14, statusW, 15);

    self.habitScrollView.hidden = YES;
    self.habitScrollView.frame = CGRectZero;

    // Transcript box expanded upward (48 -> 216 = 168pt tall)
    CGFloat boxY = 48.0;
    CGFloat boxH = 168.0;
    BOOL showAIInput = [MVIConfig shared].aiChatMode && ([MVIConfig shared].mode == MVIModeText);
    self.transcriptContainer.frame = CGRectMake(16, boxY, w - 32, boxH);
    CGFloat tcW = self.transcriptContainer.bounds.size.width;

    if (showAIInput) {
        self.aiInputBar.hidden = NO;
        self.aiInputBar.frame = CGRectMake(8, boxH - 40.0, tcW - 16.0, 34.0);
        self.aiSendButton.frame = CGRectMake(self.aiInputBar.bounds.size.width - 52.0, 3.0, 48.0, 28.0);
        self.aiTextField.frame = CGRectMake(10.0, 2.0, CGRectGetMinX(self.aiSendButton.frame) - 14.0, 30.0);

        CGFloat btnY = boxH - 66.0;
        self.clearButton.frame = CGRectMake(12, btnY, 46, 22);
        self.insertButton.frame = CGRectMake(tcW - 108, btnY, 96, 22);
        self.btnCopy.frame = CGRectMake(CGRectGetMinX(self.insertButton.frame) - 74, btnY, 68, 22);
        self.transcriptScrollView.frame = CGRectMake(0, 0, tcW, MAX(20.0, btnY - 2.0));
    } else {
        self.aiInputBar.hidden = YES;
        self.aiInputBar.frame = CGRectZero;
        self.transcriptScrollView.frame = CGRectMake(0, 0, tcW, MAX(20.0, boxH - 8.0));
        CGFloat btnY = boxH - 30.0;
        self.clearButton.frame = CGRectMake(12, btnY, 46, 24);
        self.insertButton.frame = CGRectMake(tcW - 108, btnY, 96, 24);
        self.btnCopy.frame = CGRectMake(CGRectGetMinX(self.insertButton.frame) - 74, btnY, 68, 24);
    }
    [self layoutTranscriptLabel];

    self.audioActionRow.frame = CGRectMake(16, boxY + 26, w - 32, 40);
    CGFloat thirdW = (self.audioActionRow.bounds.size.width - 16.0) / 3.0;
    self.playAudioButton.frame = CGRectMake(0, 0, thirdW, 38);
    self.playAudioButton.layer.cornerRadius = 19.0;
    self.sendAudioButton.frame = CGRectMake(thirdW + 8.0, 0, thirdW, 38);
    self.sendAudioButton.layer.cornerRadius = 19.0;
    self.shareAudioButton.frame = CGRectMake((thirdW + 8.0) * 2.0, 0, thirdW, 38);
    self.shareAudioButton.layer.cornerRadius = 19.0;

    // Big blue mic button (use bounds+center so scale transform never distorts circle into oval)
    CGFloat micSize = 86.0;
    CGFloat micCenterX = w * 0.5;
    CGFloat micCenterY = 278.0;
    self.waveformView.frame = CGRectMake(0, micCenterY - 46.0, w, 92.0);
    self.micButton.bounds = CGRectMake(0, 0, micSize, micSize);
    self.micButton.center = CGPointMake(micCenterX, micCenterY);
    self.micButton.layer.cornerRadius = micSize * 0.5;

    CGFloat ringSize = micSize + 24.0;
    self.pulseRingView.bounds = CGRectMake(0, 0, ringSize, ringSize);
    self.pulseRingView.center = CGPointMake(micCenterX, micCenterY);
    self.pulseRingView.layer.cornerRadius = ringSize * 0.5;

    CGFloat iconSize = 62.0;
    self.micIcon.bounds = CGRectMake(0, 0, iconSize, iconSize);
    self.micIcon.center = CGPointMake(micSize * 0.5, micSize * 0.5);

    // Bottom segmented toggle
    CGFloat segW = MIN(w - 40.0, 324.0);
    CGFloat segH = 42.0;
    CGFloat segX = (w - segW) * 0.5;
    CGFloat segY = sheetH - safeBottom - segH - 12.0;
    self.segmentTrack.frame = CGRectMake(segX, segY, segW, segH);
    self.segmentTrack.layer.cornerRadius = segH * 0.5;

    CGFloat itemW = (segW - 6.0) * 0.5;
    self.audioModeButton.frame = CGRectMake(3.0, 3.0, itemW, segH - 6.0);
    self.textModeButton.frame = CGRectMake(3.0 + itemW, 3.0, itemW, segH - 6.0);
    self.segmentThumb.layer.cornerRadius = (segH - 6.0) * 0.5;

    BOOL isText = ([MVIConfig shared].mode == MVIModeText);
    self.segmentThumb.frame = isText ? self.textModeButton.frame : self.audioModeButton.frame;
}

- (void)reloadHabitChips {
    for (UIView *sub in self.habitScrollView.subviews) {
        [sub removeFromSuperview];
    }
    if (![MVIConfig shared].habitMemoryEnabled) {
        self.habitScrollView.contentSize = CGSizeZero;
        return;
    }

    NSArray<NSString *> *phrases = [[MVIHabitMemory shared] topSuggestedPhrases:8];
    CGFloat x = 0.0;
    for (NSString *phrase in phrases) {
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        [chip setTitle:phrase forState:UIControlStateNormal];
        [chip setTitleColor:[UIColor colorWithWhite:0.90 alpha:1.0] forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
        chip.backgroundColor = MVIColorHex(0x27272B, 1.0);
        chip.layer.cornerRadius = 12.0;
        chip.layer.borderWidth = 0.5;
        chip.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;
        chip.contentEdgeInsets = UIEdgeInsetsMake(4, 10, 4, 10);
        CGSize fit = [chip sizeThatFits:CGSizeMake(220, 26)];
        CGFloat w = MIN(MAX(fit.width, 48.0), 210.0);
        chip.frame = CGRectMake(x, 1, w, 26);
        [chip addTarget:self action:@selector(didTapHabitChip:) forControlEvents:UIControlEventTouchUpInside];
        [self.habitScrollView addSubview:chip];
        x += w + 6.0;
    }
    self.habitScrollView.contentSize = CGSizeMake(MAX(x, 0.0), 28.0);
}

- (void)layoutTranscriptLabel {
    CGFloat w = MAX(self.transcriptScrollView.bounds.size.width - 20.0, 40.0);
    CGSize fit = [self.transcriptLabel sizeThatFits:CGSizeMake(w, 10000.0)];
    self.transcriptLabel.frame = CGRectMake(10.0, 8.0, w, MAX(fit.height, 20.0));
    self.transcriptScrollView.contentSize = CGSizeMake(self.transcriptScrollView.bounds.size.width, MAX(fit.height + 16.0, self.transcriptScrollView.bounds.size.height));
}

- (void)updateTranscriptText:(NSString *)text {
    self.transcriptLabel.text = text ?: @"";
    self.placeholderLabel.hidden = (self.transcriptLabel.text.length > 0);
    [self layoutTranscriptLabel];
    CGFloat maxOffset = MAX(0.0, self.transcriptScrollView.contentSize.height - self.transcriptScrollView.bounds.size.height);
    if (maxOffset > 0.0) {
        [self.transcriptScrollView setContentOffset:CGPointMake(0, maxOffset) animated:NO];
    }
}

- (void)didTapHabitChip:(UIButton *)sender {
    NSString *phrase = sender.currentTitle;
    if (phrase.length == 0) return;
    [self.haptic impactOccurred];
    NSString *cur = self.transcriptLabel.text ?: @"";
    if (cur.length > 0 && ![[NSCharacterSet whitespaceAndNewlineCharacterSet]
                           characterIsMember:[cur characterAtIndex:cur.length - 1]]) {
        cur = [cur stringByAppendingString:@" "];
    }
    [self updateTranscriptText:[cur stringByAppendingString:phrase]];
}

#pragma mark - Present / Dismiss

- (UIViewController *)panelPresenterVC {
    UIViewController *vc = self.panelWindow.rootViewController ?: [MVIComposerBridge topViewController];
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    return vc;
}

- (void)presentInWindow:(UIWindow *)window {
    self.isAnimatingOut = NO;
    self.originHostWindow = window;
    // Save active composer BEFORE hiding keyboard so insertText knows where to type.
    [MVIComposerBridge rememberCurrentInputExcluding:self];
    if ([MVIConfig shared].autoHideKeyboard) {
        [MVIComposerBridge dismissKeyboardInWindow:window];
    }

    // Present in our own dedicated UIWindow so apps with custom UIWindow hitTest
    // (such as Telegram's WindowHost) cannot steal or bypass touches on the panel.
    UIWindow *pw = nil;
    if (@available(iOS 13.0, *)) {
        if (window.windowScene) {
            pw = [[UIWindow alloc] initWithWindowScene:window.windowScene];
        } else {
            pw = [[UIWindow alloc] initWithFrame:window.bounds];
        }
    } else {
        pw = [[UIWindow alloc] initWithFrame:window.bounds];
    }
    pw.frame = window.bounds;
    pw.backgroundColor = UIColor.clearColor;
    pw.opaque = NO;
    pw.windowLevel = UIWindowLevelAlert + 50.0;
    UIViewController *rootVC = [[UIViewController alloc] init];
    rootVC.view.backgroundColor = UIColor.clearColor;
    pw.rootViewController = rootVC;
    self.panelWindow = pw;

    self.frame = rootVC.view.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [rootVC.view addSubview:self];
    [pw makeKeyAndVisible];
    [self reloadHabitChips];
    [self layoutIfNeeded];

    CGFloat h = self.sheetView.bounds.size.height;
    self.sheetView.transform = CGAffineTransformMakeTranslation(0, h);
    self.backdropView.alpha = 0.0;

    [UIView animateWithDuration:0.28
                          delay:0
         usingSpringWithDamping:0.88
          initialSpringVelocity:0.6
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.sheetView.transform = CGAffineTransformIdentity;
        self.backdropView.alpha = 1.0;
    } completion:nil];
}

- (void)presentInExtensionView:(UIView *)containerView {
    if (!containerView) return;
    self.isAnimatingOut = NO;
    [MVIComposerBridge setExtensionHostView:containerView];

    self.hiddenExtensionSiblings = [NSMutableArray array];
    for (UIView *sub in containerView.subviews) {
        if (sub != self && !sub.hidden) {
            [self.hiddenExtensionSiblings addObject:sub];
            sub.hidden = YES;
        }
    }

    self.frame = containerView.bounds;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.backdropView.backgroundColor = UIColor.clearColor;
    [containerView addSubview:self];
    [self reloadHabitChips];
    [self layoutIfNeeded];

    CGFloat h = self.sheetView.bounds.size.height;
    self.sheetView.transform = CGAffineTransformMakeTranslation(0, h);
    [UIView animateWithDuration:0.24 animations:^{
        self.sheetView.transform = CGAffineTransformIdentity;
    }];
}

- (void)dismissPanel {
    if (self.isAnimatingOut) return;
    self.isAnimatingOut = YES;
    if (self.engine.state != MVIStateIdle) {
        [self.engine cancel];
    }

    for (UIView *sub in self.hiddenExtensionSiblings) {
        sub.hidden = NO;
    }
    [self.hiddenExtensionSiblings removeAllObjects];

    CGFloat h = self.sheetView.bounds.size.height;
    [UIView animateWithDuration:0.22
                          delay:0
                        options:UIViewAnimationOptionCurveEaseIn
                     animations:^{
        self.sheetView.transform = CGAffineTransformMakeTranslation(0, h + 20);
        self.backdropView.alpha = 0.0;
    } completion:^(BOOL finished) {
        [MVIComposerBridge clearRememberedInput];
        [self removeFromSuperview];
        if (self.panelWindow) {
            self.panelWindow.hidden = YES;
            self.panelWindow.rootViewController = nil;
            self.panelWindow = nil;
        }
        if (self.originHostWindow && !self.originHostWindow.hidden) {
            [self.originHostWindow makeKeyWindow];
        }
        if (self.onDismiss) self.onDismiss();
    }];
}

- (void)handleBackdropTap {
    [self dismissPanel];
}

- (void)handleSheetPan:(UIPanGestureRecognizer *)pan {
    CGPoint t = [pan translationInView:self];
    if (pan.state == UIGestureRecognizerStateChanged) {
        if (t.y > 0) {
            self.sheetView.transform = CGAffineTransformMakeTranslation(0, t.y);
        }
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        if (t.y > 95.0) {
            [self dismissPanel];
        } else {
            [UIView animateWithDuration:0.22 animations:^{
                self.sheetView.transform = CGAffineTransformIdentity;
            }];
        }
    }
}

#pragma mark - Config State Refresh

- (void)refreshControlsFromConfigAnimated:(BOOL)animated {
    MVIConfig *cfg = [MVIConfig shared];
    BOOL isVI = (cfg.language == MVILanguageVI);
    BOOL isText = (cfg.mode == MVIModeText);

    [self.langVIButton setTitle:@"VI" forState:UIControlStateNormal];
    self.langVIButton.backgroundColor = isVI ? MVIColorHex(0x0A7CFF, 1.0) : MVIColorHex(0x27272B, 1.0);
    [self.langVIButton setTitleColor:(isVI ? UIColor.whiteColor : [UIColor colorWithWhite:0.78 alpha:1.0]) forState:UIControlStateNormal];

    [self.langENButton setTitle:@"EN" forState:UIControlStateNormal];
    self.langENButton.backgroundColor = !isVI ? MVIColorHex(0x7C3AED, 1.0) : MVIColorHex(0x27272B, 1.0);
    [self.langENButton setTitleColor:(!isVI ? UIColor.whiteColor : [UIColor colorWithWhite:0.78 alpha:1.0]) forState:UIControlStateNormal];

    self.smartPunctButton.backgroundColor = cfg.smartPausePunctuation ? MVIColorHex(0x1E4D36, 1.0) : MVIColorHex(0x27272B, 1.0);
    [self.smartPunctButton setTitleColor:(cfg.smartPausePunctuation ? MVIColorHex(0x6EE7A7, 1.0) : [UIColor colorWithWhite:0.65 alpha:1.0]) forState:UIControlStateNormal];

    self.aiChatButton.backgroundColor = cfg.aiChatMode ? MVIColorHex(0x5B21B6, 1.0) : MVIColorHex(0x27272B, 1.0);
    [self.aiChatButton setTitleColor:(cfg.aiChatMode ? MVIColorHex(0xE9D5FF, 1.0) : [UIColor colorWithWhite:0.75 alpha:1.0]) forState:UIControlStateNormal];
    self.aiInputBar.hidden = !(cfg.aiChatMode && isText);
    if (!cfg.aiChatMode && self.aiTextField.isFirstResponder) {
        [self.aiTextField resignFirstResponder];
    }
    [self setNeedsLayout];

    self.micIcon.showTextBadge = isText;
    self.habitScrollView.hidden = YES;
    self.transcriptContainer.hidden = !isText;
    self.audioActionRow.hidden = isText;

    BOOL hasAudio = (self.engine.lastAudioFileURL != nil &&
                     [[NSFileManager defaultManager] fileExistsAtPath:self.engine.lastAudioFileURL.path]);
    self.playAudioButton.enabled = hasAudio;
    self.playAudioButton.alpha = hasAudio ? 1.0 : 0.45;
    self.sendAudioButton.enabled = hasAudio;
    self.sendAudioButton.alpha = hasAudio ? 1.0 : 0.45;
    self.shareAudioButton.enabled = hasAudio;
    self.shareAudioButton.alpha = hasAudio ? 1.0 : 0.45;

    [self.audioModeButton setTitleColor:(!isText ? UIColor.whiteColor : [UIColor colorWithWhite:0.78 alpha:1.0]) forState:UIControlStateNormal];
    [self.textModeButton setTitleColor:(isText ? UIColor.whiteColor : [UIColor colorWithWhite:0.78 alpha:1.0]) forState:UIControlStateNormal];

    self.placeholderLabel.hidden = YES;

    CGRect targetFrame = isText ? self.textModeButton.frame : self.audioModeButton.frame;
    if (animated) {
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            self.segmentThumb.frame = targetFrame;
        } completion:nil];
    } else {
        self.segmentThumb.frame = targetFrame;
    }
}

#pragma mark - Actions

- (void)didTapVI {
    [MVIConfig shared].language = MVILanguageVI;
    [[MVIFloatingButton shared] refreshBadge];
    [self.haptic impactOccurred];
    [self refreshControlsFromConfigAnimated:NO];
    [MVIComposerBridge showToast:@"Ngôn ngữ: Tiếng Việt (vi-VN)"];
}

- (void)didTapEN {
    [MVIConfig shared].language = MVILanguageEN;
    [[MVIFloatingButton shared] refreshBadge];
    [self.haptic impactOccurred];
    [self refreshControlsFromConfigAnimated:NO];
    [MVIComposerBridge showToast:@"Language: English (en-US)"];
}

- (void)didTapSmartPunct {
    MVIConfig *cfg = [MVIConfig shared];
    cfg.smartPausePunctuation = !cfg.smartPausePunctuation;
    [self.haptic impactOccurred];
    [self refreshControlsFromConfigAnimated:NO];
    [MVIComposerBridge showToast:(cfg.smartPausePunctuation ? @"Tự động dấu khi ngắt nghỉ: BẬT" : @"Tự động dấu khi ngắt nghỉ: TẮT")];
}

- (void)didTapAIChat {
    MVIConfig *cfg = [MVIConfig shared];
    if (!cfg.aiChatMode && cfg.sttApiKey.length == 0) {
        UIViewController *topVC = [MVIComposerBridge topViewController];
        if (topVC) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Hỏi AI trực tiếp (Google Gemini)"
                                                                       message:@"Đăng nhập Google tại Google AI Studio để lấy Key miễn phí rồi dán vào đây."
                                                                preferredStyle:UIAlertControllerStyleAlert];
            __weak typeof(self) weakSelf = self;
            [a addAction:[UIAlertAction actionWithTitle:@"Đăng nhập Google lấy Key" style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
                NSURL *u = [NSURL URLWithString:@"https://aistudio.google.com/apikey"];
                if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
            }]];
            [a addAction:[UIAlertAction actionWithTitle:@"Dán Key ngay" style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
                cfg.aiChatMode = YES;
                [weakSelf refreshControlsFromConfigAnimated:NO];
                [weakSelf presentSTTFieldsWithTitle:@"Google Gemini AI"
                                           endpoint:@"https://generativelanguage.googleapis.com/v1beta/models"
                                              model:@"gemini-3.5-flash-lite"
                                            keyHint:@"Dán Gemini API Key (AQ... / AIza...)"];
            }]];
            [a addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
            [topVC presentViewController:a animated:YES completion:nil];
            return;
        }
    }
    cfg.aiChatMode = !cfg.aiChatMode;
    if (cfg.aiChatMode && cfg.mode != MVIModeText) {
        cfg.mode = MVIModeText;
    }
    if (!cfg.aiChatMode) {
        self.clearButton.hidden = YES;
        self.btnCopy.hidden = YES;
        self.insertButton.hidden = YES;
    }
    [self.haptic impactOccurred];
    [self refreshControlsFromConfigAnimated:NO];
    [MVIComposerBridge showToast:(cfg.aiChatMode ? @"Hỏi AI: BẬT (nói hoặc gõ để hỏi Gemini)" : @"Hỏi AI: TẮT (chuyển giọng nói trực tiếp)")];
}

- (void)didTapAISend {
    NSString *q = [self.aiTextField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (q.length == 0) {
        [MVIComposerBridge showToast:@"Hãy nhập câu hỏi trước"];
        return;
    }
    MVIConfig *cfg = [MVIConfig shared];
    if (cfg.sttApiKey.length == 0) {
        [MVIComposerBridge showToast:@"Chưa nhập Gemini API Key trong Cài đặt"];
        return;
    }
    [self.aiTextField resignFirstResponder];
    self.aiTextField.text = @"";
    [self.haptic impactOccurred];
    [self.engine askGeminiWithText:q language:cfg.language];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.aiTextField) {
        [self didTapAISend];
        return NO;
    }
    return YES;
}

- (void)handleAIKeyboardChange:(NSNotification *)note {
    if (!self.aiTextField.isFirstResponder) return;
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat screenH = self.bounds.size.height > 0 ? self.bounds.size.height : UIScreen.mainScreen.bounds.size.height;
    CGFloat kbH = MAX(0.0, screenH - endFrame.origin.y);
    // Lift sheet just enough so the transcript/input box clears the keyboard comfortably
    self.aiKeyboardLift = (kbH > 60.0) ? MAX(0.0, kbH - 130.0) : 0.0;
    [UIView animateWithDuration:0.22 animations:^{
        [self setNeedsLayout];
        [self layoutIfNeeded];
    }];
}

- (void)handleAIKeyboardHide:(NSNotification *)note {
    if (self.aiKeyboardLift <= 0.0) return;
    self.aiKeyboardLift = 0.0;
    [UIView animateWithDuration:0.22 animations:^{
        [self setNeedsLayout];
        [self layoutIfNeeded];
    }];
}

- (void)didTapAudioMode {
    if (self.engine.state != MVIStateIdle) [self.engine cancel];
    [MVIConfig shared].mode = MVIModeAudio;
    [self.haptic impactOccurred];
    [self refreshControlsFromConfigAnimated:YES];
}

- (void)didTapTextMode {
    if (self.engine.state != MVIStateIdle) [self.engine cancel];
    [MVIConfig shared].mode = MVIModeText;
    [self.haptic impactOccurred];
    [self refreshControlsFromConfigAnimated:YES];
}

- (void)didTapClear {
    [self updateTranscriptText:@""];
}

- (void)didTapCopy {
    NSString *t = [self.transcriptLabel.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return;
    [UIPasteboard generalPasteboard].string = t;
    [self.haptic impactOccurred];
    [MVIComposerBridge showToast:@"Đã sao chép văn bản"];
}

- (void)didTapInsert {
    NSString *t = [self.transcriptLabel.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) {
        [MVIComposerBridge showToast:@"Chưa có nội dung để chèn"];
        return;
    }
    [self insertTextAndMaybeClose:t];
}

- (void)insertTextAndMaybeClose:(NSString *)text {
    MVIConfig *cfg = [MVIConfig shared];
    self.hidden = YES;
    if (self.panelWindow) self.panelWindow.hidden = YES;
    if (self.originHostWindow && !self.originHostWindow.hidden) {
        [self.originHostWindow makeKeyWindow];
    }
    BOOL inserted = [MVIComposerBridge insertTextIntoComposer:text
                                                excludingView:self
                                                 copyFallback:cfg.autoCopyFallback];
    self.hidden = NO;
    if (!inserted && self.panelWindow) {
        self.panelWindow.hidden = NO;
        [self.panelWindow makeKeyAndVisible];
    }
    [self.haptic impactOccurred];

    if (inserted) {
        [[MVIHabitMemory shared] learnFromText:text];
        [MVIComposerBridge showToast:@"Đã chèn vào khung nhập"];
        [self dismissPanel];
    } else if (cfg.autoCopyFallback) {
        [[MVIHabitMemory shared] learnFromText:text];
        [MVIComposerBridge showToast:@"Không thấy ô nhập — đã sao chép"];
    } else {
        [MVIComposerBridge showToast:@"Chưa mở ô nhập tin nhắn"];
    }
}

- (void)didTapPlayAudio {
    __weak typeof(self) weakSelf = self;
    [self.engine togglePlaybackLastAudioWithCompletion:^(BOOL playing) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self.playAudioButton setTitle:(playing ? @"Dừng nghe" : @"Nghe lại") forState:UIControlStateNormal];
    }];
}

- (void)didTapSendAudioNow {
    NSURL *url = self.engine.lastAudioFileURL;
    if (!url || ![[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
        [MVIComposerBridge showToast:@"Chưa có bản ghi âm để gửi"];
        return;
    }

    NSData *audioData = [NSData dataWithContentsOfURL:url];
    if (audioData.length > 0) {
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        [pb setItems:@[
            @{
                @"com.apple.m4a-audio": audioData,
                @"public.mpeg-4-audio": audioData,
                @"public.file-url": url,
            }
        ]];
    }

    self.hidden = YES;
    UIView<UITextInput> *target = [MVIComposerBridge findComposerInputExcluding:self];
    BOOL pasted = NO;
    if (target) {
        if (!target.isFirstResponder) {
            [target becomeFirstResponder];
        }
        if ([target canPerformAction:@selector(paste:) withSender:nil]) {
            @try {
                [target paste:nil];
                pasted = YES;
            } @catch (NSException *ignored) {}
        }
    }
    if (!pasted) {
        @try {
            pasted = [[UIApplication sharedApplication] sendAction:@selector(paste:) to:nil from:nil forEvent:nil];
        } @catch (NSException *ignored) {}
    }

    [self.haptic impactOccurred];
    if (pasted) {
        [MVIComposerBridge showToast:@"Đã dán bản ghi âm vào ô nhập"];
        [self dismissPanel];
    } else {
        [MVIComposerBridge showToast:@"Đã chép bản ghi âm — chạm giữ ô nhập để Dán"];
        [self dismissPanel];
    }
}

- (void)didTapShareAudio {
    NSURL *url = self.engine.lastAudioFileURL;
    if (!url || ![[NSFileManager defaultManager] fileExistsAtPath:url.path]) {
        [MVIComposerBridge showToast:@"Chưa có bản ghi âm để gửi"];
        return;
    }

    UIViewController *topVC = [MVIComposerBridge topViewController];
    if (!topVC) return;

    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url]
                                                                        applicationActivities:nil];
    __weak typeof(self) weakSelf = self;
    share.completionWithItemsHandler = ^(UIActivityType activityType, BOOL completed, NSArray *returnedItems, NSError *activityError) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self) self.hidden = NO;
    };
    if (share.popoverPresentationController) {
        share.popoverPresentationController.sourceView = topVC.view;
        share.popoverPresentationController.sourceRect = CGRectMake(topVC.view.bounds.size.width * 0.5, topVC.view.bounds.size.height - 80, 1, 1);
    }
    self.hidden = YES;
    [topVC presentViewController:share animated:YES completion:nil];
}

#pragma mark - UIGestureRecognizerDelegate

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if ([touch.view isDescendantOfView:self.micButton]) {
        return NO;
    }
    return YES;
}

#pragma mark - Mic Tap & Hold Logic

- (void)micTouchDown {
    [self.haptic impactOccurred];
    [UIView animateWithDuration:0.08 animations:^{
        self.micButton.transform = CGAffineTransformMakeScale(0.92, 0.92);
    }];
    self.pressDownTime = CACurrentMediaTime();
    self.holdThresholdReached = NO;

    if (self.engine.state != MVIStateIdle) {
        self.isHoldSession = NO;
        [self.engine stop];
        return;
    }

    self.isHoldSession = YES;
    [self startActiveMode];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (self.isHoldSession && self.micButton.isTracking) {
            self.holdThresholdReached = YES;
        }
    });
}

- (void)micTouchUp {
    [UIView animateWithDuration:0.10 animations:^{
        self.micButton.transform = CGAffineTransformIdentity;
    }];
    if (!self.isHoldSession) return;
    CFTimeInterval elapsed = CACurrentMediaTime() - self.pressDownTime;
    if (self.holdThresholdReached || elapsed >= 0.18) {
        self.isHoldSession = NO;
        [self.engine stop];
    } else {
        self.isHoldSession = NO;
    }
}

- (void)startActiveMode {
    if ([MVIConfig shared].mode == MVIModeAudio) {
        [self.engine startAudioRecording];
    } else {
        [self.engine startTextDictation];
    }
}

#pragma mark - Settings Alert (Pause Thresholds + Optional Whisper API)

- (void)didTapSettings {
    UIViewController *topVC = [self panelPresenterVC];
    if (!topVC) return;

    MVISettingsViewController *settingsVC = [[MVISettingsViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    settingsVC.onConfigChanged = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self refreshControlsFromConfigAnimated:NO];
    };
    settingsVC.onRequestWhisperConfig = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self) [self presentWhisperConfigAlert];
    };
    settingsVC.onRequestGuide = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self) [self presentGuideAlert];
    };

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    if (@available(iOS 13.0, *)) {
        nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    [topVC presentViewController:nav animated:YES completion:nil];
}

- (void)presentWhisperConfigAlert {
    UIViewController *topVC = [self panelPresenterVC];
    if (!topVC) return;

    UIAlertController *picker = [UIAlertController alertControllerWithTitle:@"Chọn dịch vụ nhận dạng giọng nói"
                                                                    message:@"Chọn nhà cung cấp rồi nhập API Key tương ứng:"
                                                             preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [picker addAction:[UIAlertAction actionWithTitle:@"Google Gemini (gemini-3.5-flash-lite)"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
        [weakSelf presentSTTFieldsWithTitle:@"Google Gemini STT"
                                   endpoint:@"https://generativelanguage.googleapis.com/v1beta/models"
                                      model:@"gemini-3.5-flash-lite"
                                keyHint:@"Dán Gemini API Key (AQ... / AIza...) từ aistudio.google.com/apikey"];
    }]];
    [picker addAction:[UIAlertAction actionWithTitle:@"Google Gemini (gemini-3-flash-preview)"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
        [weakSelf presentSTTFieldsWithTitle:@"Google Gemini 3 Flash"
                                   endpoint:@"https://generativelanguage.googleapis.com/v1beta/models"
                                      model:@"gemini-3-flash-preview"
                                keyHint:@"Dán Gemini API Key (AQ... / AIza...) từ aistudio.google.com/apikey"];
    }]];
    [picker addAction:[UIAlertAction actionWithTitle:@"Groq Whisper (whisper-large-v3 · Chuẩn)"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
        [weakSelf presentSTTFieldsWithTitle:@"Groq Whisper Large v3"
                                   endpoint:@"https://api.groq.com/openai/v1/audio/transcriptions"
                                      model:@"whisper-large-v3"
                                    keyHint:@"Dán Groq API Key (gsk_...) từ console.groq.com/keys"];
    }]];
    [picker addAction:[UIAlertAction actionWithTitle:@"Groq Whisper (whisper-large-v3-turbo · Nhanh)"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
        [weakSelf presentSTTFieldsWithTitle:@"Groq Whisper v3 Turbo"
                                   endpoint:@"https://api.groq.com/openai/v1/audio/transcriptions"
                                      model:@"whisper-large-v3-turbo"
                                    keyHint:@"Dán Groq API Key (gsk_...) từ console.groq.com/keys"];
    }]];
    [picker addAction:[UIAlertAction actionWithTitle:@"Tùy chỉnh Endpoint / Model khác"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
        MVIConfig *cfg = [MVIConfig shared];
        [weakSelf presentSTTFieldsWithTitle:@"Tùy chỉnh STT API"
                                   endpoint:cfg.sttEndpointURL
                                      model:cfg.sttModel
                                    keyHint:@"Nhập Endpoint, Model và API Key"];
    }]];
    [picker addAction:[UIAlertAction actionWithTitle:@"Đăng nhập Google lấy Gemini Key"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
        NSURL *u = [NSURL URLWithString:@"https://aistudio.google.com/apikey"];
        if (u) [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
    }]];
    [picker addAction:[UIAlertAction actionWithTitle:@"Mặc định (Apple Speech · Xóa Key)"
                                               style:UIAlertActionStyleDestructive
                                             handler:^(UIAlertAction *a) {
        MVIConfig *cfg = [MVIConfig shared];
        cfg.sttApiKey = @"";
        cfg.sttEndpointURL = @"https://api.groq.com/openai/v1/audio/transcriptions";
        cfg.sttModel = @"whisper-large-v3-turbo";
        cfg.preferOnDevice = NO;
        [MVIComposerBridge showToast:@"Đã đưa STT về mặc định (Apple)"];
    }]];
    [picker addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];

    if (picker.popoverPresentationController) {
        picker.popoverPresentationController.sourceView = topVC.view;
        picker.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(topVC.view.bounds), CGRectGetMidY(topVC.view.bounds), 1, 1);
    }
    [topVC presentViewController:picker animated:YES completion:nil];
}

- (void)presentSTTFieldsWithTitle:(NSString *)title
                         endpoint:(NSString *)presetEndpoint
                            model:(NSString *)presetModel
                          keyHint:(NSString *)hint {
    UIViewController *topVC = [self panelPresenterVC];
    if (!topVC) return;
    MVIConfig *cfg = [MVIConfig shared];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:hint
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Endpoint URL";
        tf.text = presetEndpoint ?: @"";
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Model";
        tf.text = presetModel ?: @"";
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"API Key";
        tf.text = cfg.sttApiKey;
        tf.secureTextEntry = YES;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        cfg.sttEndpointURL = [alert.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        cfg.sttModel = [alert.textFields[1].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        cfg.sttApiKey = [alert.textFields[2].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        [MVIComposerBridge showToast:[NSString stringWithFormat:@"Đã lưu %@", cfg.sttModel.length > 0 ? cfg.sttModel : @"STT API"]];
    }]];
    [topVC presentViewController:alert animated:YES completion:nil];
}

- (void)presentGuideAlert {
    UIViewController *topVC = [self panelPresenterVC];
    if (!topVC) return;
    NSString *guide =
        @"Tiếng Việt (100% vi-VN):\n"
        @"• \"phẩy\" / \"dấu phẩy\" → ,\n"
        @"• \"chấm\" / \"dấu chấm\" → .\n"
        @"• \"chấm hỏi\" / \"hỏi chấm\" → ?\n"
        @"• \"chấm than\" → !\n"
        @"• \"hai chấm\" → :\n"
        @"• \"chấm phẩy\" → ;\n"
        @"• \"ba chấm\" → ...\n"
        @"• \"xuống dòng\" → dòng mới\n"
        @"• Ngắt nghỉ ngắn tự ra dấu , ; ngắt dài tự ra . hoặc ?\n\n"
        @"English (100% en-US):\n"
        @"• \"comma\", \"period\", \"question mark\", \"exclamation mark\", \"colon\", \"new line\".";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Lệnh dấu câu giọng nói"
                                                                   message:guide
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [topVC presentViewController:alert animated:YES completion:nil];
}

#pragma mark - MVISpeechEngineDelegate

- (void)speechEngine:(id)engine didChangeState:(MVIState)state statusText:(NSString *)statusText {
    BOOL isIdle = (state == MVIStateIdle);
    BOOL showStatus = !isIdle && statusText.length > 0 && ![statusText isEqualToString:@"Bấm hoặc bấm giữ để ghi âm"];
    self.statusLabel.text = showStatus ? statusText : @"";
    self.statusLabel.hidden = !showStatus;
    BOOL active = (state == MVIStateListening || state == MVIStateRecordingAudio);
    self.timerLabel.hidden = !active;
    self.micIcon.isRecording = active;
    self.waveformView.active = active;

    [UIView animateWithDuration:0.18 animations:^{
        self.micButton.backgroundColor = active ? MVIColorHex(0xFF3262, 1.0) : MVIColorHex(0x0A7CFF, 1.0);
        self.micButton.layer.shadowColor = (active ? MVIColorHex(0xFF3262, 1.0) : MVIColorHex(0x0A7CFF, 1.0)).CGColor;
        self.pulseRingView.alpha = active ? 1.0 : 0.0;
        if (!active) {
            self.pulseRingView.transform = CGAffineTransformIdentity;
        }
    }];

    if (isIdle) {
        self.timerLabel.text = @"";
        [self refreshControlsFromConfigAnimated:NO];
    }
}

- (void)speechEngine:(id)engine didUpdateTranscript:(NSString *)text isFinal:(BOOL)isFinal {
    [self updateTranscriptText:text];

    MVIConfig *cfg = [MVIConfig shared];
    if (cfg.aiChatMode) {
        // Keep AI response visible directly in the transcript box; user can read, copy, or insert.
        self.clearButton.hidden = (text.length == 0);
        self.btnCopy.hidden = (text.length == 0);
        self.insertButton.hidden = (text.length == 0);
        return;
    }

    if (isFinal && text.length > 0 && cfg.autoInsertOnStop) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self insertTextAndMaybeClose:text];
        });
    }
}

- (void)speechEngine:(id)engine didUpdateAudioLevel:(float)level duration:(NSTimeInterval)duration {
    int sec = (int)duration;
    self.timerLabel.text = [NSString stringWithFormat:@"%02d:%02d", sec / 60, sec % 60];
    self.micIcon.audioLevel = level;
    self.waveformView.audioLevel = level;
    CGFloat scale = 1.0 + (CGFloat)level * 0.42;
    [UIView animateWithDuration:0.06 animations:^{
        self.pulseRingView.transform = CGAffineTransformMakeScale(scale, scale);
    }];
}

- (void)speechEngine:(id)engine didFinishAudioRecording:(NSURL *)fileURL duration:(NSTimeInterval)duration {
    int sec = (int)round(duration);
    self.statusLabel.text = [NSString stringWithFormat:@"Bản ghi âm (%02d:%02d) đã sẵn sàng", sec / 60, sec % 60];
    [self refreshControlsFromConfigAnimated:NO];
    [self.haptic impactOccurred];
}

- (void)speechEngine:(id)engine didFailWithError:(NSString *)message needsPlistHelp:(BOOL)needsPlistHelp {
    UIViewController *topVC = [MVIComposerBridge topViewController];
    if (!topVC) {
        [MVIComposerBridge showToast:message];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"VoiceVI"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    if ([message containsString:@"Cài đặt"] && ![MVIComposerBridge isAppExtension]) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Mở Cài đặt"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
            NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
            if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        }]];
    }
    if (needsPlistHelp) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Nhập Whisper API"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *a) {
            [self presentWhisperConfigAlert];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [topVC presentViewController:alert animated:YES completion:nil];
}

@end
