#import "MVIHabitMemory.h"
#import "MVIConfig.h"

@interface MVIHabitMemory ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary *> *phraseStats;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *casingMap;
@end

@implementation MVIHabitMemory

+ (instancetype)shared {
    static MVIHabitMemory *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MVIHabitMemory alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _phraseStats = [NSMutableDictionary dictionary];
        _casingMap = [NSMutableDictionary dictionary];
        [self loadFromDisk];
    }
    return self;
}

- (NSString *)storageFilePath {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *dir = [paths.firstObject stringByAppendingPathComponent:@"MessengerVoiceVI"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"habits.json"];
}

- (void)loadFromDisk {
    NSData *data = [NSData dataWithContentsOfFile:[self storageFilePath]];
    if (!data) return;
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:[NSDictionary class]]) return;

    NSDictionary *phrases = json[@"phrases"];
    if ([phrases isKindOfClass:[NSDictionary class]]) {
        for (NSString *k in phrases) {
            if ([phrases[k] isKindOfClass:[NSDictionary class]]) {
                self.phraseStats[k] = [phrases[k] mutableCopy];
            }
        }
    }
    NSDictionary *casing = json[@"casing"];
    if ([casing isKindOfClass:[NSDictionary class]]) {
        [self.casingMap addEntriesFromDictionary:casing];
    }
}

- (void)saveToDisk {
    NSDictionary *payload = @{
        @"phrases": self.phraseStats ?: @{},
        @"casing": self.casingMap ?: @{},
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (data) {
        [data writeToFile:[self storageFilePath] atomically:YES];
    }
}

- (void)learnFromText:(NSString *)text {
    if (![MVIConfig shared].habitMemoryEnabled) return;
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length < 3) return;

    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    // 1. Split by sentence delimiters and record frequent short/medium phrases (<= 60 chars).
    NSCharacterSet *delims = [NSCharacterSet characterSetWithCharactersInString:@".?!\n"];
    NSArray<NSString *> *parts = [trimmed componentsSeparatedByCharactersInSet:delims];
    for (NSString *rawPart in parts) {
        NSString *p = [rawPart stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (p.length < 3 || p.length > 60) continue;

        NSMutableDictionary *entry = self.phraseStats[p];
        if (!entry) {
            entry = [@{ @"count": @(1), @"ts": @(now) } mutableCopy];
        } else {
            NSInteger c = [entry[@"count"] integerValue] + 1;
            entry[@"count"] = @(c);
            entry[@"ts"] = @(now);
        }
        self.phraseStats[p] = entry;
    }

    // 2. Learn mid-sentence capitalized tokens (proper names / brand names / acronyms).
    NSArray<NSString *> *tokens = [trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSCharacterSet *upper = [NSCharacterSet uppercaseLetterCharacterSet];
    for (NSUInteger i = 1; i < tokens.count; i++) {
        NSString *tok = [tokens[i] stringByTrimmingCharactersInSet:[NSCharacterSet punctuationCharacterSet]];
        if (tok.length < 2 || tok.length > 24) continue;
        unichar first = [tok characterAtIndex:0];
        if ([upper characterIsMember:first]) {
            NSString *lowerKey = [tok lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
            self.casingMap[lowerKey] = tok;
        }
    }

    // Cap stored phrases to 150 most relevant items.
    if (self.phraseStats.count > 150) {
        NSArray<NSString *> *sorted = [self sortedKeysByScore];
        NSArray<NSString *> *drop = [sorted subarrayWithRange:NSMakeRange(120, sorted.count - 120)];
        [self.phraseStats removeObjectsForKeys:drop];
    }

    [self saveToDisk];
}

- (NSArray<NSString *> *)sortedKeysByScore {
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    return [self.phraseStats.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSDictionary *ea = self.phraseStats[a];
        NSDictionary *eb = self.phraseStats[b];
        double scoreA = [ea[@"count"] doubleValue] * 10.0 - ((now - [ea[@"ts"] doubleValue]) / 86400.0);
        double scoreB = [eb[@"count"] doubleValue] * 10.0 - ((now - [eb[@"ts"] doubleValue]) / 86400.0);
        if (scoreA > scoreB) return NSOrderedAscending;
        if (scoreA < scoreB) return NSOrderedDescending;
        return NSOrderedSame;
    }];
}

- (NSArray<NSString *> *)topSuggestedPhrases:(NSUInteger)limit {
    if (![MVIConfig shared].habitMemoryEnabled) return @[];
    if (self.phraseStats.count == 0) {
        return (@[
            @"Dạ vâng ạ",
            @"Em gửi anh nhé",
            @"Bao nhiêu tiền vậy ạ?",
            @"Ok chốt nhé"
        ]);
    }
    NSArray<NSString *> *sorted = [self sortedKeysByScore];
    if (sorted.count > limit) {
        return [sorted subarrayWithRange:NSMakeRange(0, limit)];
    }
    return sorted;
}

- (NSString *)applyHabitCasingToText:(NSString *)text {
    if (![MVIConfig shared].habitMemoryEnabled || text.length == 0 || self.casingMap.count == 0) {
        return text;
    }
    NSString *out = text;
    for (NSString *lowerKey in self.casingMap) {
        NSString *preferred = self.casingMap[lowerKey];
        if (preferred.length == 0) continue;
        NSString *escaped = [NSRegularExpression escapedPatternForString:lowerKey];
        NSString *pattern = [NSString stringWithFormat:@"(?:^|(?<=\\s))%@(?=$|[\\s,.;:!?])", escaped];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:nil];
        if (re) {
            out = [re stringByReplacingMatchesInString:out
                                               options:0
                                                 range:NSMakeRange(0, out.length)
                                          withTemplate:preferred];
        }
    }
    return out;
}

- (NSUInteger)learnedPhraseCount {
    return self.phraseStats.count;
}

- (void)clearAllHabits {
    [self.phraseStats removeAllObjects];
    [self.casingMap removeAllObjects];
    [[NSFileManager defaultManager] removeItemAtPath:[self storageFilePath] error:nil];
}

@end
