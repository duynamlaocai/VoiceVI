#import "MVIPunctuator.h"

static BOOL MVIEndsWithPunctuation(NSString *s) {
    NSString *trimmed = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return YES;
    unichar c = [trimmed characterAtIndex:trimmed.length - 1];
    return (c == '.' || c == ',' || c == '?' || c == '!' || c == ':' || c == ';' || c == ')' || c == '"');
}

static BOOL MVIContainsBoundaryWord(NSString *text, NSArray<NSString *> *words) {
    for (NSString *w in words) {
        if ([text isEqualToString:w]) return YES;
        NSString *suffix = [@" " stringByAppendingString:w];
        if ([text hasSuffix:suffix]) return YES;
    }
    return NO;
}

static BOOL MVIStartsWithAny(NSString *text, NSArray<NSString *> *prefixes) {
    for (NSString *p in prefixes) {
        if ([text isEqualToString:p]) return YES;
        NSString *withSpace = [p stringByAppendingString:@" "];
        if ([text hasPrefix:withSpace]) return YES;
    }
    return NO;
}

static BOOL MVIContainsPhrase(NSString *text, NSArray<NSString *> *phrases) {
    NSString *padded = [NSString stringWithFormat:@" %@ ", text];
    for (NSString *p in phrases) {
        NSString *needle = [NSString stringWithFormat:@" %@ ", p];
        if ([padded containsString:needle]) return YES;
    }
    return NO;
}

@implementation MVIPunctuator

