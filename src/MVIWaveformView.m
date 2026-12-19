#import "MVIWaveformView.h"

@interface MVIWaveformView ()
@property (nonatomic, assign) float smoothedLevel;
@property (nonatomic, assign) NSUInteger phaseTick;
@end

@implementation MVIWaveformView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.hidden = YES;
    }
    return self;
}

- (void)setActive:(BOOL)active {
    _active = active;
    self.hidden = !active;
    if (!active) {
        _audioLevel = 0.0f;
        _smoothedLevel = 0.0f;
    }
    [self setNeedsDisplay];
}

- (void)setAudioLevel:(float)audioLevel {
    float clamped = MIN(MAX(audioLevel, 0.0f), 1.0f);
    _audioLevel = clamped;
    // Fast attack, smooth decay
    _smoothedLevel = (clamped > _smoothedLevel)
        ? (_smoothedLevel * 0.35f + clamped * 0.65f)
        : (_smoothedLevel * 0.72f + clamped * 0.28f);
    _phaseTick++;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    if (!self.active) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat w = rect.size.width;
    CGFloat h = rect.size.height;
    CGFloat cx = w * 0.5;
    CGFloat cy = h * 0.5;

    // Leave space in center for the 86pt mic button + ring
    CGFloat startOffset = 56.0;
    CGFloat maxSpan = MAX(20.0, cx - startOffset - 12.0);
    int barCountPerSide = 14;
    CGFloat step = maxSpan / (CGFloat)barCountPerSide;
    CGFloat barW = MAX(2.2, MIN(3.6, step * 0.48));

    for (int i = 0; i < barCountPerSide; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)(barCountPerSide - 1); // 0 near mic, 1 at outer edge
        // Taper envelope: tallest near middle-inner, tapering down toward outer edge
        CGFloat envelope = (1.0 - t * 0.72) * (0.45 + 0.55 * sinf((float)(1.0 - t) * (float)M_PI_2));
        float wave = 0.55f + 0.45f * fabsf(sinf((float)self.phaseTick * 0.42f + (float)i * 0.65f));
        // Quiet voice = small bars (~6pt), loud voice = tall bars (up to h * 0.88)
        CGFloat minH = 4.0 + (1.0 - t) * 4.0;
        CGFloat dynamicH = (h * 0.86 - minH) * (CGFloat)self.smoothedLevel * envelope * (CGFloat)wave;
        CGFloat barH = MIN(h * 0.90, minH + dynamicH);

        // Gradient-like color progression: orange-pink near mic -> magenta -> purple at outer edge
        UIColor *barColor;
        if (t < 0.35) {
            barColor = [UIColor colorWithRed:1.00 green:(0.58 - t * 0.75) blue:(0.18 + t * 0.80) alpha:0.95];
        } else if (t < 0.70) {
            barColor = [UIColor colorWithRed:(0.96 - (t - 0.35) * 0.55) green:0.20 blue:(0.52 + (t - 0.35) * 0.85) alpha:0.90];
        } else {
            barColor = [UIColor colorWithRed:0.55 green:0.18 blue:0.88 alpha:(0.85 - (t - 0.70) * 1.1)];
        }
        [barColor setFill];

        CGFloat dx = startOffset + (CGFloat)i * step;
        UIBezierPath *lBar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - dx - barW * 0.5, cy - barH * 0.5, barW, barH)
                                                        cornerRadius:barW * 0.5];
        UIBezierPath *rBar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx + dx - barW * 0.5, cy - barH * 0.5, barW, barH)
                                                        cornerRadius:barW * 0.5];
        [lBar fill];
        [rBar fill];
    }
}

@end
