#import "MVIConfig.h"

static NSString *const kPrefPrefix = @"com.neon.messengervoicevi.";

@interface MVIConfig ()
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, NSString *> *> *cachedCustomReplacements;
@end

@implementation MVIConfig

+ (instancetype)shared {
    static MVIConfig *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MVIConfig alloc] init];
    });
    return instance;
}

- (NSUserDefaults *)store {
    return [NSUserDefaults standardUserDefaults];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *d = [self store];
        [d registerDefaults:@{
            [kPrefPrefix stringByAppendingString:@"language"]: @(MVILanguageVI),
            [kPrefPrefix stringByAppendingString:@"mode"]: @(MVIModeText),
            [kPrefPrefix stringByAppendingString:@"smartPause"]: @YES,
            [kPrefPrefix stringByAppendingString:@"autoInsert"]: @YES,
            [kPrefPrefix stringByAppendingString:@"autoCopy"]: @YES,
            [kPrefPrefix stringByAppendingString:@"onDevice"]: @NO,
            [kPrefPrefix stringByAppendingString:@"habitMemory"]: @YES,
            [kPrefPrefix stringByAppendingString:@"autoHideKb"]: @YES,
            [kPrefPrefix stringByAppendingString:@"aiChatMode"]: @NO,
            [kPrefPrefix stringByAppendingString:@"commaPause"]: @(0.55),
            [kPrefPrefix stringByAppendingString:@"periodPause"]: @(1.15),
            [kPrefPrefix stringByAppendingString:@"hasPos"]: @NO,
            [kPrefPrefix stringByAppendingString:@"sttEndpoint"]: @"https://api.groq.com/openai/v1/audio/transcriptions",
            [kPrefPrefix stringByAppendingString:@"sttModel"]: @"whisper-large-v3-turbo",
            [kPrefPrefix stringByAppendingString:@"sttApiKey"]: @"",
        }];
    }
    return self;
}

- (MVILanguage)language {
    return (MVILanguage)[[self store] integerForKey:[kPrefPrefix stringByAppendingString:@"language"]];
}

- (void)setLanguage:(MVILanguage)language {
    [[self store] setInteger:language forKey:[kPrefPrefix stringByAppendingString:@"language"]];
}

- (MVIMode)mode {
    return (MVIMode)[[self store] integerForKey:[kPrefPrefix stringByAppendingString:@"mode"]];
}

- (void)setMode:(MVIMode)mode {
    [[self store] setInteger:mode forKey:[kPrefPrefix stringByAppendingString:@"mode"]];
}

- (BOOL)smartPausePunctuation {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"smartPause"]];
}

- (void)setSmartPausePunctuation:(BOOL)smartPausePunctuation {
    [[self store] setBool:smartPausePunctuation forKey:[kPrefPrefix stringByAppendingString:@"smartPause"]];
}

- (BOOL)autoInsertOnStop {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"autoInsert"]];
}

- (void)setAutoInsertOnStop:(BOOL)autoInsertOnStop {
    [[self store] setBool:autoInsertOnStop forKey:[kPrefPrefix stringByAppendingString:@"autoInsert"]];
}

- (BOOL)autoCopyFallback {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"autoCopy"]];
}

- (void)setAutoCopyFallback:(BOOL)autoCopyFallback {
    [[self store] setBool:autoCopyFallback forKey:[kPrefPrefix stringByAppendingString:@"autoCopy"]];
}

- (BOOL)preferOnDevice {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"onDevice"]];
}

- (void)setPreferOnDevice:(BOOL)preferOnDevice {
    [[self store] setBool:preferOnDevice forKey:[kPrefPrefix stringByAppendingString:@"onDevice"]];
}

- (BOOL)habitMemoryEnabled {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"habitMemory"]];
}

- (void)setHabitMemoryEnabled:(BOOL)habitMemoryEnabled {
    [[self store] setBool:habitMemoryEnabled forKey:[kPrefPrefix stringByAppendingString:@"habitMemory"]];
}

- (BOOL)autoHideKeyboard {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"autoHideKb"]];
}

- (void)setAutoHideKeyboard:(BOOL)autoHideKeyboard {
    [[self store] setBool:autoHideKeyboard forKey:[kPrefPrefix stringByAppendingString:@"autoHideKb"]];
}

- (BOOL)aiChatMode {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"aiChatMode"]];
}

- (void)setAiChatMode:(BOOL)aiChatMode {
    [[self store] setBool:aiChatMode forKey:[kPrefPrefix stringByAppendingString:@"aiChatMode"]];
}

- (double)commaPauseThreshold {
    double v = [[self store] doubleForKey:[kPrefPrefix stringByAppendingString:@"commaPause"]];
    return (v >= 0.45 && v <= 1.20) ? v : 0.55;
}