+ (NSString *)normalizeClause:(NSString *)clause {
    NSString *n = [[clause precomposedStringWithCanonicalMapping]
                   stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    n = [n lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
    while ([n containsString:@"  "]) {
        n = [n stringByReplacingOccurrencesOfString:@"  " withString:@" "];
    }
    return n;
}

+ (BOOL)isQuestionClause:(NSString *)clause language:(MVILanguage)language {
    NSString *c = [self normalizeClause:clause];
    if (c.length == 0) return NO;
    // Strip trailing filler punctuation if caller passed raw text
    while (c.length > 0 && [@".,;:" containsString:[c substringFromIndex:c.length - 1]]) {
        c = [[c substringToIndex:c.length - 1]
             stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (c.length == 0) return NO;

    if (language == MVILanguageEN) {
        NSArray<NSString *> *enStarters = @[
            @"who", @"what", @"when", @"where", @"why", @"how",
            @"is", @"are", @"am", @"was", @"were",
            @"do", @"does", @"did",
            @"can", @"could", @"will", @"would", @"shall", @"should",
            @"have", @"has", @"had", @"may", @"might"
        ];
        NSArray<NSString *> *enEndings = @[
            @"right", @"correct", @"okay", @"ok", @"isn't it", @"aren't you",
            @"don't you", @"doesn't it", @"can't you", @"won't you", @"didn't you"
        ];
        if (MVIStartsWithAny(c, enStarters)) return YES;
        if (MVIContainsBoundaryWord(c, enEndings) && [c containsString:@" "]) return YES;
        return NO;
    }

    // Vietnamese question detection: checks interrogative cores ANYWHERE in the clause
    // (start, middle, or end), while guarding indirect/negation statements.

    // 1. Indirect / negation statements that are NOT questions
    NSArray<NSString *> *nonQuestionPhrases = @[
        @"không biết tại sao", @"chả biết tại sao", @"chẳng biết tại sao",
        @"không biết làm sao", @"chả biết làm sao", @"chẳng biết làm sao",
        @"không biết ở đâu", @"không biết khi nào", @"không biết bao giờ",
        @"không biết cái gì", @"không biết gì", @"không hiểu tại sao", @"không hiểu sao",
        @"không có gì", @"chẳng có gì", @"chả có gì", @"không cần gì",
        @"không đi đâu", @"chẳng đi đâu", @"không làm gì", @"chẳng làm gì",
        @"không ăn gì", @"không nói gì", @"không có ai", @"chẳng có ai",
        @"không sao", @"chẳng sao", @"chưa sao", @"chả sao",
        @"làm gì có", @"làm gì mà", @"làm gì đâu"
    ];
    if (MVIContainsPhrase(c, nonQuestionPhrases)) {
        return NO;
    }

    NSArray<NSString *> *nonQuestionEndings = @[
        @"không có đâu", @"đâu có đâu", @"chẳng có đâu", @"chưa xong đâu", @"không được đâu",
        @"cũng không", @"vẫn không", @"sẽ không", @"đã không", @"lại không", @"chứ không", @"mà không",
        @"vẫn chưa", @"cũng chưa", @"vẫn còn chưa", @"chưa đâu", @"không đâu"
    ];
    if (MVIContainsBoundaryWord(c, nonQuestionEndings)) {
        return NO;
    }

    // 2. Interrogative cores that make a clause a question whether at start, middle, or end
    //    e.g. "sao mà có", "anh ơi tại sao lại thế", "cái này bao nhiêu tiền", "mày đang ở đâu rồi"
    NSArray<NSString *> *viQuestionCores = @[
        @"tại sao", @"vì sao", @"làm sao", @"ra sao",
        @"sao mà", @"sao lại", @"sao không", @"sao chưa", @"sao thế", @"sao vậy",
        @"sao cứ", @"sao phải", @"sao rồi", @"sao cơ", @"sao nhỉ", @"ơ sao", @"ủa sao",
        @"bao nhiêu", @"bao giờ", @"khi nào", @"lúc nào", @"ở đâu", @"đi đâu", @"từ đâu", @"đâu rồi",
        @"cái gì", @"chuyện gì", @"điều gì", @"gì thế", @"gì vậy", @"gì cơ", @"gì đấy", @"gì đó",
        @"làm gì", @"ăn gì", @"uống gì", @"mua gì", @"nói gì", @"hỏi gì", @"nghĩ gì", @"viết gì", @"xem gì",
        @"thế nào", @"như thế nào", @"cái nào", @"chỗ nào", @"người nào",
        @"ngày nào", @"tháng nào", @"năm nào", @"bên nào", @"kiểu nào",
        @"mấy giờ", @"thứ mấy", @"ngày mấy", @"tháng mấy", @"mấy người", @"mấy cái", @"mấy tuổi", @"giá mấy",
        @"có phải", @"phải không", @"đúng không", @"được không", @"có không", @"hay không",
        @"có ai", @"ai biết", @"ai là", @"là ai", @"của ai", @"cho hỏi", @"hỏi chút", @"hỏi tí"
    ];
    if (MVIContainsPhrase(c, viQuestionCores)) {
        // Guard "hôm nào / lúc nào" used as future promise ("hôm nào rảnh anh qua")
        if (([c hasPrefix:@"hôm nào "] || [c hasPrefix:@"lúc nào "]) &&
            !MVIContainsPhrase(c, @[@"không", @"chưa", @"thế", @"vậy", @"hả", @"à", @"nhỉ"])) {
            return NO;
        }
        return YES;
    }

    // 3. Question starters (e.g. "sao anh không nghe máy", "ủa đi đâu thế", "ai gọi đấy")
    NSArray<NSString *> *viStarters = @[
        @"sao", @"ủa", @"ai"
    ];
    if (MVIStartsWithAny(c, viStarters) && [c containsString:@" "]) {
        return YES;
    }

    // 4. Strong question endings
    NSArray<NSString *> *viStrongEndings = @[
        @"không vậy", @"không thế", @"không ạ", @"không anh", @"không em", @"không chị", @"không bạn",
        @"chưa vậy", @"chưa thế", @"chưa ạ", @"chưa anh", @"chưa em", @"chưa chị", @"chưa bạn",
        @"rồi à", @"rồi hả", @"vậy à", @"thế à", @"vậy hả", @"thế hả",
        @"đúng à", @"thật à", @"xong à", @"hết à", @"đi à", @"về à",
        @"đâu vậy", @"đâu thế", @"hả", @"hở"
    ];
    if (MVIContainsBoundaryWord(c, viStrongEndings)) {
        return YES;
    }

    // 5. Standalone "không" or "chưa" at end of a >= 2-word clause (e.g. "ăn cơm chưa", "đi chơi không")
    if ([c containsString:@" "] && (MVIContainsBoundaryWord(c, @[@"không", @"chưa"]))) {
        return YES;
    }

    if ([c containsString:@" không "] && ([c hasSuffix:@"ạ"] || [c hasSuffix:@"nhé"] || [c hasSuffix:@"vậy"] || [c hasSuffix:@"thế"] || [c hasSuffix:@"anh"] || [c hasSuffix:@"chị"] || [c hasSuffix:@"em"] || [c hasSuffix:@"bạn"] || [c hasSuffix:@"ơi"])) {
        return YES;
    }

    return NO;
}

+ (NSString *)emojiForClause:(NSString *)clause {
    NSString *c = [self normalizeClause:clause];
    if (c.length == 0) return @"😊";

    NSArray<NSArray *> *buckets = @[
        @[@[@"yêu", @"thương", @"nhớ", @"thích", @"tim", @"trái tim", @"hôn", @"crush", @"love", @"miss", @"heart"], @"❤️"],
        @[@[@"cười", @"haha", @"hihi", @"huhu", @"buồn cười", @"hài", @"vãi", @"chưởng", @"lol", @"funny"], @"😂"],
        @[@[@"buồn", @"khóc", @"tủi", @"chán", @"mệt", @"cô đơn", @"đau", @"sad", @"cry", @"tired"], @"😢"],
        @[@[@"giận", @"bực", @"tức", @"cay", @"ghét", @"bực mình", @"angry", @"mad"], @"😡"],
        @[@[@"ngạc nhiên", @"trời ơi", @"bất ngờ", @"ủa", @"sốc", @"wow", @"omg"], @"😮"],
        @[@[@"ok", @"ô kê", @"chốt", @"duyệt", @"đồng ý", @"chuẩn", @"like", @"tuyệt vời", @"ngon"], @"👍"],
        @[@[@"cảm ơn", @"cám ơn", @"thanks", @"thank", @"tks", @"biết ơn"], @"🙏"],
        @[@[@"ngủ", @"buồn ngủ", @"khuya", @"ngon giấc", @"sleep", @"night"], @"😴"],
        @[@[@"ăn", @"đói", @"cơm", @"phở", @"bánh", @"ngon quá", @"nhậu", @"bia", @"cà phê", @"trà sữa"], @"😋"],
        @[@[@"chúc mừng", @"sinh nhật", @"thắng", @"trúng", @"tiền", @"vui quá", @"party", @"happy"], @"🎉"],
        @[@[@"lửa", @"cháy", @"nóng", @"hot", @"fire"], @"🔥"],
        @[@[@"hoa", @"xinh", @"đẹp", @"flower"], @"🌸"],
    ];

    for (NSArray *bucket in buckets) {
        NSArray<NSString *> *kws = bucket[0];
        NSString *emoji = bucket[1];
        for (NSString *kw in kws) {
            if ([c containsString:kw]) {
                return emoji;
            }
        }
    }
    return @"😊";
}

+ (NSString *)applySpokenEmojiCommands:(NSString *)input {
    if (input.length == 0) return @"";
    NSString *pattern = @"(?:^|(?<=\\s))(?:thêm\\s+|chèn\\s+|đọc\\s+)?(?:chữ\\s+)?(?:icon|biểu\\s+cảm|ai\\s+con|ai\\s+còn|i\\s+con|ai\\s+cần)(?:\\s+(tim|trái\\s+tim|cười|khóc|buồn|giận|like|ok|hoa|lửa|ngủ|chúc\\s+mừng|cảm\\s+ơn))?(?=$|[\\s,.;:!?])";
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                        options:NSRegularExpressionCaseInsensitive
                                                                          error:nil];
    if (!re) return input;

    NSMutableString *out = [input mutableCopy];
    NSArray<NSTextCheckingResult *> *matches = [re matchesInString:out options:0 range:NSMakeRange(0, out.length)];
    for (NSTextCheckingResult *m in [matches reverseObjectEnumerator]) {
        NSRange fullRange = m.range;
        NSString *explicitHint = (m.numberOfRanges > 1 && m.range.location != NSNotFound && [m rangeAtIndex:1].location != NSNotFound)
            ? [out substringWithRange:[m rangeAtIndex:1]]
            : @"";
        NSString *context = explicitHint.length > 0
            ? explicitHint
            : [self lastClauseFromText:[out substringToIndex:fullRange.location]];
        NSString *emoji = [self emojiForClause:context];
        [out replaceCharactersInRange:fullRange withString:emoji];
    }
    return [out copy];
}

+ (NSString *)applyVoiceClearCommand:(NSString *)input {
    if (input.length == 0) return @"";
    NSString *s = [input precomposedStringWithCanonicalMapping];
    NSString *pat = @"(?:^|(?<=\\s))(?:x[oó][aá][\\s,.;:!?]*){3,}";
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat
                                                                        options:NSRegularExpressionCaseInsensitive
                                                                          error:nil];
    if (!re) return s;
    NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
    if (matches.count == 0) return s;
    NSTextCheckingResult *last = matches.lastObject;
    NSUInteger cutIdx = NSMaxRange(last.range);
    if (cutIdx >= s.length) return @"";
    return [[s substringFromIndex:cutIdx] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *MVIFormatVietnameseNumber(long long val) {
    BOOL neg = (val < 0);
    unsigned long long u = neg ? (unsigned long long)(-val) : (unsigned long long)val;
    NSString *digits = [NSString stringWithFormat:@"%llu", u];
    if (digits.length <= 3) {
        return neg ? [@"-" stringByAppendingString:digits] : digits;
    }
    NSMutableString *out = [NSMutableString string];
    NSUInteger rem = digits.length % 3;
    if (rem > 0) {
        [out appendString:[digits substringToIndex:rem]];
    }
    for (NSUInteger i = rem; i < digits.length; i += 3) {
        if (out.length > 0) [out appendString:@"."];
        [out appendString:[digits substringWithRange:NSMakeRange(i, 3)]];
    }
    return neg ? [@"-" stringByAppendingString:out] : [out copy];
}

+ (NSInteger)parseVietnameseInt:(NSString *)phrase {
    NSString *s = [[phrase precomposedStringWithCanonicalMapping]
                   stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (s.length == 0) return -1;
    s = [s lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];

    // Pure integer digits
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    if ([s rangeOfCharacterFromSet:nonDigits].location == NSNotFound) {
        return [s integerValue];
    }

    NSDictionary<NSString *, NSNumber *> *wordVal = @{
        @"không": @0, @"linh": @0, @"lẻ": @0,
        @"một": @1, @"mốt": @1,
        @"hai": @2, @"ba": @3,
        @"bốn": @4, @"tư": @4,
        @"năm": @5, @"lăm": @5, @"nhăm": @5,
        @"sáu": @6, @"sau": @6,
        @"bảy": @7, @"bẩy": @7,
        @"tám": @8, @"chín": @9,
        @"mười": @10, @"mươi": @10, @"mời": @10
    };

    NSArray<NSString *> *rawTokens = [s componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    for (NSString *t in rawTokens) {
        if (t.length > 0) [tokens addObject:t];
    }
    if (tokens.count == 0) return -1;

    NSInteger total = 0;
    NSInteger current = 0;
    BOOL sawNumber = NO;
    BOOL lastWasTram = NO;

    for (NSUInteger i = 0; i < tokens.count; i++) {
        NSString *t = tokens[i];
        if ([t rangeOfCharacterFromSet:nonDigits].location == NSNotFound) {
            NSInteger v = [t integerValue];
            current = (current > 0 && v < 10) ? (current * 10 + v) : (current + v);
            sawNumber = YES;
            lastWasTram = NO;
            continue;
        }
        if ([t isEqualToString:@"rưỡi"]) {
            if (lastWasTram) {
                total += 50;
                lastWasTram = NO;
                continue;
            }
            return -1;
        }
        if ([t isEqualToString:@"trăm"]) {
            if (current == 0) current = 1;
            total += current * 100;
            current = 0;
            sawNumber = YES;
            lastWasTram = YES;
            continue;
        }
        lastWasTram = NO;
        if ([t isEqualToString:@"mươi"] || [t isEqualToString:@"mời"]) {
            if (current == 0) current = 1;
            current = current * 10;
            sawNumber = YES;
            continue;
        }
        if ([t isEqualToString:@"mười"]) {
            // Handle misrecognized "ba mười" / "năm mười" -> 30 / 50 (when preceded by 2..9)
            if (current >= 2 && current <= 9) {
                current = current * 10;
            } else {
                current += 10;
            }
            sawNumber = YES;
            continue;
        }
        if ([t isEqualToString:@"linh"] || [t isEqualToString:@"lẻ"]) {
            continue;
        }
        NSNumber *num = wordVal[t];
        if (!num) return -1;
        NSInteger v = num.integerValue;
        if (current >= 10 && current % 10 == 0) {
            current += v;
        } else if (current > 0 && current < 10) {
            // Spoken shorthand like "hai lăm" (25), "ba mốt" (31), "hai sáu" (26)
            current = current * 10 + v;
        } else {
            current += v;
        }
        sawNumber = YES;
    }

    return sawNumber ? (total + current) : -1;
}

+ (NSString *)applyVietnameseMoneyAndYearNormalization:(NSString *)input {
    if (input.length == 0) return @"";
    NSString *s = input;

    NSString *wbL = @"(?:^|(?<=[\\s,.;:!?()\"\\n]))";
    NSString *wbR = @"(?=$|[\\s,.;:!?()\"\\n])";

    // Spoken Vietnamese number token sequence (digits or 0-999 words, including common ASR typos like "mời" for "mươi")
    NSString *viNumTok = @"(?:\\d+|không|một|mốt|hai|ba|bốn|tư|năm|lăm|nhăm|sáu|bảy|bẩy|tám|chín|mười|mươi|mời|trăm|linh|lẻ|rưỡi)";
    NSString *viNumSeq = [NSString stringWithFormat:@"(?:%@)(?:\\s+%@){0,6}", viNumTok, viNumTok];

    // 1. Years: "hai nghìn không trăm hai mươi sáu" / "hai không hai mươi sau" / "hai không không sáu" / "một chín chín tám"
    NSString *yearTailTok = @"(?:\\d{1,2}|không|linh|lẻ|một|mốt|hai|ba|bốn|tư|năm|lăm|nhăm|sáu|sau|bảy|bẩy|tám|chín|mười|mươi|mời)";
    NSString *yearTailSeq = [NSString stringWithFormat:@"(?:%@)(?:\\s+%@){0,3}", yearTailTok, yearTailTok];

    NSArray<NSArray *> *yearRules = @[
        @[[NSString stringWithFormat:@"%@hai\\s+(?:nghìn|ngàn)\\s+không\\s+trăm\\s+(%@)%@", wbL, yearTailSeq, wbR], @2000],
        @[[NSString stringWithFormat:@"%@hai\\s+không\\s+không\\s+(%@)%@", wbL, yearTailTok, wbR], @2000],
        @[[NSString stringWithFormat:@"%@hai\\s+không\\s+(%@)%@", wbL, yearTailSeq, wbR], @2000],
        @[[NSString stringWithFormat:@"%@một\\s+chín\\s+(%@)%@", wbL, yearTailSeq, wbR], @1900],
    ];
    for (NSArray *yr in yearRules) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:yr[0]
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:nil];
        if (!re) continue;
        NSInteger base = [yr[1] integerValue];
        NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
        if (matches.count == 0) continue;
        NSMutableString *m = [s mutableCopy];
        for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
            NSTextCheckingResult *match = matches[idx];
            if (match.numberOfRanges < 2) continue;
            NSString *tail = [s substringWithRange:[match rangeAtIndex:1]];
            NSInteger val = [self parseVietnameseInt:tail];
            if (val >= 0 && val <= 99) {
                NSString *full = [[s substringWithRange:match.range] lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
                if (val < 10 && ![full containsString:@"không không"] && ![full containsString:@"linh"] && ![full containsString:@"lẻ"]) {
                    continue;
                }
                [m replaceCharactersInRange:match.range withString:[NSString stringWithFormat:@"%ld", (long)(base + val)]];
            }
        }
        s = m;
    }

    // 2. Formatted millions first: "10.000.000" -> "10tr", "1.000.000" -> "1tr", "15.500.000" -> "15tr500"
    {
        NSArray<NSArray<NSString *> *> *fmtMillions = @[
            @[@"(?<![.,\\d])(\\d{1,4})[.,]000[.,]000(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?(?![.,\\d])", @"$1tr"],
            @[@"(?<![.,\\d])(\\d{1,4})[.,]([1-9]\\d{2})[.,]000(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?(?![.,\\d])", @"$1tr$2"],
            @[@"(?<![.,\\d])(\\d{1,4})[.,]([1-9])\\s*triệu(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?(?=$|[\\s,.;:!?()\"\\n])", @"$1tr$2"],
        ];
        for (NSArray<NSString *> *r in fmtMillions) {
            NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:r[0]
                                                                                options:NSRegularExpressionCaseInsensitive
                                                                                  error:nil];
            if (re) {
                s = [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:r[1]];
            }
        }
    }

    // 2a. <num> triệu rưỡi [đồng] -> <N>tr500
    {
        NSString *pat = [NSString stringWithFormat:@"%@(%@)\\s+triệu\\s+rưỡi(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?%@", wbL, viNumSeq, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSInteger v = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:1]]];
                    if (v > 0) {
                        [m replaceCharactersInRange:match.range withString:[NSString stringWithFormat:@"%ldtr500", (long)v]];
                    }
                }
                s = m;
            }
        }
    }
    // 2b. <num> triệu <subNum> [nghìn|ngàn|nhìn] [đồng] -> <N>tr<subNum>
    {
        NSString *pat = [NSString stringWithFormat:@"%@(%@)\\s+triệu\\s+(%@)(?:\\s+(?:nghìn|ngàn|nhìn))?(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?%@", wbL, viNumSeq, viNumSeq, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSInteger v = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:1]]];
                    NSInteger sub = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:2]]];
                    if (v > 0 && sub > 0 && sub < 1000) {
                        [m replaceCharactersInRange:match.range withString:[NSString stringWithFormat:@"%ldtr%ld", (long)v, (long)sub]];
                    }
                }
                s = m;
            }
        }
    }
    // 2c. <num> triệu [đồng] -> <N>tr
    {
        NSString *pat = [NSString stringWithFormat:@"%@(%@)\\s+triệu(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?%@", wbL, viNumSeq, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSInteger v = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:1]]];
                    if (v > 0) {
                        [m replaceCharactersInRange:match.range withString:[NSString stringWithFormat:@"%ldtr", (long)v]];
                    }
                }
                s = m;
            }
        }
    }

    // 3a. <num> nghìn/ngàn/nhìn rưỡi -> 1.500 / 15.500
    {
        NSString *pat = [NSString stringWithFormat:@"%@(%@)\\s+(?:nghìn|ngàn|nhìn)\\s+rưỡi(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?%@", wbL, viNumSeq, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSInteger v = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:1]]];
                    if (v > 0) {
                        [m replaceCharactersInRange:match.range withString:MVIFormatVietnameseNumber((long long)v * 1000LL + 500LL)];
                    }
                }
                s = m;
            }
        }
    }

    // 3b. <num> nghìn/ngàn/nhìn <subNum> trăm [sub2] -> e.g. "mười nghìn năm trăm" -> 10.500
    {
        NSString *pat = [NSString stringWithFormat:@"%@(%@)\\s+(?:nghìn|ngàn|nhìn)\\s+(%@\\s+trăm(?:\\s+%@)?)(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?%@", wbL, viNumSeq, viNumTok, viNumSeq, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSInteger v = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:1]]];
                    NSInteger sub = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:2]]];
                    if (v > 0 && sub >= 0 && sub < 1000) {
                        [m replaceCharactersInRange:match.range withString:MVIFormatVietnameseNumber((long long)v * 1000LL + (long long)sub)];
                    }
                }
                s = m;
            }
        }
    }

    // 3c. <num> nghìn/ngàn/nhìn -> e.g. "mười năm nghìn" -> 15.000, "một trăm năm mời nghìn" -> 150.000, "ba mười nghìn" -> 30.000
    {
        NSString *pat = [NSString stringWithFormat:@"%@(%@)\\s+(?:nghìn|ngàn|nhìn)(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?%@", wbL, viNumSeq, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSInteger v = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:1]]];
                    if (v > 0) {
                        [m replaceCharactersInRange:match.range withString:MVIFormatVietnameseNumber((long long)v * 1000LL)];
                    }
                }
                s = m;
            }
        }
    }

    // 4. <num> ca/k -> <N>k (e.g. "90 ca" -> "90k", "chín mươi ca" -> "90k")
    {
        NSString *pat = [NSString stringWithFormat:@"%@(%@)\\s+(?:ca|k)(?:\\s*(?:đồng|đ|₫|vnđ|vnd))?%@", wbL, viNumSeq, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSInteger v = [self parseVietnameseInt:[s substringWithRange:[match rangeAtIndex:1]]];
                    if (v > 0) {
                        [m replaceCharactersInRange:match.range withString:[NSString stringWithFormat:@"%ldk", (long)v]];
                    }
                }
                s = m;
            }
        }
    }

    // 5. Standalone compound Vietnamese numbers (2+ words with structural marker: trăm / mươi / mời / mười / lăm / mốt / nhăm)
    //    e.g. "ba mươi" -> 30, "ba mười" -> 30, "mười năm" -> 15, "một trăm năm mời" -> 150, "hai trăm lẻ năm" -> 205
    {
        NSString *standaloneTok = @"(?:không|một|mốt|hai|ba|bốn|tư|năm|lăm|nhăm|sáu|bảy|bẩy|tám|chín|mười|mươi|mời|trăm|linh|lẻ|rưỡi)";
        NSString *pat = [NSString stringWithFormat:@"%@((?:%@)(?:\\s+%@){1,6})%@", wbL, standaloneTok, standaloneTok, wbR];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        if (re) {
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count > 0) {
                NSSet<NSString *> *tensStarters = [NSSet setWithArray:@[@"hai", @"ba", @"bốn", @"tư", @"năm", @"sáu", @"bảy", @"bẩy", @"tám", @"chín"]];
                NSSet<NSString *> *units = [NSSet setWithArray:@[@"một", @"mốt", @"hai", @"ba", @"bốn", @"tư", @"năm", @"lăm", @"nhăm", @"sáu", @"bảy", @"bẩy", @"tám", @"chín"]];
                NSMutableString *m = [s mutableCopy];
                for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                    NSTextCheckingResult *match = matches[idx];
                    NSString *phrase = [s substringWithRange:[match rangeAtIndex:1]];
                    NSString *low = [[phrase precomposedStringWithCanonicalMapping] lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
                    NSArray<NSString *> *toks = [low componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    NSMutableArray<NSString *> *cleanToks = [NSMutableArray array];
                    for (NSString *t in toks) {
                        if (t.length > 0) [cleanToks addObject:t];
                    }
                    if (cleanToks.count < 2) continue;

                    // Validate structural number pattern so normal prose ("mời anh", "ba năm", "hai tư") isn't corrupted
                    BOOL hasStructure = NO;
                    BOOL validMoi = YES;
                    for (NSUInteger i = 0; i < cleanToks.count; i++) {
                        NSString *t = cleanToks[i];
                        if ([t isEqualToString:@"trăm"] || [t isEqualToString:@"mươi"]) {
                            hasStructure = YES;
                        } else if ([t isEqualToString:@"mời"]) {
                            if (i > 0 && [tensStarters containsObject:cleanToks[i - 1]]) {
                                hasStructure = YES;
                            } else {
                                validMoi = NO;
                                break;
                            }
                        } else if ([t isEqualToString:@"mười"]) {
                            if ((i > 0 && [tensStarters containsObject:cleanToks[i - 1]]) ||
                                (i + 1 < cleanToks.count && [units containsObject:cleanToks[i + 1]])) {
                                hasStructure = YES;
                            }
                        } else if (([t isEqualToString:@"lăm"] || [t isEqualToString:@"mốt"] || [t isEqualToString:@"nhăm"]) &&
                                   i > 0 && [tensStarters containsObject:cleanToks[i - 1]]) {
                            hasStructure = YES;
                        }
                    }
                    if (!hasStructure || !validMoi) continue;

                    NSInteger v = [self parseVietnameseInt:phrase];
                    if (v >= 10) {
                        [m replaceCharactersInRange:match.range withString:MVIFormatVietnameseNumber((long long)v)];
                    }
                }
                s = m;
            }
        }
    }

    return s;
}

