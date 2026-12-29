#import "MVITinyASREngine.h"
#import "MVIPunctuator.h"
#import "MVIOfflinePackManager.h"
#import "MVIHabitMemory.h"
#import "tinyasr.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <sys/sysctl.h>
#import <zlib.h>

static NSString *const kTinyASRBaseURL = @"https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/";

static void MVITinyASRGCDParallelFor(void *user, size_t n, tinyasr_task task, void *ctx) {
    (void)user;
    dispatch_apply_f(n, DISPATCH_APPLY_AUTO, ctx, task);
}

static uint32_t MVIPerfCoreCount(void) {
    uint32_t count = 0;
    size_t size = sizeof(count);
    if (sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, NULL, 0) == 0 && count > 0) {
        return MIN(count, 4);
    }
    return 2;
}

static BOOL MVIDecompressGzipFile(NSString *srcPath, NSString *dstPath) {
    gzFile gz = gzopen(srcPath.UTF8String, "rb");
    if (!gz) return NO;
    FILE *out = fopen(dstPath.UTF8String, "wb");
    if (!out) {
        gzclose(gz);
        return NO;
    }
    uint8_t buf[65536];
    int n = 0;
    BOOL ok = YES;
    while ((n = gzread(gz, buf, sizeof(buf))) > 0) {
        if (fwrite(buf, 1, (size_t)n, out) != (size_t)n) {
            ok = NO;
            break;
        }
    }
    if (n < 0) ok = NO;
    fclose(out);
    gzclose(gz);
    if (!ok) {
        [[NSFileManager defaultManager] removeItemAtPath:dstPath error:nil];
    }
    return ok;
}

@interface MVITinyASREngine ()
@property (nonatomic, assign) tinyasr_models *loadedModels;
@property (nonatomic, assign) MVILanguage loadedLanguage;
@property (nonatomic, assign) tinyasr_session *activeSession;
@property (nonatomic, assign, readwrite) BOOL isDownloading;
@property (nonatomic, assign, readwrite) BOOL isSessionActive;

@property (nonatomic, strong) dispatch_queue_t asrQueue;
@property (nonatomic, strong) AVAudioEngine *audioEngine;
@property (nonatomic, strong) AVAudioConverter *converter;
@property (nonatomic, strong) AVAudioFormat *targetFormat;
@property (nonatomic, assign) NSTimeInterval sessionStartTime;

@property (nonatomic, strong) NSMutableArray<NSDictionary *> *committedWords;
@property (nonatomic, copy) NSString *currentPartialText;
@property (nonatomic, copy, nullable) void (^updateHandler)(NSString *, NSString *, NSArray<MVITranscriptSegment *> *, BOOL);
@property (nonatomic, copy, nullable) void (^levelHandler)(float, NSTimeInterval);
@end

@implementation MVITinyASREngine

+ (instancetype)shared {
    static MVITinyASREngine *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MVITinyASREngine alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0);
        _asrQueue = dispatch_queue_create("com.neon.voicevi.tinyasr", attr);
        _committedWords = [NSMutableArray array];
        _targetFormat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32
                                                         sampleRate:16000.0
                                                           channels:1
                                                        interleaved:NO];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleMemoryOrBackground)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleMemoryOrBackground)
                                                     name:UIApplicationDidEnterBackgroundNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self cancelLiveSession];
    [self unloadModels];
}

- (void)handleMemoryOrBackground {
    if (!self.isSessionActive) {
        [self unloadModels];
    }
}

#pragma mark - Model Paths & Management

