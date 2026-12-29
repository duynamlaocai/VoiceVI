#import "MVIConfig.h"
#import "MVIKeychainStore.h"

static NSString *const kPrefPrefix = @"com.neon.messengervoicevi.";
static NSString *const kSharedIgnoredAppsPlist = @"/var/mobile/Library/Preferences/com.neon.voicevi.ignored.plist";

@interface MVIConfig ()
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, NSString *> *> *cachedCustomReplacements;
@property (nonatomic, copy) NSArray<NSString *> *cachedIgnoredBundleIDs;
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
            [kPrefPrefix stringByAppendingString:@"useTinyASR"]: @NO,
            [kPrefPrefix stringByAppendingString:@"habitMemory"]: @YES,
            [kPrefPrefix stringByAppendingString:@"autoHideKb"]: @YES,
            [kPrefPrefix stringByAppendingString:@"aiChatMode"]: @NO,
            [kPrefPrefix stringByAppendingString:@"disableInCurrentApp"]: @NO,
            [kPrefPrefix stringByAppendingString:@"cloudConsent"]: @YES,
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

- (BOOL)useTinyASR {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"useTinyASR"]];
}

- (void)setUseTinyASR:(BOOL)useTinyASR {
    [[self store] setBool:useTinyASR forKey:[kPrefPrefix stringByAppendingString:@"useTinyASR"]];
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

- (BOOL)disableInCurrentApp {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"disableInCurrentApp"]];
}

- (void)setDisableInCurrentApp:(BOOL)disableInCurrentApp {
    [[self store] setBool:disableInCurrentApp forKey:[kPrefPrefix stringByAppendingString:@"disableInCurrentApp"]];
}

- (BOOL)cloudConsentGranted {
    return [[self store] boolForKey:[kPrefPrefix stringByAppendingString:@"cloudConsent"]];
}

- (void)setCloudConsentGranted:(BOOL)cloudConsentGranted {
    [[self store] setBool:cloudConsentGranted forKey:[kPrefPrefix stringByAppendingString:@"cloudConsent"]];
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
    NSString *kc = [MVIKeychainStore stringForKey:@"sttApiKey"];
    if (kc.length > 0) return kc;
    // Seamless migration from legacy NSUserDefaults into iOS Keychain
    NSString *legacyKey = [kPrefPrefix stringByAppendingString:@"sttApiKey"];
    NSString *legacy = [[self store] stringForKey:legacyKey];
    if (legacy.length > 0) {
        [MVIKeychainStore setString:legacy forKey:@"sttApiKey"];
        [[self store] removeObjectForKey:legacyKey];
        return legacy;
    }
    return @"";
}

- (void)setSttApiKey:(NSString *)sttApiKey {
    NSString *clean = sttApiKey ?: @"";
    [MVIKeychainStore setString:clean forKey:@"sttApiKey"];
    [[self store] removeObjectForKey:[kPrefPrefix stringByAppendingString:@"sttApiKey"]];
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

- (NSArray<NSString *> *)ignoredBundleIDs {
    if (self.cachedIgnoredBundleIDs) {
        return self.cachedIgnoredBundleIDs;
    }
    NSMutableOrderedSet<NSString *> *merged = [NSMutableOrderedSet orderedSet];
    id localObj = [[self store] objectForKey:[kPrefPrefix stringByAppendingString:@"ignoredBundleIDs"]];
    if ([localObj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)localObj) {
            if ([item isKindOfClass:[NSString class]] && [(NSString *)item length] > 0) {
                [merged addObject:[(NSString *)item lowercaseString]];
            }
        }
    }
    NSDictionary *sharedDict = [NSDictionary dictionaryWithContentsOfFile:kSharedIgnoredAppsPlist];
    if ([sharedDict isKindOfClass:[NSDictionary class]] && [sharedDict[@"ignored"] isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)sharedDict[@"ignored"]) {
            if ([item isKindOfClass:[NSString class]] && [(NSString *)item length] > 0) {
                [merged addObject:[(NSString *)item lowercaseString]];
            }
        }
    }
    self.cachedIgnoredBundleIDs = merged.array;
    return self.cachedIgnoredBundleIDs;
}

- (void)setIgnoredBundleIDs:(NSArray<NSString *> *)ignoredBundleIDs {
    NSMutableOrderedSet<NSString *> *clean = [NSMutableOrderedSet orderedSet];
    for (id item in ignoredBundleIDs) {
        if ([item isKindOfClass:[NSString class]]) {
            NSString *trimmed = [[(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
            if (trimmed.length > 0) {
                [clean addObject:trimmed];
            }
        }
    }
    NSArray<NSString *> *val = clean.array;
    self.cachedIgnoredBundleIDs = val;
    [[self store] setObject:val forKey:[kPrefPrefix stringByAppendingString:@"ignoredBundleIDs"]];
    // Best-effort cross-app sync when host process is unsandboxed (e.g. Settings/Notes/Safari)
    [@{ @"ignored": val } writeToFile:kSharedIgnoredAppsPlist atomically:YES];
}

- (BOOL)isBundleIDIgnored:(NSString *)bundleID {
    if (bundleID.length == 0) return NO;
    NSString *lower = [bundleID lowercaseString];
    for (NSString *ignored in [self ignoredBundleIDs]) {
        if ([lower isEqualToString:ignored]) {
            return YES;
        }
    }
    return NO;
}

- (BOOL)isCurrentAppIgnored {
    if (self.disableInCurrentApp) return YES;
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    return [self isBundleIDIgnored:bundleID];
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
        @"onDevice", @"useTinyASR", @"habitMemory", @"autoHideKb", @"aiChatMode", @"disableInCurrentApp", @"cloudConsent", @"commaPause", @"periodPause", @"hasPos", @"floatX", @"floatY",
        @"sttEndpoint", @"sttModel", @"sttApiKey", @"customReplacements", @"ignoredBundleIDs"
    ];
    for (NSString *k in keys) {
        [d removeObjectForKey:[kPrefPrefix stringByAppendingString:k]];
    }
    [MVIKeychainStore deleteKey:@"sttApiKey"];
    self.cachedCustomReplacements = @[];
    self.cachedIgnoredBundleIDs = @[];
    [@{ @"ignored": @[] } writeToFile:kSharedIgnoredAppsPlist atomically:YES];
}

@end