+ (NSString *)applyMathSymbols:(NSString *)input language:(MVILanguage)language {
    if (input.length == 0) return @"";
    NSString *s = input;

    if (language == MVILanguageEN) {
        NSArray<NSArray<NSString *> *> *enMath = @[
            @[@"(\\d+(?:[.,]\\d+)?)\\s+percent\\b", @"$1%"],
            @[@"(\\d+(?:[.,]\\d+)?)\\s+plus\\s+(?=\\d)", @"$1 + "],
            @[@"(\\d+(?:[.,]\\d+)?)\\s+minus\\s+(?=\\d)", @"$1 - "],
            @[@"(\\d+(?:[.,]\\d+)?)\\s+(?:times|multiplied\\s+by)\\s+(?=\\d)", @"$1 × "],
            @[@"(\\d+(?:[.,]\\d+)?)\\s+divided\\s+by\\s+(?=\\d)", @"$1 ÷ "],
            @[@"(\\d+(?:[.,]\\d+)?)\\s+equals\\s+(?=\\d)", @"$1 = "],
        ];
        for (int pass = 0; pass < 3; pass++) {
            NSString *before = s;
            for (NSArray<NSString *> *rule in enMath) {
                NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:rule[0]
                                                                                    options:NSRegularExpressionCaseInsensitive
                                                                                      error:nil];
                if (re) {
                    s = [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:rule[1]];
                }
            }
            if ([s isEqualToString:before]) break;
        }
        return s;
    }

    // 1. Convert Vietnamese spoken digits (0-10) when directly next to a math operator (cộng/trừ/nhân/chia/bằng)
    NSDictionary<NSString *, NSString *> *viNum = @{
        @"không": @"0", @"một": @"1", @"hai": @"2", @"ba": @"3",
        @"bốn": @"4", @"tư": @"4", @"năm": @"5", @"lăm": @"5",
        @"sáu": @"6", @"bảy": @"7", @"bẩy": @"7", @"tám": @"8",
        @"chín": @"9", @"mười": @"10"
    };
    NSString *numWordPat = @"(không|một|hai|ba|bốn|tư|năm|lăm|sáu|bảy|bẩy|tám|chín|mười)";
    NSString *opWordPat = @"(?:cộng|trừ|nhân|chia|bằng|\\+|-|×|÷|=)";

    NSRegularExpression *beforeOpRe = [NSRegularExpression regularExpressionWithPattern:
        [NSString stringWithFormat:@"(?:^|(?<=[\\s,.;:!?()]))%@(?=\\s+%@)", numWordPat, opWordPat]
                                                                                options:NSRegularExpressionCaseInsensitive
                                                                                  error:nil];
    NSRegularExpression *afterOpRe = [NSRegularExpression regularExpressionWithPattern:
        [NSString stringWithFormat:@"(?<=%@\\s)%@(?=$|[\\s,.;:!?()])", opWordPat, numWordPat]
                                                                               options:NSRegularExpressionCaseInsensitive
                                                                                 error:nil];
    for (int pass = 0; pass < 4; pass++) {
        NSString *before = s;
        for (NSRegularExpression *re in @[beforeOpRe, afterOpRe]) {
            if (!re) continue;
            NSArray<NSTextCheckingResult *> *matches = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
            if (matches.count == 0) continue;
            NSMutableString *m = [s mutableCopy];
            for (NSInteger idx = (NSInteger)matches.count - 1; idx >= 0; idx--) {
                NSRange r = matches[idx].range;
                NSString *tok = [[s substringWithRange:r] lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"vi_VN"]];
                NSString *digit = viNum[tok];
                if (digit) {
                    [m replaceCharactersInRange:r withString:digit];
                }
            }
            s = m;
        }
        if ([s isEqualToString:before]) break;
    }

    // 2. Replace explicit spoken math signs and operators between numbers
    NSString *wbL = @"(?:^|(?<=[\\s,.;:!?()\"\\n]))";
    NSString *wbR = @"(?=$|[\\s,.;:!?()\"\\n])";
    NSArray<NSArray<NSString *> *> *viMath = @[
        @[[NSString stringWithFormat:@"%@dấu\\s+cộng%@", wbL, wbR], @" + "],
        @[[NSString stringWithFormat:@"%@dấu\\s+trừ%@", wbL, wbR], @" - "],
        @[[NSString stringWithFormat:@"%@dấu\\s+nhân%@", wbL, wbR], @" × "],
        @[[NSString stringWithFormat:@"%@dấu\\s+chia%@", wbL, wbR], @" ÷ "],
        @[[NSString stringWithFormat:@"%@dấu\\s+bằng%@", wbL, wbR], @" = "],
        @[@"(\\d+(?:[.,]\\d+)?)\\s+phần\\s+trăm(?=$|[\\s,.;:!?()])", @"$1%"],
        @[@"(\\d+(?:[.,]\\d+)?)\\s+cộng\\s+(?=\\d)", @"$1 + "],
        @[@"(\\d+(?:[.,]\\d+)?)\\s+trừ\\s+(?=\\d)", @"$1 - "],
        @[@"(\\d+(?:[.,]\\d+)?)\\s+(?:nhân|nhân\\s+với)\\s+(?=\\d)", @"$1 × "],
        @[@"(\\d+(?:[.,]\\d+)?)\\s+(?:chia|chia\\s+cho)\\s+(?=\\d)", @"$1 ÷ "],
        @[@"(\\d+(?:[.,]\\d+)?)\\s+bằng\\s+(?=\\d)", @"$1 = "],
    ];

    for (int pass = 0; pass < 4; pass++) {
        NSString *before = s;
        for (NSArray<NSString *> *rule in viMath) {
            NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:rule[0]
                                                                                options:NSRegularExpressionCaseInsensitive
                                                                                  error:nil];
            if (re) {
                s = [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:rule[1]];
            }
        }
        if ([s isEqualToString:before]) break;
    }

    return s;
}