- (NSString *)modelsDirectory {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *root = paths.firstObject ?: NSTemporaryDirectory();
    NSString *dir = [[root stringByAppendingPathComponent:@"VoiceVI"] stringByAppendingPathComponent:@"TinyASR"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)vadPath {
    return [[self modelsDirectory] stringByAppendingPathComponent:@"silero_vad.onnx"];
}

- (NSString *)modelFileNameForLanguage:(MVILanguage)language {
    return (language == MVILanguageEN) ? @"en-ru-uk.tzf" : @"vi.tzf";
}

- (NSString *)modelPathForLanguage:(MVILanguage)language {
    return [[self modelsDirectory] stringByAppendingPathComponent:[self modelFileNameForLanguage:language]];
}

- (BOOL)isModelInstalledForLanguage:(MVILanguage)language {
    NSFileManager *fm = [NSFileManager defaultManager];
    return [fm fileExistsAtPath:[self vadPath]] && [fm fileExistsAtPath:[self modelPathForLanguage:language]];
}

- (int64_t)installedModelsSizeBytes {
    NSString *dir = [self modelsDirectory];
    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil];
    int64_t total = 0;
    for (NSString *f in files) {
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:[dir stringByAppendingPathComponent:f] error:nil];
        total += (int64_t)[attrs fileSize];
    }
    return total;
}

- (void)downloadSingleGzFile:(NSString *)remoteName
                      toPath:(NSString *)destPath
                  completion:(void (^)(BOOL ok, NSString * _Nullable errMsg))completion {
    if ([[NSFileManager defaultManager] fileExistsAtPath:destPath]) {
        completion(YES, nil);
        return;
    }
    NSURL *url = [NSURL URLWithString:[kTinyASRBaseURL stringByAppendingString:remoteName]];
    if (!url) {
        completion(NO, @"URL model không hợp lệ.");
        return;
    }
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
    cfg.timeoutIntervalForRequest = 60.0;
    cfg.timeoutIntervalForResource = 300.0;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];
    NSURLSessionDownloadTask *task = [session downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        if (error || !location) {
            completion(NO, error.localizedDescription ?: @"Tải thất bại.");
            return;
        }
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
            completion(NO, [NSString stringWithFormat:@"HTTP %ld khi tải %@", (long)http.statusCode, remoteName]);
            return;
        }
        NSString *tmpOut = [destPath stringByAppendingString:@".tmp"];
        BOOL ok = MVIDecompressGzipFile(location.path, tmpOut);
        if (!ok) {
            completion(NO, [NSString stringWithFormat:@"Lỗi giải nén %@", remoteName]);
            return;
        }
        [[NSFileManager defaultManager] removeItemAtPath:destPath error:nil];
        NSError *mvErr = nil;
        BOOL moved = [[NSFileManager defaultManager] moveItemAtPath:tmpOut toPath:destPath error:&mvErr];
        if (!moved) {
            [[NSFileManager defaultManager] removeItemAtPath:tmpOut error:nil];
            completion(NO, mvErr.localizedDescription ?: @"Lỗi lưu model.");
            return;
        }
        completion(YES, nil);
    }];
    [task resume];
}

