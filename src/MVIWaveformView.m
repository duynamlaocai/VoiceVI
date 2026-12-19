#import "MVIWaveformView.h"

@interface MVIWaveformView ()
@property (nonatomic, assign) float smoothedLevel;
@property (nonatomic, assign) float phase;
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
    _smoothedLevel = (clamped > _smoothedLevel)
        ? (_smoothedLevel * 0.30f + clamped * 0.70f)
        : (_smoothedLevel * 0.74f + clamped * 0.26f);
    _phase += 0.30f + _smoothedLevel * 0.26f;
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

    // Symmetric equalizer bars around the 86pt mic button
    CGFloat startOffset = 56.0;
    CGFloat maxSpan = MAX(24.0, cx - startOffset - 10.0);
    int barCountPerSide = 16;
    CGFloat step = maxSpan / (CGFloat)barCountPerSide;
    CGFloat barW = MAX(2.2, MIN(3.4, step * 0.52));

    for (int i = 0; i < barCountPerSide; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)(barCountPerSide - 1); // 0 near mic, 1 at outer tip
        // Smooth bell-taper envelope: fuller near inner-mid, tapering cleanly outward
        CGFloat env = (0.35 + 0.65 * sinf((float)(0.18 + t * 0.82) * (float)M_PI)) * (1.0 - t * 0.48);
        float harmonic = 0.52f
            + 0.30f * fabsf(sinf(self.phase * 1.15f - (float)i * 0.55f))
            + 0.18f * fabsf(cosf(self.phase * 0.75f + (float)i * 0.90f));
        CGFloat minH = 4.0 + (1.0 - t) * 4.5;
        CGFloat dynamicH = (h * 0.84 - minH) * (CGFloat)self.smoothedLevel * env * (CGFloat)harmonic;
        CGFloat barH = MIN(h * 0.88, minH + dynamicH);

        // Polished Neon gradient: warm coral-amber -> rose-magenta -> electric violet-cyan
        UIColor *barColor;
        if (t < 0.35) {
            CGFloat k = t / 0.35;
            barColor = [UIColor colorWithRed:1.00
                                       green:(0.56 - k * 0.28)
                                        blue:(0.22 + k * 0.36)
                                       alpha:0.96];
        } else if (t < 0.72) {
            CGFloat k = (t - 0.35) / 0.37;
            barColor = [UIColor colorWithRed:(1.00 - k * 0.38)
                                       green:(0.28 + k * 0.16)
                                        blue:(0.58 + k * 0.38)
                                       alpha:0.92];
        } else {
            CGFloat k = (t - 0.72) / 0.28;
            barColor = [UIColor colorWithRed:(0.62 - k * 0.40)
                                       green:(0.44 + k * 0.32)
                                        blue:0.98
                                       alpha:(0.88 - k * 0.30)];
        }

        CGContextSaveGState(ctx);
        if (t < 0.55) {
            CGContextSetShadowWithColor(ctx, CGSizeZero, 4.5, [barColor colorWithAlphaComponent:0.45].CGColor);
        }
        [barColor setFill];

        CGFloat dx = startOffset + (CGFloat)i * step + step * 0.25;
        UIBezierPath *lBar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - dx - barW * 0.5, cy - barH * 0.5, barW, barH)
                                                        cornerRadius:barW * 0.5];
        UIBezierPath *rBar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx + dx - barW * 0.5, cy - barH * 0.5, barW, barH)
                                                        cornerRadius:barW * 0.5];
        [lBar fill];
        [rBar fill];
        CGContextRestoreGState(ctx);
    }
}

@end