+ (NSString *)applyCustomReplacements:(NSString *)input {
    if (input.length == 0) return @"";
    NSArray<NSDictionary<NSString *, NSString *> *> *rules = [MVIConfig shared].customReplacements;
    if (rules.count == 0) return input;

    // Sort longest spoken phrase first so multi-word rules match before single words
    NSArray<NSDictionary<NSString *, NSString *> *> *sorted = [rules sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSUInteger la = [a[@"from"] length];
        NSUInteger lb = [b[@"from"] length];
        if (la > lb) return NSOrderedAscending;
        if (la < lb) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    NSString *s = input;
    for (NSDictionary *rule in sorted) {
        NSString *from = [rule[@"from"] isKindOfClass:[NSString class]] ? [rule[@"from"] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
        NSString *to = [rule[@"to"] isKindOfClass:[NSString class]] ? rule[@"to"] : @"";
        if (from.length == 0) continue;
        NSString *escaped = [NSRegularExpression escapedPatternForString:from];
        NSString *pat = [NSString stringWithFormat:@"(?:^|(?<=[\\s,.;:!?()\"\\n]))%@(?=$|[\\s,.;:!?()\"\\n])", escaped];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:nil];
        if (re) {
            NSString *escapedTemplate = [NSRegularExpression escapedTemplateForString:to];
            s = [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:escapedTemplate];
        }
    }
    return s;
}

+ (NSString *)applySpokenPunctuationCommands:(NSString *)input language:(MVILanguage)language {
    if (input.length == 0) return @"";
    NSString *s = [input precomposedStringWithCanonicalMapping];
    s = [self applyCustomReplacements:s];
    if (language == MVILanguageVI) {
        s = [self applyVietnameseMoneyAndYearNormalization:s];
    }
    s = [self applyMathSymbols:s language:language];

    NSArray<NSArray<NSString *> *> *rules = nil;
    if (language == MVILanguageEN) {
        rules = @[
            // pattern (regex, case-insensitive) , replacement
            @[@"\\bquestion\\s+mark\\b", @"?"],
            @[@"\\bexclamation\\s+(?:mark|point)\\b", @"!"],
            @[@"\\bfull\\s+stop\\b", @"."],
            @[@"\\bperiod\\b", @"."],
            @[@"\\bsemi\\s*-?\\s*colon\\b", @";"],
            @[@"\\bcolon\\b", @":"],
            @[@"\\bcomma\\b", @","],
            @[@"\\bdot\\s+dot\\s+dot\\b", @"..."],
            @[@"\\bellipsis\\b", @"..."],
            @[@"\\bnew\\s+paragraph\\b", @"\n\n"],
            @[@"\\bnew\\s+line\\b", @"\n"],
            @[@"\\bnewline\\b", @"\n"],
            @[@"\\bopen\\s+parenthes(?:is|es)\\b", @"("],
            @[@"\\bclose\\s+parenthes(?:is|es)\\b", @")"],
            @[@"\\bopen\\s+quote\\b", @"\""],
            @[@"\\bclose\\s+quote\\b", @"\""],
            @[@"\\bdash\\b", @" - "],
            @[@"\\bhyphen\\b", @"-"],
        ];
    } else {
        // Longest / most explicit phrases first so partial words never eat longer phrases.
        // Avoid converting Vietnamese nouns/verbs such as "chấm công", "chấm điểm",
        // "nước chấm", "chấm dứt", "chấm bài", "phẩy tay".
        NSString *wbL = @"(?:^|(?<=[\\s,.;:!?()\"\\n]))";
        NSString *wbR = @"(?=$|[\\s,.;:!?()\"\\n])";

        rules = @[
            // Normalize slang / misrecognized phrases to "wtf"
            @[[NSString stringWithFormat:@"%@ơ\\s+đ[iìị][t]?\\s+m[eéẹ]%@", wbL, wbR], @"wtf"],
            @[[NSString stringWithFormat:@"%@đ[iìị][t]?\\s+m[eéẹ]%@", wbL, wbR], @"wtf"],
            @[[NSString stringWithFormat:@"%@ơ\\s+đi\\s+mé%@", wbL, wbR], @"wtf"],
            @[[NSString stringWithFormat:@"%@đi\\s+mé%@", wbL, wbR], @"wtf"],

            @[[NSString stringWithFormat:@"%@dấu\\s+chấm\\s+hỏi%@", wbL, wbR], @"?"],
            @[[NSString stringWithFormat:@"%@chấm\\s+hỏi%@", wbL, wbR], @"?"],
            @[[NSString stringWithFormat:@"%@dấu\\s+hỏi\\s+chấm%@", wbL, wbR], @"?"],
            @[[NSString stringWithFormat:@"%@hỏi\\s+chấm%@", wbL, wbR], @"?"],
            @[[NSString stringWithFormat:@"%@dấu\\s+hỏi%@", wbL, wbR], @"?"],

            @[[NSString stringWithFormat:@"%@dấu\\s+chấm\\s+than%@", wbL, wbR], @"!"],
            @[[NSString stringWithFormat:@"%@chấm\\s+than%@", wbL, wbR], @"!"],
            @[[NSString stringWithFormat:@"%@dấu\\s+chấm\\s+cảm%@", wbL, wbR], @"!"],
            @[[NSString stringWithFormat:@"%@chấm\\s+cảm%@", wbL, wbR], @"!"],

            @[[NSString stringWithFormat:@"%@dấu\\s+chấm\\s+phẩy%@", wbL, wbR], @";"],
            @[[NSString stringWithFormat:@"%@chấm\\s+phẩy%@", wbL, wbR], @";"],

            @[[NSString stringWithFormat:@"%@dấu\\s+ba\\s+chấm%@", wbL, wbR], @"..."],
            @[[NSString stringWithFormat:@"%@ba\\s+chấm%@", wbL, wbR], @"..."],

            @[[NSString stringWithFormat:@"%@dấu\\s+hai\\s+chấm%@", wbL, wbR], @":"],
            @[[NSString stringWithFormat:@"%@hai\\s+chấm%@", wbL, wbR], @":"],

            // Handle Apple Speech outputting literal "dấu ," / "dấu ." / "dấu ?"
            @[[NSString stringWithFormat:@"%@dấu\\s*,[.,;!?]*", wbL], @","],
            @[[NSString stringWithFormat:@"%@dấu\\s*\\?[.,;!?]*", wbL], @"?"],
            @[[NSString stringWithFormat:@"%@dấu\\s*![.,;!?]*", wbL], @"!"],
            @[[NSString stringWithFormat:@"%@dấu\\s*\\.[.,;!?]*", wbL], @"."],

            @[[NSString stringWithFormat:@"%@dấu\\s+chấm\\s+câu%@[.,;!?]*", wbL, wbR], @"."],
            @[[NSString stringWithFormat:@"%@chấm\\s+câu%@[.,;!?]*", wbL, wbR], @"."],
            @[[NSString stringWithFormat:@"%@dấu\\s+chấm%@[.,;!?]*", wbL, wbR], @"."],
            @[[NSString stringWithFormat:@"%@dấu\\s+phẩy%@[.,;!?]*", wbL, wbR], @","],
            @[[NSString stringWithFormat:@"%@hô\\s+phẩy%@[.,;!?]*", wbL, wbR], @","],

            @[[NSString stringWithFormat:@"%@xuống\\s+dòng\\s+đi%@", wbL, wbR], @"\n"],
            @[[NSString stringWithFormat:@"%@xuống\\s+hàng\\s+đi%@", wbL, wbR], @"\n"],
            @[[NSString stringWithFormat:@"%@xuống\\s+dòng%@", wbL, wbR], @"\n"],
            @[[NSString stringWithFormat:@"%@xuống\\s+hàng%@", wbL, wbR], @"\n"],
            @[[NSString stringWithFormat:@"%@dòng\\s+mới%@", wbL, wbR], @"\n"],
            @[[NSString stringWithFormat:@"%@dấu\\s+cách%@", wbL, wbR], @" "],
            @[[NSString stringWithFormat:@"%@cách\\s+ra%@", wbL, wbR], @" "],
            @[[NSString stringWithFormat:@"%@mở\\s+ngoặc\\s+kép%@", wbL, wbR], @"\""],
            @[[NSString stringWithFormat:@"%@đóng\\s+ngoặc\\s+kép%@", wbL, wbR], @"\""],
            @[[NSString stringWithFormat:@"%@mở\\s+ngoặc%@", wbL, wbR], @"("],
            @[[NSString stringWithFormat:@"%@đóng\\s+ngoặc%@", wbL, wbR], @")"],
            @[[NSString stringWithFormat:@"%@dấu\\s+gạch\\s+ngang%@", wbL, wbR], @" - "],
            @[[NSString stringWithFormat:@"%@gạch\\s+ngang%@", wbL, wbR], @" - "],

            // Standalone "chấm" — skip common Vietnamese compound words before/after.
            @[[NSString stringWithFormat:@"(?<!nước\\s)(?<!mắm\\s)(?<!đồ\\s)(?<!gia\\s)(?<!tương\\s)(?<!muối\\s)(?<!được\\s)(?<!bị\\s)%@chấm(?!\\s+(?:công|điểm|bài|dứt|mút|thi|hỏi|than|cảm|phẩy|nước|mắm|muối|ớt|tương|cà|đỏ|đen|bi))%@[.,;!?]*", wbL, wbR], @"."],

            // Standalone "phẩy" — skip "phẩy tay", "phẩy lông", "phẩy bụi", "phẩy nước", "dấy phẩy".
            @[[NSString stringWithFormat:@"%@phẩy(?!\\s+(?:tay|lông|bụi|nước|gió|quạt))%@[.,;!?]*", wbL, wbR], @","],
        ];
    }

    for (NSArray<NSString *> *rule in rules) {
        NSError *err = nil;
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:rule[0]
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:&err];
        if (re && !err) {
            s = [re stringByReplacingMatchesInString:s
                                             options:0
                                               range:NSMakeRange(0, s.length)
                                        withTemplate:rule[1]];
        }
    }
    return s;
}