- (void)downloadModelForLanguage:(MVILanguage)language
                        progress:(void (^_Nullable)(float progress, NSString *status))progressBlock
                      completion:(void (^_Nullable)(BOOL success, NSString *message))completion {
    if (self.isDownloading) {
        if (completion) completion(NO, @"Đang tải model TinyASR...");
        return;
    }
    // Check free disk space (>= 150 MB required for download + decompression)
    NSDictionary *fsAttrs = [[NSFileManager defaultManager] attributesOfFileSystemForPath:[self modelsDirectory] error:nil];
    unsigned long long freeBytes = [fsAttrs[NSFileSystemFreeSize] unsignedLongLongValue];
    if (freeBytes > 0 && freeBytes < (150ULL * 1024ULL * 1024ULL)) {
        if (completion) completion(NO, @"Bộ nhớ máy còn dưới 150MB, không đủ để tải TinyASR.");
        return;
    }

    self.isDownloading = YES;
    if (progressBlock) {
        dispatch_async(dispatch_get_main_queue(), ^{ progressBlock(0.1f, @"Đang tải Silero VAD (~2MB)..."); });
    }

    __weak typeof(self) weakSelf = self;
    [self downloadSingleGzFile:@"silero_vad.onnx.gz" toPath:[self vadPath] completion:^(BOOL vadOK, NSString *vadErr) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (!vadOK) {
            self.isDownloading = NO;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(NO, [NSString stringWithFormat:@"Lỗi tải VAD: %@", vadErr ?: @""]);
            });
            return;
        }
        NSString *modelGz = [[self modelFileNameForLanguage:language] stringByAppendingString:@".gz"];
        if (progressBlock) {
            dispatch_async(dispatch_get_main_queue(), ^{
                progressBlock(0.35f, [NSString stringWithFormat:@"Đang tải Telegram TinyASR (%@ ~36MB)...",
                                      (language == MVILanguageEN ? @"EN" : @"VI")]);
            });
        }
        [self downloadSingleGzFile:modelGz toPath:[self modelPathForLanguage:language] completion:^(BOOL mOK, NSString *mErr) {
            self.isDownloading = NO;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (mOK) {
                    if (progressBlock) progressBlock(1.0f, @"Đã cài xong Telegram TinyASR!");
                    if (completion) completion(YES, @"Đã tải xong Telegram TinyASR (Offline 100%)");
                } else {
                    if (completion) completion(NO, [NSString stringWithFormat:@"Lỗi tải model: %@", mErr ?: @""]);
                }
            });
        }];
    }];
}

- (void)removeAllModels {
    [self cancelLiveSession];
    [self unloadModels];
    NSString *dir = [self modelsDirectory];
    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil];
    for (NSString *f in files) {
        [[NSFileManager defaultManager] removeItemAtPath:[dir stringByAppendingPathComponent:f] error:nil];
    }
}

- (void)unloadModels {
    dispatch_async(self.asrQueue, ^{
        if (self.activeSession) {
            tinyasr_session_free(self.activeSession);
            self.activeSession = NULL;
        }
        if (self.loadedModels) {
            tinyasr_free(self.loadedModels);
            self.loadedModels = NULL;
        }
    });
}

#pragma mark - Live Streaming Recognition

- (BOOL)ensureLoadedModelsForLanguage:(MVILanguage)language errorMsg:(NSString **)errorMsg {
    if (self.loadedModels && self.loadedLanguage == language) {
        return YES;
    }
    if (self.loadedModels) {
        tinyasr_free(self.loadedModels);
        self.loadedModels = NULL;
    }
    NSString *asrPath = [self modelPathForLanguage:language];
    NSString *vadPath = [self vadPath];
    char errBuf[512] = {0};
    tinyasr_models *m = tinyasr_load_file(asrPath.UTF8String, vadPath.UTF8String, errBuf, sizeof(errBuf));
    if (!m) {
        if (errorMsg) {
            *errorMsg = [NSString stringWithUTF8String:errBuf] ?: @"Không nạp được model TinyASR.";
        }
        return NO;
    }
    tinyasr_set_parallel_for(m, MVITinyASRGCDParallelFor, NULL, MVIPerfCoreCount());
    self.loadedModels = m;
    self.loadedLanguage = language;
    return YES;
}

