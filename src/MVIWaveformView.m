#import "MVIWaveformView.h"

@interface MVIWaveformView ()
@property (nonatomic, assign) float targetLevel;
@property (nonatomic, assign) float smoothedLevel;
@property (nonatomic, assign) float phase;
@property (nonatomic, strong) CADisplayLink *displayLink;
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

- (void)dealloc {
    [self stopDisplayLink];
}

- (void)startDisplayLink {
    if (self.displayLink) return;
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(onTick:)];
    if (@available(iOS 15.0, *)) {
        self.displayLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    }
    [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)stopDisplayLink {
    if (!self.displayLink) return;
    [self.displayLink invalidate];
    self.displayLink = nil;
}

- (void)onTick:(CADisplayLink *)link {
    if (!self.active) {
        [self stopDisplayLink];
        return;
    }
    // 60fps smooth interpolation toward latest RMS level
    _smoothedLevel = (_targetLevel > _smoothedLevel)
        ? (_smoothedLevel * 0.72f + _targetLevel * 0.28f)
        : (_smoothedLevel * 0.90f + _targetLevel * 0.10f);
    _phase += 0.095f + _smoothedLevel * 0.14f;
    [self setNeedsDisplay];
}

- (void)setActive:(BOOL)active {
    _active = active;
    self.hidden = !active;
    if (active) {
        [self startDisplayLink];
    } else {
        [self stopDisplayLink];
        _audioLevel = 0.0f;
        _targetLevel = 0.0f;
        _smoothedLevel = 0.0f;
    }
    [self setNeedsDisplay];
}

- (void)setAudioLevel:(float)audioLevel {
    float clamped = MIN(MAX(audioLevel, 0.0f), 1.0f);
    _audioLevel = clamped;
    _targetLevel = clamped;
    if (self.active && !self.displayLink) {
        [self startDisplayLink];
    }
}

- (void)drawRect:(CGRect)rect {
    if (!self.active) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat w = rect.size.width;
    CGFloat h = rect.size.height;
    CGFloat cx = w * 0.5;
    CGFloat cy = h * 0.5;

    // 20 crisp symmetric capsule bars per side around the 86pt mic button
    CGFloat startOffset = 54.0;
    CGFloat maxSpan = MAX(28.0, cx - startOffset - 8.0);
    int barCountPerSide = 20;
    CGFloat step = maxSpan / (CGFloat)barCountPerSide;
    CGFloat barW = MAX(2.0, MIN(3.0, step * 0.50));
    CGFloat activeLevel = MAX(0.06f, self.smoothedLevel);

    for (int i = 0; i < barCountPerSide; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)(barCountPerSide - 1); // 0 near mic, 1 at outer tip
        // Smooth arch envelope: peaks around inner-mid (t ~ 0.25), tapers gracefully to tips
        CGFloat arch = sinf((float)(0.12 + t * 0.88) * (float)M_PI);
        CGFloat env = (0.30 + 0.70 * arch) * (1.0 - t * 0.42);
        // Traveling dual-harmonic wave propagating outward from the mic
        float w1 = 0.50f + 0.50f * sinf(self.phase * 1.35f - (float)i * 0.48f);
        float w2 = 0.50f + 0.50f * cosf(self.phase * 0.85f - (float)i * 0.82f);
        float motion = 0.28f + 0.48f * w1 + 0.24f * w2;

        CGFloat baseH = 3.5 + (1.0 - t) * 3.5;
        CGFloat maxH = h * 0.88;
        CGFloat barH = MIN(maxH, baseH + (maxH - baseH) * (CGFloat)activeLevel * env * (CGFloat)motion);

        // Rich Neon spectrum: electric cyan -> sky blue -> violet -> rose-magenta
        UIColor *barColor;
        if (t < 0.34) {
            CGFloat k = t / 0.34;
            barColor = [UIColor colorWithRed:(0.10 + k * 0.22)
                                       green:(0.88 - k * 0.30)
                                        blue:1.00
                                       alpha:0.96];
        } else if (t < 0.68) {
            CGFloat k = (t - 0.34) / 0.34;
            barColor = [UIColor colorWithRed:(0.32 + k * 0.56)
                                       green:(0.58 - k * 0.34)
                                        blue:(1.00 - k * 0.10)
                                       alpha:0.92];
        } else {
            CGFloat k = (t - 0.68) / 0.32;
            barColor = [UIColor colorWithRed:(0.88 + k * 0.12)
                                       green:(0.24 + k * 0.16)
                                        blue:(0.90 - k * 0.32)
                                       alpha:(0.88 - k * 0.34)];
        }

        CGContextSaveGState(ctx);
        if (t < 0.60 && self.smoothedLevel > 0.08f) {
            CGContextSetShadowWithColor(ctx, CGSizeZero, 5.0, [barColor colorWithAlphaComponent:0.48].CGColor);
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