+ (BOOL)isExclamationClause:(NSString *)clause language:(MVILanguage)language {
    NSString *c = [self normalizeClause:clause];
    if (c.length == 0) return NO;
    if (language == MVILanguageEN) {
        NSArray<NSString *> *enExclaim = @[
            @"awesome", @"amazing", @"wow", @"omg", @"fantastic", @"bravo",
            @"congratulations", @"congrats", @"incredible", @"unbelievable",
            @"oh my god", @"what a", @"so good", @"so nice", @"watch out", @"hurry up"
        ];
        for (NSString *ex in enExclaim) {
            if ([c containsString:ex]) return YES;
        }
        return NO;
    }

    // 1. Câu cảm thán (bộc lộ cảm xúc mạnh): từ cảm thán mở đầu
    NSArray<NSString *> *viExclaimStarters = @[
        @"ôi", @"ối", @"ái", @"chao ôi", @"trời ơi", @"ối giời ơi", @"trời đất ơi",
        @"hỡi ơi", @"than ôi", @"ui da", @"ui trời", @"chúc mừng", @"hoan hô",
        @"trời ạ", @"chết rồi", @"ối dồi ôi", @"trời ơi đất hỡi"
    ];
    if (MVIStartsWithAny(c, viExclaimStarters)) {
        return YES;
    }

    // 2. Cụm từ cảm thán trong câu
    NSArray<NSString *> *viExclaimPhrases = @[
        @"trời ơi", @"ối giời ơi", @"ối dồi ôi", @"chao ôi", @"tuyệt vời",
        @"xuất sắc", @"đỉnh quá", @"đỉnh thật", @"đỉnh cao", @"quá đã", @"quá đỉnh",
        @"quá tuyệt", @"quá trời", @"quá chừng", @"quá đi", @"quá luôn",
        @"chết mất", @"vãi chưởng", @"vãi nồi", @"khủng khiếp", @"thật tuyệt",
        @"ngon quá", @"hay quá", @"đẹp quá", @"vui quá", @"sướng quá",
        @"buồn quá", @"mệt quá", @"đau quá", @"nóng quá", @"lạnh quá",
        @"cay quá", @"tức quá", @"chán quá", @"nhớ quá", @"thương quá",
        @"yêu quá", @"ghét quá", @"sợ quá", @"xinh quá", @"dễ thương quá",
        @"nhanh quá", @"chậm quá", @"rẻ quá", @"đắt quá", @"muộn quá",
        @"sớm quá", @"khó quá", @"dễ quá", @"đông quá", @"vắng quá",
        @"to quá", @"nhỏ quá", @"nhiều quá", @"ít quá", @"xa quá", @"gần quá",
        @"lắm luôn", @"ghê luôn", @"ghê thật", @"thích quá", @"đã quá"
    ];
    for (NSString *ex in viExclaimPhrases) {
        if ([c containsString:ex]) return YES;
    }

    // 3. Kết thúc bằng "quá" / "quá trời" / "thật đấy" / "biết bao" / "biết chừng nào" (tránh câu phủ định)
    if (![c containsString:@"không "] && ![c containsString:@"chẳng "] && ![c containsString:@"chưa "]) {
        if (MVIContainsBoundaryWord(c, @[@"quá", @"thật đấy", @"biết bao", @"biết chừng nào", @"xiết bao"])) {
            return YES;
        }
    }

    return NO;
}