- (void)processEventsJSON:(const char *)jsonCString language:(MVILanguage)language isFinal:(BOOL)isFinal {
    if (!jsonCString || jsonCString[0] == '\0') return;
    NSData *data = [NSData dataWithBytes:jsonCString length:strlen(jsonCString)];
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![obj isKindOfClass:[NSArray class]]) return;

    BOOL changed = NO;
    for (id ev in (NSArray *)obj) {
        if (![ev isKindOfClass:[NSDictionary class]]) continue;
        NSString *type = ev[@"type"];
        if ([type isEqualToString:@"commit"]) {
            NSArray *words = ev[@"words"];
            if ([words isKindOfClass:[NSArray class]] && words.count > 0) {
                [self.committedWords addObjectsFromArray:words];
                self.currentPartialText = @"";
                changed = YES;
            }
        } else if ([type isEqualToString:@"replace"]) {
            NSArray *words = ev[@"words"];
            if ([words isKindOfClass:[NSArray class]]) {
                [self.committedWords removeAllObjects];
                [self.committedWords addObjectsFromArray:words];
                self.currentPartialText = @"";
                changed = YES;
            }
        } else if ([type isEqualToString:@"partial"]) {
            NSMutableString *p = [NSMutableString string];
            for (NSString *k in @[@"open", @"tail"]) {
                NSArray *arr = ev[k];
                if (![arr isKindOfClass:[NSArray class]]) continue;
                for (id w in arr) {
                    NSString *t = [w isKindOfClass:[NSDictionary class]] ? w[@"text"] : nil;
                    if ([t isKindOfClass:[NSString class]] && t.length > 0) {
                        if (p.length > 0 && ![t hasPrefix:@"\n"]) [p appendString:@" "];
                        [p appendString:t];
                    }
                }
            }
            self.currentPartialText = p;
            changed = YES;
        }
    }

    if (!changed && !isFinal) return;

    NSMutableString *rawBuilder = [NSMutableString string];
    NSMutableArray<MVITranscriptSegment *> *segments = [NSMutableArray array];
    NSMutableString *segBuf = [NSMutableString string];
    NSTimeInterval segStart = 0;
    NSTimeInterval segEnd = 0;

    for (NSUInteger i = 0; i < self.committedWords.count; i++) {
        NSDictionary *w = self.committedWords[i];
        NSString *t = [w[@"text"] isKindOfClass:[NSString class]] ? w[@"text"] : @"";
        if (t.length == 0) continue;
        NSTimeInterval st = [w[@"start"] doubleValue];
        NSTimeInterval en = [w[@"end"] doubleValue];

        if (rawBuilder.length > 0 && ![t hasPrefix:@"\n"] && ![rawBuilder hasSuffix:@"\n"]) {
            [rawBuilder appendString:@" "];
        }
        [rawBuilder appendString:t];

        if (segBuf.length == 0) segStart = st;
        if (segBuf.length > 0 && ![t hasPrefix:@"\n"]) [segBuf appendString:@" "];
        [segBuf appendString:t];
        segEnd = MAX(segEnd, en);

        if (segBuf.length >= 48 || i == self.committedWords.count - 1) {
            MVITranscriptSegment *s = [[MVITranscriptSegment alloc] init];
            s.startTime = segStart;
            s.endTime = segEnd;
            s.rawText = [segBuf copy];
            s.cleanText = [MVIPunctuator formatText:s.rawText language:language isFinal:NO];
            [segments addObject:s];
            segBuf = [NSMutableString string];
        }
    }

    if (!isFinal && self.currentPartialText.length > 0) {
        if (rawBuilder.length > 0) [rawBuilder appendString:@" "];
        [rawBuilder appendString:self.currentPartialText];
    }

    NSString *rawText = [rawBuilder copy];
    NSString *cleanText = [MVIPunctuator formatText:rawText language:language isFinal:isFinal];
    cleanText = [[MVIOfflinePackManager shared] applyOfflineDictionaryToText:cleanText language:language];
    cleanText = [[MVIHabitMemory shared] applyHabitCasingToText:cleanText];

    void (^cb)(NSString *, NSString *, NSArray<MVITranscriptSegment *> *, BOOL) = self.updateHandler;
    if (cb) {
        dispatch_async(dispatch_get_main_queue(), ^{
            cb(rawText, cleanText, segments, isFinal);
        });
    }
}

