#import "MVIOfflinePackManager.h"
#import <Speech/Speech.h>

static NSString *const kOfflinePackURL = @"https://raw.githubusercontent.com/duynamlaocai/MessengerVoiceVI/main/data/offline_pack_vi_en.json";

@interface MVIOfflinePackManager () <NSURLSessionDownloadDelegate>
@property (nonatomic, strong) NSDictionary *packData;
@property (nonatomic, assign, readwrite) BOOL isDownloading;
@property (nonatomic, copy, nullable) void (^progressHandler)(float progress, NSString *status);
@property (nonatomic, copy, nullable) void (^completionHandler)(BOOL success, NSString *message);
@end

@implementation MVIOfflinePackManager

+ (instancetype)shared {
    static MVIOfflinePackManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MVIOfflinePackManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self loadPackFromDisk];
    }
    return self;
}

- (NSString *)packFilePath {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *dir = [paths.firstObject stringByAppendingPathComponent:@"MessengerVoiceVI"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"offline_pack_vi_en.json"];
}

- (BOOL)isPackInstalled {
    return self.packData != nil && [[NSFileManager defaultManager] fileExistsAtPath:[self packFilePath]];
}

- (NSString *)packVersion {
    return self.packData[@"version"] ?: @"1.0";
}

- (NSUInteger)entryCount {
    NSDictionary *vi = self.packData[@"vi_replacements"];
    NSDictionary *en = self.packData[@"en_replacements"];
    return vi.count + en.count;
}

- (BOOL)isAppleOnDeviceSupportedForLanguage:(MVILanguage)language {
    if (@available(iOS 13.0, *)) {
        NSString *loc = (language == MVILanguageEN) ? @"en-US" : @"vi-VN";
        SFSpeechRecognizer *rec = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:loc]];
        return rec.supportsOnDeviceRecognition;
    }
    return NO;
}

- (void)loadPackFromDisk {
    NSData *data = [NSData dataWithContentsOfFile:[self packFilePath]];
    if (!data) {
        self.packData = nil;
        return;
    }
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([json isKindOfClass:[NSDictionary class]]) {
        self.packData = json;
    }
}

- (NSDictionary *)builtInSeedPack {
    return @{
        @"version": @"1.0-local",
        @"vi_replacements": @{
            @"ô kê": @"ok",
            @"o kê": @"ok",
            @"ko": @"không",
            @"k": @"không",
            @"đc": @"được",
            @"dc": @"được",
            @"mik": @"mình",
            @"mng": @"mọi người",
            @"ntn": @"như thế nào",
            @"bn": @"bao nhiêu",
            @"ib": @"inbox",
            @"rep": @"trả lời",
            @"alô": @"alo",
            @"a lô": @"alo",
            @"cảm ưn": @"cảm ơn"
        },
        @"en_replacements": @{
            @"gonna": @"going to",
            @"wanna": @"want to"
        }
    };
}

- (void)installSeedPack {
    NSDictionary *seed = [self builtInSeedPack];
    NSData *data = [NSJSONSerialization dataWithJSONObject:seed options:NSJSONWritingPrettyPrinted error:nil];
    if (data) {
        [data writeToFile:[self packFilePath] atomically:YES];
        self.packData = seed;
    }
}

- (void)downloadOfflinePackWithProgress:(void (^)(float, NSString *))progressBlock
                             completion:(void (^)(BOOL, NSString *))completion {
    if (self.isDownloading) return;
    self.isDownloading = YES;
    self.progressHandler = progressBlock;
    self.completionHandler = completion;

    if (progressBlock) {
        dispatch_async(dispatch_get_main_queue(), ^{
            progressBlock(0.05f, @"Đang kết nối tải gói Offline...");
        });
    }

    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.timeoutIntervalForRequest = 12.0;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
    NSURL *url = [NSURL URLWithString:kOfflinePackURL];
    NSURLSessionDownloadTask *task = [session downloadTaskWithURL:url];
    [task resume];
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
      didWriteData:(int64_t)bytesWritten
 totalBytesWritten:(int64_t)totalBytesWritten
totalBytesExpectedToWrite:(int64_t)totalBytesExpectedToWrite {
    float p = (totalBytesExpectedToWrite > 0)
        ? MIN(MAX((float)totalBytesWritten / (float)totalBytesExpectedToWrite, 0.1f), 0.95f)
        : 0.5f;
    if (self.progressHandler) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.progressHandler(p, [NSString stringWithFormat:@"Đang tải gói Offline... %.0f%%", p * 100.0f]);
        });
    }
}

- (void)URLSession:(NSURLSession *)session
      downloadTask:(NSURLSessionDownloadTask *)downloadTask
didFinishDownloadingToURL:(NSURL *)location {
    NSData *data = [NSData dataWithContentsOfURL:location];
    NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if ([json isKindOfClass:[NSDictionary class]] && json[@"vi_replacements"]) {
        [data writeToFile:[self packFilePath] atomically:YES];
        self.packData = json;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.isDownloading = NO;
            if (self.progressHandler) self.progressHandler(1.0f, @"Đã tải xong gói Offline");
            if (self.completionHandler) {
                self.completionHandler(YES, [NSString stringWithFormat:@"Đã tải gói Offline v%@ (%lu mục).",
                                             self.packVersion, (unsigned long)self.entryCount]);
            }
            self.progressHandler = nil;
            self.completionHandler = nil;
        });
        return;
    }

    // Fallback to built-in seed if remote JSON unavailable.
    [self installSeedPack];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.isDownloading = NO;
        if (self.progressHandler) self.progressHandler(1.0f, @"Đã cài gói Offline mặc định");
        if (self.completionHandler) {
            self.completionHandler(YES, [NSString stringWithFormat:@"Đã cài gói Offline nội bộ (%lu mục).",
                                         (unsigned long)self.entryCount]);
        }
        self.progressHandler = nil;
        self.completionHandler = nil;
    });
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (!error) return;
    // Install built-in seed so user still has offline pack even without internet.
    [self installSeedPack];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.isDownloading = NO;
        if (self.progressHandler) self.progressHandler(1.0f, @"Đã cài gói Offline nội bộ");
        if (self.completionHandler) {
            self.completionHandler(YES, [NSString stringWithFormat:@"Không có mạng — đã cài gói Offline nội bộ (%lu mục).",
                                         (unsigned long)self.entryCount]);
        }
        self.progressHandler = nil;
        self.completionHandler = nil;
    });
}

- (void)removeOfflinePack {
    [[NSFileManager defaultManager] removeItemAtPath:[self packFilePath] error:nil];
    self.packData = nil;
}

- (NSString *)applyOfflineDictionaryToText:(NSString *)text language:(MVILanguage)language {
    if (text.length == 0 || !self.packData) return text;
    NSDictionary *map = (language == MVILanguageEN) ? self.packData[@"en_replacements"] : self.packData[@"vi_replacements"];
    if (![map isKindOfClass:[NSDictionary class]] || map.count == 0) return text;

    NSString *out = text;
    for (NSString *key in map) {
        NSString *val = map[key];
        if (![key isKindOfClass:[NSString class]] || ![val isKindOfClass:[NSString class]]) continue;
        NSString *escaped = [NSRegularExpression escapedPatternForString:key];
        NSString *pattern = [NSString stringWithFormat:@"(?:^|(?<=\\s))%@(?=$|[\\s,.;:!?])", escaped];
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:nil];
        if (re) {
            out = [re stringByReplacingMatchesInString:out
                                               options:0
                                                 range:NSMakeRange(0, out.length)
                                          withTemplate:val];
        }
    }
    return out;
}

@end
