#import "MVIIconView.h"

@implementation MVIIconView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        _tintColorOverride = UIColor.whiteColor;
        _showTextBadge = YES;
        _useWaveStyle = NO;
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
    if (!isRecording) _audioLevel = 0.0f;
    [self setNeedsDisplay];
}

- (void)setAudioLevel:(float)audioLevel {
    _audioLevel = MIN(MAX(audioLevel, 0.0f), 1.0f);
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat size = MIN(rect.size.width, rect.size.height);
    CGFloat ox = (rect.size.width - size) * 0.5;
    CGFloat oy = (rect.size.height - size) * 0.5;
    UIColor *color = self.tintColorOverride ?: UIColor.whiteColor;
    [color setFill];
    [color setStroke];

    if (self.useWaveStyle || self.isRecording) {
        // Centered microphone + animated symmetrical soundwave bars + outer dots (matches reference icon)
        CGFloat cx = ox + size * 0.5;
        CGFloat micW = size * 0.20;
        CGFloat micH = size * 0.34;
        CGFloat micX = cx - micW * 0.5;
        CGFloat micY = oy + size * 0.22;
        UIBezierPath *capsule = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(micX, micY, micW, micH)
                                                           cornerRadius:micW * 0.5];
        [capsule fill];

        CGFloat arcRadius = micW * 0.85;
        CGFloat arcCenterY = micY + micH - micW * 0.32;
        CGFloat lineW = MAX(1.6, size * 0.048);
        UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:CGPointMake(cx, arcCenterY)
                                                           radius:arcRadius
                                                       startAngle:(CGFloat)M_PI * 0.08
                                                         endAngle:(CGFloat)M_PI * 0.92
                                                        clockwise:YES];
        arc.lineWidth = lineW;
        arc.lineCapStyle = kCGLineCapRound;
        [arc stroke];

        CGFloat stemTopY = arcCenterY + arcRadius;
        CGFloat stemBotY = oy + size * 0.78;
        UIBezierPath *stem = [UIBezierPath bezierPath];
        [stem moveToPoint:CGPointMake(cx, stemTopY)];
        [stem addLineToPoint:CGPointMake(cx, stemBotY)];
        [stem moveToPoint:CGPointMake(cx - micW * 0.65, stemBotY)];
        [stem addLineToPoint:CGPointMake(cx + micW * 0.65, stemBotY)];
        stem.lineWidth = lineW;
        stem.lineCapStyle = kCGLineCapRound;
        [stem stroke];

        // Dynamic live soundwave bars when recording
        CGFloat barW = MAX(1.6, size * 0.042);
        CGFloat waveMidY = micY + micH * 0.52;
        float lvl = self.isRecording ? self.audioLevel : 0.15f;
        NSTimeInterval t = [NSDate timeIntervalSinceReferenceDate];

        // 4 bars per side + 2 outer dots per side
        CGFloat offsets[] = { 0.17f, 0.23f, 0.29f, 0.35f };
        CGFloat baseHs[]  = { 0.14f, 0.24f, 0.30f, 0.18f };
        CGFloat phases[]  = { 0.0f,  1.2f,  2.4f,  3.6f };

        for (int i = 0; i < 4; i++) {
            float pulse = self.isRecording
                ? (0.35f + 0.65f * lvl * (0.65f + 0.35f * sinf((float)t * 14.0f + phases[i])))
                : 0.85f;
            CGFloat bh = size * baseHs[i] * (0.55f + 0.90f * pulse);
            bh = MIN(bh, size * 0.44f);
            CGFloat dx = size * offsets[i];

            UIBezierPath *bL = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - dx - barW * 0.5, waveMidY - bh * 0.5, barW, bh)
                                                          cornerRadius:barW * 0.5];
            UIBezierPath *bR = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx + dx - barW * 0.5, waveMidY - bh * 0.5, barW, bh)
                                                          cornerRadius:barW * 0.5];
            [bL fill];
            [bR fill];
        }

        // 2 fading dots on each outer end
        CGFloat dotD = barW * 0.95;
        CGFloat dotOffsets[] = { 0.405f, 0.45f };
        for (int j = 0; j < 2; j++) {
            CGFloat dx = size * dotOffsets[j];
            UIBezierPath *dL = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - dx - dotD * 0.5, waveMidY - dotD * 0.5, dotD, dotD)];
            UIBezierPath *dR = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx + dx - dotD * 0.5, waveMidY - dotD * 0.5, dotD, dotD)];
            [dL fill];
            [dR fill];
        }
        return;
    }

    // Original floating button icon: Mic + "A" glyph
    CGFloat micW = size * (self.showTextBadge ? 0.25 : 0.30);
    CGFloat micH = size * 0.44;
    CGFloat micX = ox + (self.showTextBadge ? size * 0.24 : (size - micW) * 0.5);
    CGFloat micY = oy + size * 0.14;
    UIBezierPath *capsule = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(micX, micY, micW, micH)
                                                       cornerRadius:micW * 0.5];
    [capsule fill];

    CGFloat arcRadius = micW * 0.90;
    CGFloat arcCenterX = micX + micW * 0.5;
    CGFloat arcCenterY = micY + micH - micW * 0.34;
    CGFloat lineW = MAX(1.8, size * 0.068);
    UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:CGPointMake(arcCenterX, arcCenterY)
                                                       radius:arcRadius
                                                   startAngle:(CGFloat)M_PI * 0.08
                                                     endAngle:(CGFloat)M_PI * 0.92
                                                    clockwise:YES];
    arc.lineWidth = lineW;
    arc.lineCapStyle = kCGLineCapRound;
    [arc stroke];

    CGFloat stemTopY = arcCenterY + arcRadius;
    CGFloat stemBotY = oy + size * 0.84;
    UIBezierPath *stem = [UIBezierPath bezierPath];
    [stem moveToPoint:CGPointMake(arcCenterX, stemTopY)];
    [stem addLineToPoint:CGPointMake(arcCenterX, stemBotY)];
    [stem moveToPoint:CGPointMake(arcCenterX - micW * 0.58, stemBotY)];
    [stem addLineToPoint:CGPointMake(arcCenterX + micW * 0.58, stemBotY)];
    stem.lineWidth = lineW;
    stem.lineCapStyle = kCGLineCapRound;
    [stem stroke];

    if (self.showTextBadge) {
        NSString *letter = @"A";
        UIFont *font = [UIFont systemFontOfSize:size * 0.48 weight:UIFontWeightBold];
        NSDictionary *attrs = @{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: color,
        };
        CGSize ls = [letter sizeWithAttributes:attrs];
        CGFloat ax = ox + size * 0.53;
        CGFloat ay = oy + (size - ls.height) * 0.40;
        [letter drawAtPoint:CGPointMake(ax, ay) withAttributes:attrs];
    }
}

@end