- (BOOL)startLiveSessionForLanguage:(MVILanguage)language
                       contextTitle:(nullable NSString *)contextTitle
                           onUpdate:(void (^)(NSString *, NSString *, NSArray<MVITranscriptSegment *> *, BOOL))onUpdate
                            onLevel:(void (^)(float, NSTimeInterval))onLevel
                              error:(NSError **)error {
    if (![self isModelInstalledForLanguage:language]) {
        if (error) {
            *error = [NSError errorWithDomain:@"MVITinyASR" code:1 userInfo:@{
                NSLocalizedDescriptionKey: @"Chưa tải model Telegram TinyASR. Vào Cài đặt → Tải model TinyASR."
            }];
        }
        return NO;
    }

    __block BOOL loaded = NO;
    __block NSString *loadErr = nil;
    dispatch_sync(self.asrQueue, ^{
        loaded = [self ensureLoadedModelsForLanguage:language errorMsg:&loadErr];
        if (!loaded) return;

        if (self.activeSession) {
            tinyasr_session_free(self.activeSession);
            self.activeSession = NULL;
        }
        [self.committedWords removeAllObjects];
        self.currentPartialText = @"";

        const char *langCode = (language == MVILanguageEN) ? "en" : "vi";
        char errBuf[512] = {0};
        self.activeSession = tinyasr_session_new(self.loadedModels, langCode, NULL, 4, 0, errBuf, sizeof(errBuf));
        if (!self.activeSession) {
            loaded = NO;
            loadErr = [NSString stringWithUTF8String:errBuf] ?: @"Không tạo được phiên TinyASR.";
            return;
        }

        // Feed habit memory + custom dictionary into TinyASR BPE context biasing
        NSMutableArray<NSString *> *ctxTerms = [NSMutableArray array];
        for (NSDictionary *rule in [MVIConfig shared].customReplacements) {
            NSString *f = rule[@"from"];
            if ([f isKindOfClass:[NSString class]] && f.length > 0) [ctxTerms addObject:f];
        }
        if ([MVIConfig shared].habitMemoryEnabled) {
            [ctxTerms addObjectsFromArray:[[MVIHabitMemory shared] topSuggestedPhrases:20]];
        }
        NSString *desc = [ctxTerms componentsJoinedByString:@", "];
        if (contextTitle.length > 0 || desc.length > 0) {
            tinyasr_session_set_context(self.activeSession,
                                        contextTitle.length > 0 ? contextTitle.UTF8String : NULL,
                                        desc.length > 0 ? desc.UTF8String : NULL,
                                        NULL,
                                        1.5f);
        }
    });

    if (!loaded) {
        if (error) {
            *error = [NSError errorWithDomain:@"MVITinyASR" code:2 userInfo:@{
                NSLocalizedDescriptionKey: loadErr ?: @"Lỗi khởi tạo TinyASR."
            }];
        }
        return NO;
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *sessErr = nil;
    [session setCategory:AVAudioSessionCategoryPlayAndRecord
                    mode:AVAudioSessionModeSpokenAudio
                 options:AVAudioSessionCategoryOptionDefaultToSpeaker | AVAudioSessionCategoryOptionAllowBluetooth
                   error:&sessErr];
    [session overrideOutputAudioPort:AVAudioSessionPortOverrideSpeaker error:nil];
    [session setActive:YES error:&sessErr];
    if (sessErr) {
        if (error) *error = sessErr;
        return NO;
    }

    self.updateHandler = onUpdate;
    self.levelHandler = onLevel;
    self.audioEngine = [[AVAudioEngine alloc] init];
    AVAudioInputNode *inputNode = self.audioEngine.inputNode;
    AVAudioFormat *inFmt = [inputNode outputFormatForBus:0];
    if (!inFmt || inFmt.sampleRate <= 0 || inFmt.channelCount == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MVITinyASR" code:3 userInfo:@{
                NSLocalizedDescriptionKey: @"Không lấy được định dạng micro."
            }];
        }
        return NO;
    }
    self.converter = [[AVAudioConverter alloc] initFromFormat:inFmt toFormat:self.targetFormat];
    self.sessionStartTime = [NSDate timeIntervalSinceReferenceDate];
    self.isSessionActive = YES;

    __weak typeof(self) weakSelf = self;
    [inputNode removeTapOnBus:0];
    [inputNode installTapOnBus:0 bufferSize:2048 format:inFmt block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !self.isSessionActive) return;

        // RMS meter for live waveform
        if (buffer.floatChannelData && buffer.frameLength > 0) {
            float *d = buffer.floatChannelData[0];
            float sum = 0.0f;
            for (AVAudioFrameCount i = 0; i < buffer.frameLength; i++) sum += d[i] * d[i];
            float norm = MIN(MAX(sqrtf(sum / (float)buffer.frameLength) * 6.5f, 0.0f), 1.0f);
            NSTimeInterval dur = [NSDate timeIntervalSinceReferenceDate] - self.sessionStartTime;
            void (^lvlCb)(float, NSTimeInterval) = self.levelHandler;
            if (lvlCb) {
                dispatch_async(dispatch_get_main_queue(), ^{ lvlCb(norm, dur); });
            }
        }

        // Resample to 16kHz Mono Float32 and push into tinyasr_session_push
        double ratio = 16000.0 / inFmt.sampleRate;
        AVAudioFrameCount outCap = (AVAudioFrameCount)ceil((double)buffer.frameLength * ratio) + 64;
        AVAudioPCMBuffer *outBuf = [[AVAudioPCMBuffer alloc] initWithPCMFormat:self.targetFormat frameCapacity:outCap];
        if (!outBuf) return;

        __block BOOL consumed = NO;
        NSError *convErr = nil;
        [self.converter convertToBuffer:outBuf error:&convErr withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount inNumberOfPackets, AVAudioConverterInputStatus *outStatus) {
            if (consumed) {
                *outStatus = AVAudioConverterInputStatus_NoDataNow;
                return nil;
            }
            consumed = YES;
            *outStatus = AVAudioConverterInputStatus_HaveData;
            return buffer;
        }];

        if (!convErr && outBuf.frameLength > 0 && outBuf.floatChannelData) {
            NSData *pcmCopy = [NSData dataWithBytes:outBuf.floatChannelData[0] length:outBuf.frameLength * sizeof(float)];
            dispatch_async(self.asrQueue, ^{
                if (!self.activeSession || !self.isSessionActive) return;
                const char *evJSON = tinyasr_session_push(self.activeSession, (const float *)pcmCopy.bytes, pcmCopy.length / sizeof(float));
                [self processEventsJSON:evJSON language:language isFinal:NO];
            });
        }
    }];

    [self.audioEngine prepare];
    NSError *startErr = nil;
    [self.audioEngine startAndReturnError:&startErr];
    if (startErr) {
        self.isSessionActive = NO;
        if (error) *error = startErr;
        return NO;
    }
    return YES;
}

