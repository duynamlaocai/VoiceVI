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
        : (_smoothedLevel * 0.76f + clamped * 0.24f);
    _phase += 0.34f + _smoothedLevel * 0.28f;
    [self setNeedsDisplay];
}

- (void)drawRibbonOnSide:(BOOL)rightSide
                      cx:(CGFloat)cx
                      cy:(CGFloat)cy
                   width:(CGFloat)span
                  height:(CGFloat)h
                   ampScale:(CGFloat)ampScale
                   phaseShift:(float)phaseShift
                   color:(UIColor *)color
               lineWidth:(CGFloat)lw {
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat startX = rightSide ? (cx + 52.0) : (cx - 52.0);
    int steps = 36;
    for (int s = 0; s <= steps; s++) {
        CGFloat u = (CGFloat)s / (CGFloat)steps; // 0 near mic, 1 at outer tip
        CGFloat x = rightSide ? (startX + u * span) : (startX - u * span);
        CGFloat env = sinf((float)u * (float)M_PI) * (1.0f - u * 0.25f);
        float yNorm = sinf((float)u * 9.5f - self.phase + phaseShift);
        CGFloat y = cy + (CGFloat)yNorm * (h * 0.42f) * ampScale * (CGFloat)env;
        if (s == 0) {
            [path moveToPoint:CGPointMake(x, cy)];
        } else {
            [path addLineToPoint:CGPointMake(x, y)];
        }
    }
    path.lineWidth = lw;
    path.lineCapStyle = kCGLineCapRound;
    path.lineJoinStyle = kCGLineJoinStyleRound;
    [color setStroke];
    [path stroke];
}

- (void)drawRect:(CGRect)rect {
    if (!self.active) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat w = rect.size.width;
    CGFloat h = rect.size.height;
    CGFloat cx = w * 0.5;
    CGFloat cy = h * 0.5;

    CGFloat startOffset = 54.0;
    CGFloat maxSpan = MAX(24.0, cx - startOffset - 10.0);
    CGFloat amp = 0.14f + self.smoothedLevel * 0.92f;

    // 1. Soft glowing dual Siri-style wave ribbons on left & right
    UIColor *glowCyan = [UIColor colorWithRed:0.15 green:0.78 blue:1.00 alpha:0.35];
    UIColor *glowPink = [UIColor colorWithRed:1.00 green:0.28 blue:0.62 alpha:0.45];
    UIColor *coreAmber = [UIColor colorWithRed:1.00 green:0.62 blue:0.24 alpha:0.85];

    [self drawRibbonOnSide:NO  cx:cx cy:cy width:maxSpan height:h ampScale:amp * 1.05 phaseShift:0.0f  color:glowCyan  lineWidth:4.5];
    [self drawRibbonOnSide:YES cx:cx cy:cy width:maxSpan height:h ampScale:amp * 1.05 phaseShift:0.0f  color:glowCyan  lineWidth:4.5];
    [self drawRibbonOnSide:NO  cx:cx cy:cy width:maxSpan height:h ampScale:amp * 0.85 phaseShift:1.7f  color:glowPink  lineWidth:2.6];
    [self drawRibbonOnSide:YES cx:cx cy:cy width:maxSpan height:h ampScale:amp * 0.85 phaseShift:1.7f  color:glowPink  lineWidth:2.6];
    [self drawRibbonOnSide:NO  cx:cx cy:cy width:maxSpan height:h ampScale:amp * 0.55 phaseShift:3.1f  color:coreAmber lineWidth:1.6];
    [self drawRibbonOnSide:YES cx:cx cy:cy width:maxSpan height:h ampScale:amp * 0.55 phaseShift:3.1f  color:coreAmber lineWidth:1.6];

    // 2. Crisp fine symmetric equalizer accent bars overlaid cleanly
    int barCount = 12;
    CGFloat step = maxSpan / (CGFloat)barCount;
    CGFloat barW = 2.0;
    for (int i = 0; i < barCount; i++) {
        CGFloat u = (CGFloat)i / (CGFloat)(barCount - 1);
        CGFloat env = sinf((float)u * (float)M_PI) * 0.85 + 0.15;
        float ripple = 0.5f + 0.5f * fabsf(sinf(self.phase * 1.15f + (float)i * 0.72f));
        CGFloat bh = MAX(3.5, 3.5 + (h * 0.62 - 3.5) * (CGFloat)self.smoothedLevel * env * (CGFloat)ripple);
        UIColor *barCol = [UIColor colorWithRed:1.0 green:(0.45 + u * 0.35) blue:(0.65 + u * 0.35) alpha:0.78];
        [barCol setFill];

        CGFloat dx = startOffset + (CGFloat)i * step + step * 0.3;
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - dx - barW * 0.5, cy - bh * 0.5, barW, bh) cornerRadius:1.0] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx + dx - barW * 0.5, cy - bh * 0.5, barW, bh) cornerRadius:1.0] fill];
    }
}

@end
