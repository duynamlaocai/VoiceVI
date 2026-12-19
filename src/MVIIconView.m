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

    if (self.isRecording) {
        // Active recording icon: crisp rounded Stop square flanked by 2 symmetric soundwave bars
        CGFloat sq = size * 0.34;
        UIBezierPath *stopRect = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(ox + (size - sq) * 0.5, oy + (size - sq) * 0.5, sq, sq)
                                                            cornerRadius:sq * 0.24];
        [stopRect fill];

        CGFloat barW = MAX(2.0, size * 0.075);
        CGFloat midY = oy + size * 0.5;
        CGFloat cx = ox + size * 0.5;
        CGFloat innerH = size * 0.42;
        CGFloat outerH = size * 0.24;
        CGFloat dx1 = size * 0.28;
        CGFloat dx2 = size * 0.40;
        CGFloat xs[] = { cx - dx1 - barW * 0.5, cx + dx1 - barW * 0.5, cx - dx2 - barW * 0.5, cx + dx2 - barW * 0.5 };
        CGFloat hs[] = { innerH, innerH, outerH, outerH };
        for (int i = 0; i < 4; i++) {
            UIBezierPath *bar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(xs[i], midY - hs[i] * 0.5, barW, hs[i])
                                                           cornerRadius:barW * 0.5];
            [bar fill];
        }
        return;
    }

    if (self.useWaveStyle) {
        // Centered mic + symmetric soundwave bars (press-and-hold mic button)
        CGFloat micW = size * 0.28;
        CGFloat micH = size * 0.42;
        CGFloat micX = ox + (size - micW) * 0.5;
        CGFloat micY = oy + size * 0.14;
        UIBezierPath *capsule = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(micX, micY, micW, micH)
                                                           cornerRadius:micW * 0.5];
        [capsule fill];

        CGFloat arcRadius = micW * 0.88;
        CGFloat arcCenterX = ox + size * 0.5;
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

        CGFloat barW = MAX(1.8, size * 0.065);
        CGFloat midY = micY + micH * 0.52;
        CGFloat innerH = size * 0.26;
        CGFloat outerH = size * 0.16;
        CGFloat dx1 = size * 0.27;
        CGFloat dx2 = size * 0.39;
        CGFloat xs[] = {
            arcCenterX - dx1 - barW * 0.5,
            arcCenterX + dx1 - barW * 0.5,
            arcCenterX - dx2 - barW * 0.5,
            arcCenterX + dx2 - barW * 0.5
        };
        CGFloat hs[] = { innerH, innerH, outerH, outerH };
        for (int i = 0; i < 4; i++) {
            CGRect r = CGRectMake(xs[i], midY - hs[i] * 0.5, barW, hs[i]);
            UIBezierPath *bar = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:barW * 0.5];
            [bar fill];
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