- (void)stopAudioCapture {
    if (self.audioEngine) {
        if (self.audioEngine.isRunning) [self.audioEngine stop];
        @try { [self.audioEngine.inputNode removeTapOnBus:0]; } @catch (NSException *ignored) {}
        self.audioEngine = nil;
    }
    self.converter = nil;
    [[AVAudioSession sharedInstance] setActive:NO
                                   withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                         error:nil];
}

- (void)stopLiveSession {
    if (!self.isSessionActive) return;
    self.isSessionActive = NO;
    [self stopAudioCapture];

    MVILanguage lang = self.loadedLanguage;
    dispatch_async(self.asrQueue, ^{
        if (self.activeSession) {
            const char *evJSON = tinyasr_session_finish(self.activeSession);
            [self processEventsJSON:evJSON language:lang isFinal:YES];
            tinyasr_session_free(self.activeSession);
            self.activeSession = NULL;
        }
    });
}

- (void)cancelLiveSession {
    self.isSessionActive = NO;
    self.updateHandler = nil;
    self.levelHandler = nil;
    [self stopAudioCapture];
    dispatch_async(self.asrQueue, ^{
        if (self.activeSession) {
            tinyasr_session_free(self.activeSession);
            self.activeSession = NULL;
        }
    });
}

@end