+ (BOOL)isStrongImperativeClause:(NSString *)clause language:(MVILanguage)language {
    NSString *c = [self normalizeClause:clause];
    if (c.length == 0) return NO;
    if (language == MVILanguageEN) {
        NSArray<NSString *> *enImp = @[@"stop", @"hurry", @"watch out", @"be careful", @"don't", @"never", @"do it now"];
        return MVIStartsWithAny(c, enImp);
    }

    // Câu cầu khiến:
    // - Đề nghị nhẹ nhàng ("nhờ", "vui lòng", "làm ơn", "... nhé", "... nha", "... hộ mình") -> dấu '.'
    if (MVIStartsWithAny(c, @[@"vui lòng", @"làm ơn", @"xin mời", @"nhờ", @"giúp"]) ||
        MVIContainsBoundaryWord(c, @[@"nhé", @"nha", @"nhá", @"hộ mình", @"giúp mình", @"hộ anh", @"hộ em", @"giúp anh", @"giúp em"])) {
        return NO;
    }

    // - Mệnh lệnh / thúc giục / cảnh báo mạnh -> dấu '!'
    NSArray<NSString *> *viStrongStarters = @[
        @"hãy", @"đừng", @"chớ", @"cấm", @"mau", @"nhanh lên", @"dừng lại",
        @"cẩn thận", @"coi chừng", @"cố lên", @"tiến lên", @"nghe đây",
        @"nhìn kìa", @"xem kìa", @"đợi đã", @"chờ đã", @"bỏ ra", @"tránh ra",
        @"im đi", @"thôi đi", @"tắt ngay", @"mở ngay", @"dậy đi", @"ngủ đi"
    ];
    if (MVIStartsWithAny(c, viStrongStarters)) {
        return YES;
    }

    NSArray<NSString *> *viStrongEndings = @[
        @"ngay đi", @"ngay lập tức", @"lên nào", @"đi thôi", @"về thôi",
        @"nhanh lên", @"cố lên", @"cẩn thận đấy", @"đừng quên nhé"
    ];
    if (MVIContainsBoundaryWord(c, viStrongEndings)) {
        return YES;
    }

    return NO;
}