- (void)setCommaPauseThreshold:(double)commaPauseThreshold {
    [[self store] setDouble:commaPauseThreshold forKey:[kPrefPrefix stringByAppendingString:@"commaPause"]];
}

- (double)periodPauseThreshold {
    double v = [[self store] doubleForKey:[kPrefPrefix stringByAppendingString:@"periodPause"]];
    return (v >= 0.90 && v <= 2.50) ? v : 1.15;
}

- (void)setPeriodPauseThreshold:(double)periodPauseThreshold {
    [[self store] setDouble:periodPauseThreshold forKey:[kPrefPrefix stringByAppendingString:@"periodPause"]];
}

- (double)floatingX {
    return [[self store] doubleForKey:[kPrefPrefix stringByAppendingString:@"floatX"]];
}

- (void)setFloatingX:(double)floatingX {
    [[self store] setDouble:floatingX forKey:[kPrefPrefix stringByAppendingString:@"floatX"]];
}

- (double)floatingY {
    return [[self store] doubleForKey:[kPrefPrefix stringByAppendingString:@"floatY"]];
}

- (void)setFloatingY:(double)floatingY {
    [[self store] setDouble:floatingY forKey:[kPrefPrefix stringByAppendingString:@"floatY"]];
}

- (BOOL)hasSavedFloatingPosition {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"hasPos"]];
}

- (void)setHasSavedFloatingPosition:(BOOL)hasSavedFloatingPosition {
    [[self store] setBool:hasSavedFloatingPosition forKey:[kPrefPrefix stringByAppendingString:@"hasPos"]];
}

- (NSString *)sttEndpointURL {
    NSString *s = [[self store] stringForKey:[kPrefPrefix stringByAppendingString:@"sttEndpoint"]];
    return s ?: @"";
}

- (void)setSttEndpointURL:(NSString *)sttEndpointURL {
    [[self store] setObject:(sttEndpointURL ?: @"") forKey:[kPrefPrefix stringByAppendingString:@"sttEndpoint"]];
}

- (NSString *)sttApiKey {
    NSString *s = [[self store] stringForKey:[kPrefPrefix stringByAppendingString:@"sttApiKey"]];
    return s ?: @"";
}

- (void)setSttApiKey:(NSString *)sttApiKey {
    [[self store] setObject:(sttApiKey ?: @"") forKey:[kPrefPrefix stringByAppendingString:@"sttApiKey"]];
}

- (NSString *)sttModel {
    NSString *s = [[self store] stringForKey:[kPrefPrefix stringByAppendingString:@"sttModel"]];
    return s.length > 0 ? s : @"whisper-large-v3-turbo";
}

- (void)setSttModel:(NSString *)sttModel {
    [[self store] setObject:(sttModel ?: @"whisper-large-v3-turbo") forKey:[kPrefPrefix stringByAppendingString:@"sttModel"]];
}

- (NSArray<NSDictionary<NSString *, NSString *> *> *)customReplacements {
    if (self.cachedCustomReplacements) {
        return self.cachedCustomReplacements;
    }
    id obj = [[self store] objectForKey:[kPrefPrefix stringByAppendingString:@"customReplacements"]];
    if ([obj isKindOfClass:[NSArray class]]) {
        self.cachedCustomReplacements = obj;
        return self.cachedCustomReplacements;
    }
    self.cachedCustomReplacements = @[];
    return self.cachedCustomReplacements;
}

- (void)setCustomReplacements:(NSArray<NSDictionary<NSString *, NSString *> *> *)customReplacements {
    NSArray *val = customReplacements ?: @[];
    self.cachedCustomReplacements = val;
    [[self store] setObject:val forKey:[kPrefPrefix stringByAppendingString:@"customReplacements"]];
}

- (NSString *)localeIdentifier {
    return self.language == MVILanguageEN ? @"en-US" : @"vi-VN";
}

- (NSString *)shortLanguageCode {
    return self.language == MVILanguageEN ? @"en" : @"vi";
}

- (void)resetDefaults {
    NSUserDefaults *d = [self store];
    NSArray<NSString *> *keys = @[
        @"language", @"mode", @"smartPause", @"autoInsert", @"autoCopy",
        @"onDevice", @"habitMemory", @"autoHideKb", @"aiChatMode", @"commaPause", @"periodPause", @"hasPos", @"floatX", @"floatY",
        @"sttEndpoint", @"sttModel", @"sttApiKey", @"customReplacements"
    ];
    for (NSString *k in keys) {
        [d removeObjectForKey:[kPrefPrefix stringByAppendingString:k]];
    }
    self.cachedCustomReplacements = @[];
}

@end
