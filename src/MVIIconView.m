#import "MVIIconView.h"

@interface MVIIconView ()
@property (nonatomic, assign) NSUInteger animTick;
@end

@implementation MVIIconView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        _tintColorOverride = UIColor.whiteColor;
        _showTextBadge = YES;
        _useWaveStyle = YES;
        _isRecording = NO;
        _audioLevel = 0.0f;
    }
    return self;
}

- (void)setTintColorOverride:(UIColor *)tintColorOverride {
    _tintColorOverride = tintColorOverride ?: UIColor.whiteColor;
    [self setNeedsDisplay];
}

- (void)setShowTextBadge:(BOOL)showTextBadge {
    _showTextBadge = showTextBadge;
    [self setNeedsDisplay];
}

- (void)setUseWaveStyle:(BOOL)useWaveStyle {
    _useWaveStyle = useWaveStyle;
    [self setNeedsDisplay];
}

- (void)setIsRecording:(BOOL)isRecording {
    if (_isRecording == isRecording) return;
    _isRecording = isRecording;
    if (!isRecording) {
        _audioLevel = 0.0f;
    }
    [self setNeedsDisplay];
}

- (void)setAudioLevel:(float)audioLevel {
    _audioLevel = MIN(MAX(audioLevel, 0.0f), 1.0f);
    _animTick++;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat w = rect.size.width;
    CGFloat h = rect.size.height;
    CGFloat size = MIN(w, h);
    CGFloat cx = w * 0.5;
    CGFloat cy = h * 0.5;

    // Centered microphone + cradle + stand
    CGFloat micW = size * 0.22;
    CGFloat micH = size * 0.38;
    CGFloat micX = cx - micW * 0.5;
    CGFloat micY = cy - size * 0.27;

    UIColor *micColor = self.tintColorOverride ?: UIColor.whiteColor;
    [micColor setFill];
    [micColor setStroke];

    UIBezierPath *capsule = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(micX, micY, micW, micH)
                                                       cornerRadius:micW * 0.5];
    [capsule fill];

    CGFloat arcRadius = micW * 0.88;
    CGFloat arcCenterY = micY + micH - micW * 0.30;
    CGFloat lineW = MAX(1.6, size * 0.056);
    UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:CGPointMake(cx, arcCenterY)
                                                       radius:arcRadius
                                                   startAngle:(CGFloat)M_PI * 0.08
                                                     endAngle:(CGFloat)M_PI * 0.92
                                                    clockwise:YES];
    arc.lineWidth = lineW;
    arc.lineCapStyle = kCGLineCapRound;
    [arc stroke];

    CGFloat stemTopY = arcCenterY + arcRadius;
    CGFloat stemBotY = cy + size * 0.34;
    UIBezierPath *stem = [UIBezierPath bezierPath];
    [stem moveToPoint:CGPointMake(cx, stemTopY)];
    [stem addLineToPoint:CGPointMake(cx, stemBotY)];
    [stem moveToPoint:CGPointMake(cx - micW * 0.58, stemBotY)];
    [stem addLineToPoint:CGPointMake(cx + micW * 0.58, stemBotY)];
    stem.lineWidth = lineW;
    stem.lineCapStyle = kCGLineCapRound;
    [stem stroke];

    // Graduated equalizer bars + trailing 3 dots on both sides (matches reference image, colored & reactive)
    CGFloat midY = micY + micH * 0.55;
    CGFloat barW = MAX(1.6, size * 0.048);
    CGFloat baseOffsets[] = { 0.21f, 0.28f, 0.35f, 0.42f };
    CGFloat baseHeights[] = { 0.20f, 0.38f, 0.26f, 0.14f };

    UIColor *barColorsIdle[] = {
        [UIColor colorWithRed:0.35 green:0.88 blue:1.00 alpha:1.0],
        [UIColor colorWithRed:0.20 green:0.78 blue:1.00 alpha:1.0],
        [UIColor colorWithRed:0.55 green:0.92 blue:1.00 alpha:1.0],
        [UIColor colorWithRed:0.75 green:0.96 blue:1.00 alpha:1.0],
    };
    UIColor *barColorsRec[] = {
        [UIColor colorWithRed:1.00 green:0.92 blue:0.45 alpha:1.0],
        [UIColor colorWithRed:1.00 green:1.00 blue:1.00 alpha:1.0],
        [UIColor colorWithRed:1.00 green:0.85 blue:0.55 alpha:1.0],
        [UIColor colorWithRed:1.00 green:0.95 blue:0.85 alpha:0.95],
    };

    for (int i = 0; i < 4; i++) {
        CGFloat scale = 1.0f;
        if (self.isRecording) {
            float phase = sinf((float)self.animTick * 0.55f + (float)i * 1.15f);
            float boost = self.audioLevel * (0.75f + 0.55f * fabsf(phase));
            scale = 0.55f + boost * 1.15f;
            scale = MIN(MAX(scale, 0.40f), 1.65f);
        }
        CGFloat bh = MAX(barW * 1.4f, size * baseHeights[i] * scale);
        CGFloat dx = size * baseOffsets[i];
        UIColor *c = self.isRecording ? barColorsRec[i] : barColorsIdle[i];
        [c setFill];

        UIBezierPath *leftBar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - dx - barW * 0.5, midY - bh * 0.5, barW, bh)
                                                           cornerRadius:barW * 0.5];
        UIBezierPath *rightBar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx + dx - barW * 0.5, midY - bh * 0.5, barW, bh)
                                                            cornerRadius:barW * 0.5];
        [leftBar fill];
        [rightBar fill];
    }

    // 3 trailing dots on outer left and right
    CGFloat dotR = MAX(1.0, barW * 0.48);
    CGFloat dotOffsets[] = { 0.47f, 0.515f, 0.56f };
    UIColor *dotColor = self.isRecording
        ? [UIColor colorWithRed:1.0 green:0.95 blue:0.80 alpha:0.90]
        : [UIColor colorWithRed:0.65 green:0.94 blue:1.0 alpha:0.90];
    [dotColor setFill];
    for (int d = 0; d < 3; d++) {
        CGFloat dx = size * dotOffsets[d];
        if (dx + dotR <= size * 0.52) {
            UIBezierPath *dl = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - dx - dotR, midY - dotR, dotR * 2, dotR * 2)];
            UIBezierPath *dr = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx + dx - dotR, midY - dotR, dotR * 2, dotR * 2)];
            [dl fill];
            [dr fill];
        }
    }
}

@end