+ (NSString *)endMarkForClause:(NSString *)clause language:(MVILanguage)language {
    // 1. Nghi vấn (Hỏi) & Cầu khiến dạng hỏi ("... được không?") -> ?
    if ([self isQuestionClause:clause language:language]) return @"?";
    // 2. Cảm thán (Bộc lộ cảm xúc) & Cầu khiến mạnh (Mệnh lệnh, cảnh báo) -> !
    if ([self isExclamationClause:clause language:language]) return @"!";
    if ([self isStrongImperativeClause:clause language:language]) return @"!";
    // 3. Trần thuật (Kể, thông báo) & Cầu khiến nhẹ nhàng (Đề nghị lịch sự) -> .
    return @".";
}

+ (NSString *)applyVietnameseSemanticBreaks:(NSString *)input {
    if (input.length < 10) return input;
    NSString *s = input;
    NSArray<NSString *> *commaBefore = @[
        @"nhưng mà", @"nhưng", @"tuy nhiên", @"vì vậy", @"cho nên", @"nếu không",
        @"mà lại", @"hay là", @"hoặc là", @"còn lại", @"sau đó", @"thế nên", @"với lại"
    ];
    for (NSString *kw in commaBefore) {
        NSString *pat = [NSString stringWithFormat:@"(?<![,.;:!?\\n])\\s+(%@)(?=\\s)", kw];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:nil];
        if (re) {
            s = [re stringByReplacingMatchesInString:s
                                             options:0
                                               range:NSMakeRange(0, s.length)
                                        withTemplate:@", $1"];
        }
    }

    // If a mid-stream Vietnamese question particle is followed by another clause, turn it into '?'
    NSArray<NSString *> *midQuestion = @[@"phải không", @"đúng không", @"được không"];
    for (NSString *q in midQuestion) {
        NSString *pat = [NSString stringWithFormat:@"\\b(%@)(?=\\s+(?!nhỉ|à|nhé|ạ)[\\p{L}])", q];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:nil];
        if (re) {
            s = [re stringByReplacingMatchesInString:s
                                             options:0
                                               range:NSMakeRange(0, s.length)
                                        withTemplate:@"$1 ?"];
        }
    }
    return s;
}

