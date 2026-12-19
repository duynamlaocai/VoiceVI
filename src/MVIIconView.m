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

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat size = MIN(rect.size.width, rect.size.height);
    CGFloat ox = (rect.size.width - size) * 0.5;
    CGFloat oy = (rect.size.height - size) * 0.5;
    UIColor *color = self.tintColorOverride ?: UIColor.whiteColor;
    [color setFill];
    [color setStroke];

    // Mic capsule
    CGFloat micW = size * (self.showTextBadge ? 0.25 : 0.30);
    CGFloat micH = size * 0.44;
    CGFloat micX = ox + (self.showTextBadge ? size * 0.24 : (size - micW) * 0.5);
    CGFloat micY = oy + size * 0.14;
    UIBezierPath *capsule = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(micX, micY, micW, micH)
                                                       cornerRadius:micW * 0.5];
    [capsule fill];

    // Mic cradle arc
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

    // Stem & base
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
        // Crisp "A" glyph to the right of the microphone.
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