+ (NSString *)cleanupSpacingAndCase:(NSString *)input language:(MVILanguage)language {
    if (input.length == 0) return @"";
    NSString *s = input;

    NSArray<NSArray<NSString *> *> *fixes = @[
        // Collapse horizontal spaces (keep newlines)
        @[@"[ \\t]{2,}", @" "],
        // Remove space before punctuation EXCEPT '?' (user prefers a space before '?')
        @[@"\\s+([,.;:!\\)])", @"$1"],
        // Ensure exactly one space before '?' when preceded by a non-space char
        @[@"([^\\s\\n])\\s*\\?", @"$1 ?"],
        // Remove space right after opening paren
        @[@"\\(\\s+", @"("],
        // Remove spaces around newline
        @[@" *\\n *", @"\n"],
        // Collapse noisy duplicate punctuation while keeping ellipsis "..."
        @[@",\\s*,+", @","],
        @[@",\\s*([.?!:;])", @"$1"],
        @[@"([.?!:;])\\s*,", @"$1"],
        @[@"\\.{4,}", @"..."],
        @[@"\\.{2}(?!\\.)", @"."],
        @[@"\\?{2,}", @"?"],
        @[@"!{2,}", @"!"],
        // Ensure single space after punctuation when followed by a word char (Unicode aware)
        @[@"([,.;:!?])([^\\s,.;:!?\\)\\]\"\\n])", @"$1 $2"],
        // Preserve spacing after ellipsis if next char is letter/digit
        @[@"(\\.\\.\\.)([^\\s\\)\\]\"\\n])", @"$1 $2"],
    ];

    for (NSArray<NSString *> *fix in fixes) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:fix[0]
                                                                            options:0
                                                                              error:nil];
        if (re) {
            s = [re stringByReplacingMatchesInString:s
                                             options:0
                                               range:NSMakeRange(0, s.length)
                                        withTemplate:fix[1]];
        }
    }

    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (s.length == 0) return @"";

    // Capitalize start of text and first letter after . ? ! or newline (Unicode/Vietnamese safe)
    NSLocale *locale = [NSLocale localeWithLocaleIdentifier:(language == MVILanguageEN ? @"en_US" : @"vi_VN")];
    NSCharacterSet *letters = [NSCharacterSet letterCharacterSet];
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    BOOL shouldCap = YES;

    NSUInteger idx = 0;
    while (idx < s.length) {
        NSRange range = [s rangeOfComposedCharacterSequenceAtIndex:idx];
        NSString *ch = [s substringWithRange:range];
        unichar first = [ch characterAtIndex:0];

        if (shouldCap && [letters characterIsMember:first]) {
            [out appendString:[ch uppercaseStringWithLocale:locale]];
            shouldCap = NO;
        } else {
            [out appendString:ch];
            if (first == '.' || first == '?' || first == '!' || first == '\n') {
                shouldCap = YES;
            } else if (![[NSCharacterSet whitespaceCharacterSet] characterIsMember:first] &&
                       first != '"' && first != '(') {
                shouldCap = NO;
            }
        }
        idx = NSMaxRange(range);
    }

    return [out copy];
}

+ (NSString *)lastClauseFromText:(NSString *)text {
    NSCharacterSet *delims = [NSCharacterSet characterSetWithCharactersInString:@".?!\n"];
    NSRange r = [text rangeOfCharacterFromSet:delims options:NSBackwardsSearch];
    if (r.location == NSNotFound) return text;
    return [text substringFromIndex:NSMaxRange(r)];
}

+ (NSString *)formatTranscription:(SFTranscription *)transcription
                         language:(MVILanguage)language
                          isFinal:(BOOL)isFinal
                       smartPause:(BOOL)smartPause
                  commaThreshold:(double)commaThreshold
                  periodThreshold:(double)periodThreshold {
    NSArray<SFTranscriptionSegment *> *segments = transcription.segments;
    if (segments.count == 0) {
        return [self formatText:transcription.formattedString language:language isFinal:isFinal];
    }

    NSMutableString *builder = [NSMutableString string];
    double prevEnd = -1.0;

    for (NSUInteger i = 0; i < segments.count; i++) {
        SFTranscriptionSegment *seg = segments[i];
        NSString *word = seg.substring ?: @"";
        if (word.length == 0) continue;

        if (i > 0 && smartPause && prevEnd >= 0.0) {
            double gap = seg.timestamp - prevEnd;
            if (!MVIEndsWithPunctuation(builder)) {
                NSString *clause = [[self lastClauseFromText:builder]
                                    stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                NSArray<NSString *> *clauseWords = clause.length > 0
                    ? [clause componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
                    : @[];
                if (gap >= periodThreshold && clauseWords.count >= 2) {
                    [builder appendString:[self endMarkForClause:clause language:language]];
                } else if (gap >= commaThreshold && clauseWords.count >= 3) {
                    if ([self isQuestionClause:clause language:language]) {
                        [builder appendString:@"?"];
                    } else {
                        [builder appendString:@","];
                    }
                }
            }
        }

        if (builder.length > 0 && ![builder hasSuffix:@" "] && ![builder hasSuffix:@"\n"]) {
            [builder appendString:@" "];
        }
        [builder appendString:word];

        double segEnd = seg.timestamp + MAX(seg.duration, 0.0);
        if (segEnd > prevEnd) {
            prevEnd = segEnd;
        }
    }

    NSString *cleared = [self applyVoiceClearCommand:builder];
    if (cleared.length == 0) return @"";
    NSString *result = [self applySpokenEmojiCommands:cleared];
    result = [self applySpokenPunctuationCommands:result language:language];
    if (language == MVILanguageVI && smartPause) {
        result = [self applyVietnameseSemanticBreaks:result];
    }
    result = [self cleanupSpacingAndCase:result language:language];

    if (isFinal && result.length > 0 && !MVIEndsWithPunctuation(result)) {
        NSString *clause = [self lastClauseFromText:result];
        NSString *mark = [self endMarkForClause:clause language:language];
        if ([mark isEqualToString:@"?"]) {
            result = [result stringByAppendingString:@" ? "];
        } else {
            result = [result stringByAppendingString:mark];
        }
    } else if ([result hasSuffix:@"?"]) {
        if (![result hasSuffix:@" ?"]) {
            result = [[result substringToIndex:result.length - 1] stringByAppendingString:@" ? "];
        } else {
            result = [result stringByAppendingString:@" "];
        }
    }

    return result;
}

+ (NSString *)formatText:(NSString *)rawText
                language:(MVILanguage)language
                 isFinal:(BOOL)isFinal {
    if (rawText.length == 0) return @"";
    NSString *cleared = [self applyVoiceClearCommand:rawText];
    if (cleared.length == 0) return @"";
    NSString *result = [self applySpokenEmojiCommands:cleared];
    result = [self applySpokenPunctuationCommands:result language:language];
    result = [self cleanupSpacingAndCase:result language:language];

    if (isFinal && result.length > 0 && !MVIEndsWithPunctuation(result)) {
        NSString *clause = [self lastClauseFromText:result];
        NSString *mark = [self endMarkForClause:clause language:language];
        if ([mark isEqualToString:@"?"]) {
            result = [result stringByAppendingString:@" ? "];
        } else {
            result = [result stringByAppendingString:mark];
        }
    } else if ([result hasSuffix:@"?"]) {
        if (![result hasSuffix:@" ?"]) {
            result = [[result substringToIndex:result.length - 1] stringByAppendingString:@" ? "];
        } else {
            result = [result stringByAppendingString:@" "];
        }
    }
    return result;
}

@end
