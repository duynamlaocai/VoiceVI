#import "MVISpeechEngine.h"
#import "MVIPunctuator.h"
#import "MVIOfflinePackManager.h"
#import "MVIHabitMemory.h"
#import "MVIRecordingStore.h"
#import "MVITinyASREngine.h"
#import <AVFoundation/AVFoundation.h>
#import <Speech/Speech.h>

@interface MVISpeechEngine () <AVAudioRecorderDelegate, AVAudioPlayerDelegate>
@property (nonatomic, assign, readwrite) MVIState state;
@property (nonatomic, strong, readwrite) NSURL *lastAudioFileURL;
@property (nonatomic, assign, readwrite) NSTimeInterval lastAudioDuration;

@property (nonatomic, strong) AVAudioEngine *audioEngine;
@property (nonatomic, strong) SFSpeechRecognizer *speechRecognizer;
@property (nonatomic, strong) SFSpeechAudioBufferRecognitionRequest *recognitionRequest;
@property (nonatomic, strong) SFSpeechRecognitionTask *recognitionTask;

@property (nonatomic, strong) AVAudioRecorder *audioRecorder;
@property (nonatomic, strong) AVAudioPlayer *audioPlayer;
@property (nonatomic, strong) NSTimer *meterTimer;
@property (nonatomic, copy, nullable) void (^playbackCompletion)(BOOL playing);
@property (nonatomic, assign) NSTimeInterval sessionStartTime;
@property (nonatomic, copy) NSString *latestFormattedText;
@property (nonatomic, assign) BOOL usingWhisperFallback;
@property (nonatomic, assign) BOOL usingTinyASR;
@property (nonatomic, assign) BOOL finalizedOnce;
@end

@implementation MVISpeechEngine

- (instancetype)init {
    self = [super init];
    if (self) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleAudioInterruption:)
                                                     name:AVAudioSessionInterruptionNotification
                                                   object:nil];
    }
    return self;
}

- (void)handleAudioInterruption:(NSNotification *)note {
    NSUInteger type = [note.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue];
    if (type == AVAudioSessionInterruptionTypeBegan && self.state != MVIStateIdle) {
        // Safely stop & preserve recording when a phone call or system audio interrupts
        dispatch_async(dispatch_get_main_queue(), ^{
            [self stop];
        });
    }
}

- (void)archiveCompletedRecordingWithAudioURL:(nullable NSURL *)audioURL
                                     duration:(NSTimeInterval)duration
                                     language:(MVILanguage)lang
                                     provider:(NSString *)provider
                                        model:(NSString *)model
                                      rawText:(NSString *)rawText
                                    cleanText:(NSString *)cleanText
                                     segments:(NSArray<MVITranscriptSegment *> *)segments {
    if (rawText.length == 0 && cleanText.length == 0 && !audioURL) return;
    MVIRecordingRecord *rec = [[MVIRecordingRecord alloc] init];
    rec.recordID = NSUUID.UUID.UUIDString;
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"dd/MM HH:mm";
    NSString *title = [cleanText.length > 0 ? cleanText : rawText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (title.length > 36) title = [[title substringToIndex:36] stringByAppendingString:@"..."];
    rec.name = title.length > 0 ? title : [NSString stringWithFormat:@"Ghi âm %@", [df stringFromDate:[NSDate date]]];
    rec.audioRelativePath = audioURL ? audioURL.lastPathComponent : @"";
    rec.duration = MAX(duration, 0.0);
    rec.createdAt = [[NSDate date] timeIntervalSince1970];
    if (audioURL) {
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:audioURL.path error:nil];
        rec.fileSizeBytes = (int64_t)[attrs fileSize];
    }
    rec.languageCode = (lang == MVILanguageEN) ? @"en" : @"vi";
    rec.providerName = provider ?: @"Apple Speech";
    rec.modelName = model ?: @"";
    rec.rawTranscript = rawText ?: @"";
    rec.cleanTranscript = cleanText ?: @"";
    rec.segments = segments ?: @[];
    rec.status = @"completed";
    [[MVIRecordingStore shared] saveRecord:rec];
}

+ (NSString *)hostAppName {
    NSBundle *b = [NSBundle mainBundle];
    NSString *name = [b objectForInfoDictionaryKey:@"CFBundleDisplayName"]
                  ?: [b objectForInfoDictionaryKey:@"CFBundleName"]
                  ?: @"ứng dụng này";
    return [name isKindOfClass:[NSString class]] ? name : @"ứng dụng này";
}

+ (BOOL)hasSpeechRecognitionUsageDescription {
    id val = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSSpeechRecognitionUsageDescription"];
    return [val isKindOfClass:[NSString class]] && ((NSString *)val).length > 0;
}

+ (BOOL)hasMicrophoneUsageDescription {
    id val = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSMicrophoneUsageDescription"];
    return [val isKindOfClass:[NSString class]] && ((NSString *)val).length > 0;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_meterTimer invalidate];
    _meterTimer = nil;
    if (_audioPlayer) {
        [_audioPlayer stop];
        _audioPlayer = nil;
    }
    if (_audioEngine) {
        if (_audioEngine.isRunning) {
            [_audioEngine stop];
        }
        @try {
            [_audioEngine.inputNode removeTapOnBus:0];
        } @catch (NSException *ignored) {}
        _audioEngine = nil;
    }
    _recognitionRequest = nil;
    _recognitionTask = nil;
    _audioRecorder = nil;
    _delegate = nil;
}

- (void)updateState:(MVIState)state status:(NSString *)status {
    self.state = state;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate speechEngine:self didChangeState:state statusText:status];
    });
}

- (void)emitError:(NSString *)message needsPlistHelp:(BOOL)needsPlistHelp {
    self.state = MVIStateIdle;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate speechEngine:self didFailWithError:message needsPlistHelp:needsPlistHelp];
        [self.delegate speechEngine:self didChangeState:MVIStateIdle statusText:@"Bấm hoặc bấm giữ để ghi âm"];
    });
}

- (void)configureAudioSessionForRecord:(NSError **)error {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    AVAudioSessionCategoryOptions opts = AVAudioSessionCategoryOptionDefaultToSpeaker |
                                         AVAudioSessionCategoryOptionAllowBluetooth;
    [session setCategory:AVAudioSessionCategoryPlayAndRecord
                    mode:AVAudioSessionModeSpokenAudio
                 options:opts
                   error:error];
    if (error && *error) return;
    [session overrideOutputAudioPort:AVAudioSessionPortOverrideSpeaker error:nil];
    if (error && *error) return;
    [session setActive:YES withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:error];
}

- (void)deactivateAudioSession {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setActive:NO
           withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                 error:nil];
}

- (void)startMeterTimer {
    [self stopMeterTimer];
    self.sessionStartTime = [NSDate timeIntervalSinceReferenceDate];
    __weak typeof(self) weakSelf = self;
    self.meterTimer = [NSTimer scheduledTimerWithTimeInterval:0.06 repeats:YES block:^(NSTimer *timer) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            [timer invalidate];
            return;
        }
        NSTimeInterval dur = [NSDate timeIntervalSinceReferenceDate] - self.sessionStartTime;
        float norm = 0.0f;
        if (self.audioRecorder && self.audioRecorder.isRecording) {
            [self.audioRecorder updateMeters];
            float power = [self.audioRecorder averagePowerForChannel:0];
            norm = powf(10.0f, power / 20.0f);
            norm = MIN(MAX(norm * 2.4f, 0.0f), 1.0f);
        }
        [self.delegate speechEngine:self didUpdateAudioLevel:norm duration:dur];
    }];
}

- (void)stopMeterTimer {
    if (self.meterTimer) {
        [self.meterTimer invalidate];
        self.meterTimer = nil;
    }
}

#pragma mark - Permissions + Start Entry Points

- (void)ensureMicrophonePermission:(void (^)(BOOL granted))completion {
    if (![MVISpeechEngine hasMicrophoneUsageDescription]) {
        completion(NO);
        return;
    }
    AVAudioSession *session = [AVAudioSession sharedInstance];
    if (session.recordPermission == AVAudioSessionRecordPermissionGranted) {
        completion(YES);
        return;
    }
    if (session.recordPermission == AVAudioSessionRecordPermissionDenied) {
        completion(NO);
        return;
    }
    [session requestRecordPermission:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(granted);
        });
    }];
}

- (void)startTextDictation {
    if (self.state != MVIStateIdle) {
        [self stop];
        return;
    }
    [self stopPlaybackIfNeeded];
    self.finalizedOnce = NO;
    self.latestFormattedText = @"";
    self.usingWhisperFallback = NO;
    self.usingTinyASR = NO;

    MVIConfig *cfg = [MVIConfig shared];
    __weak typeof(self) weakSelf = self;
    [self ensureMicrophonePermission:^(BOOL micGranted) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (![MVISpeechEngine hasMicrophoneUsageDescription]) {
            [self emitError:[NSString stringWithFormat:@"%@ không hỗ trợ quyền Micro trong hệ thống (thiếu NSMicrophoneUsageDescription). Hãy mở VoiceVI trong Messenger, Zalo, Telegram hoặc Ghi chú.", [MVISpeechEngine hostAppName]]
             needsPlistHelp:NO];
            return;
        }
        if (!micGranted) {
            [self emitError:[NSString stringWithFormat:@"Chưa cấp quyền Micro cho %@. Vào Cài đặt → %@ → bật Micro.", [MVISpeechEngine hostAppName], [MVISpeechEngine hostAppName]]
             needsPlistHelp:NO];
            return;
        }

        // In Hỏi AI mode without a key, prompt immediately.
        if (cfg.aiChatMode && cfg.sttApiKey.length == 0) {
            [self emitError:@"Chế độ Hỏi AI cần Gemini API Key. Bấm nút Hỏi AI hoặc vào Cài đặt để dán Key." needsPlistHelp:YES];
            return;
        }

        // Telegram TinyASR on-device engine: works in ANY app with microphone permission (no Apple Speech plist required).
        if (!cfg.aiChatMode && cfg.useTinyASR) {
            [self beginTinyASRDictation];
            return;
        }

        // Critical guard: tccd aborts with SIGABRT if NSSpeechRecognitionUsageDescription is missing.
        if (![MVISpeechEngine hasSpeechRecognitionUsageDescription]) {
            if (cfg.sttApiKey.length > 0) {
                self.usingWhisperFallback = YES;
                [self beginAudioRecorderInternalForWhisper:YES];
            } else {
                [self emitError:[NSString stringWithFormat:@"%@ thiếu quyền Nhận dạng giọng nói (NSSpeechRecognitionUsageDescription).\n• Dùng trong app có sẵn quyền này (Messenger, Ghi chú, Safari...), HOẶC\n• Nhập API Key Gemini/Groq trong Cài đặt (nút bánh răng).", [MVISpeechEngine hostAppName]]
                 needsPlistHelp:YES];
            }
            return;
        }

        SFSpeechRecognizerAuthorizationStatus status = [SFSpeechRecognizer authorizationStatus];
        if (status == SFSpeechRecognizerAuthorizationStatusAuthorized) {
            [self beginAppleSpeechDictation];
        } else if (status == SFSpeechRecognizerAuthorizationStatusNotDetermined) {
            [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus authStatus) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (authStatus == SFSpeechRecognizerAuthorizationStatusAuthorized) {
                        [self beginAppleSpeechDictation];
                    } else {
                        [self emitError:[NSString stringWithFormat:@"Chưa cấp quyền Nhận dạng giọng nói cho %@. Vào Cài đặt → %@ → bật Nhận dạng giọng nói.", [MVISpeechEngine hostAppName], [MVISpeechEngine hostAppName]]
                         needsPlistHelp:NO];
                    }
                });
            }];
        } else {
            [self emitError:[NSString stringWithFormat:@"Quyền Nhận dạng giọng nói của %@ đang tắt. Vào Cài đặt → %@ để bật lại.", [MVISpeechEngine hostAppName], [MVISpeechEngine hostAppName]]
             needsPlistHelp:NO];
        }
    }];
}

- (void)beginTinyASRDictation {
    MVIConfig *cfg = [MVIConfig shared];
    MVILanguage activeLang = cfg.language;
    MVITinyASREngine *tiny = [MVITinyASREngine shared];
    if (![tiny isModelInstalledForLanguage:activeLang]) {
        NSString *langLabel = (activeLang == MVILanguageEN) ? @"EN" : @"VI";
        [self emitError:[NSString stringWithFormat:@"Chưa tải model Telegram TinyASR (%@). Vào Cài đặt (nút bánh răng) → Tải model Telegram TinyASR (~38MB).", langLabel]
         needsPlistHelp:NO];
        return;
    }

    NSError *sessionErr = nil;
    @try {
        [self configureAudioSessionForRecord:&sessionErr];
    } @catch (NSException *ex) {
        [self emitError:[NSString stringWithFormat:@"Không mở được AudioSession: %@", ex.reason ?: @"Extension bị giới hạn"]
         needsPlistHelp:NO];
        return;
    }
    if (sessionErr) {
        [self emitError:[NSString stringWithFormat:@"Lỗi AudioSession: %@", sessionErr.localizedDescription]
         needsPlistHelp:NO];
        return;
    }

    self.usingTinyASR = YES;
    self.sessionStartTime = [NSDate timeIntervalSinceReferenceDate];

    __weak typeof(self) weakSelf = self;
    NSError *asrErr = nil;
    BOOL ok = [tiny startLiveSessionForLanguage:activeLang
                                   contextTitle:nil
                                       onUpdate:^(NSString *rawText, NSString *cleanText, NSArray<MVITranscriptSegment *> *segments, BOOL isFinal) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.latestFormattedText = cleanText;
        if (isFinal) {
            self.finalizedOnce = YES;
            self.usingTinyASR = NO;
            [self deactivateAudioSession];
            if (cleanText.length > 0) {
                [[MVIHabitMemory shared] learnFromText:cleanText];
            }
            NSTimeInterval dur = MAX(0.0, [NSDate timeIntervalSinceReferenceDate] - self.sessionStartTime);
            NSString *modelName = (activeLang == MVILanguageEN) ? @"en-ru-uk.tzf" : @"vi.tzf";
            [self archiveCompletedRecordingWithAudioURL:nil
                                               duration:dur
                                               language:activeLang
                                               provider:@"Telegram TinyASR"
                                                  model:modelName
                                                rawText:rawText
                                              cleanText:cleanText
                                               segments:segments];
            [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
            [self.delegate speechEngine:self didUpdateTranscript:cleanText isFinal:YES];
        } else {
            [self.delegate speechEngine:self didUpdateTranscript:cleanText isFinal:NO];
        }
    }
                                        onLevel:^(float level, NSTimeInterval duration) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.state != MVIStateListening) return;
        [self.delegate speechEngine:self didUpdateAudioLevel:level duration:duration];
    }
                                          error:&asrErr];

    if (!ok) {
        self.usingTinyASR = NO;
        [self deactivateAudioSession];
        [self emitError:[NSString stringWithFormat:@"Lỗi Telegram TinyASR: %@", asrErr.localizedDescription ?: @"không khởi chạy được"]
         needsPlistHelp:NO];
        return;
    }

    NSString *status = (activeLang == MVILanguageVI) ? @"Đang nghe... (VI · TinyASR)" : @"Listening... (EN · TinyASR)";
    [self updateState:MVIStateListening status:status];
}

- (void)beginAppleSpeechDictation {
    MVIConfig *cfg = [MVIConfig shared];
    NSLocale *locale = [NSLocale localeWithLocaleIdentifier:[cfg localeIdentifier]];
    self.speechRecognizer = [[SFSpeechRecognizer alloc] initWithLocale:locale];

    if (!self.speechRecognizer || !self.speechRecognizer.isAvailable) {
        if (cfg.sttEndpointURL.length > 0 && cfg.sttApiKey.length > 0) {
            self.usingWhisperFallback = YES;
            [self beginAudioRecorderInternalForWhisper:YES];
            return;
        }
        NSString *msg = (cfg.language == MVILanguageVI)
            ? @"Apple Speech (vi-VN) hiện không khả dụng. Kiểm tra mạng hoặc cấu hình Whisper API."
            : @"Apple Speech (en-US) is currently unavailable. Check network or Whisper API.";
        [self emitError:msg needsPlistHelp:NO];
        return;
    }

    NSError *sessionErr = nil;
    @try {
        [self configureAudioSessionForRecord:&sessionErr];
    } @catch (NSException *ex) {
        [self emitError:[NSString stringWithFormat:@"Không mở được AudioSession: %@", ex.reason ?: @"Extension bị giới hạn"]
         needsPlistHelp:NO];
        return;
    }
    if (sessionErr) {
        [self emitError:[NSString stringWithFormat:@"Lỗi AudioSession: %@", sessionErr.localizedDescription]
         needsPlistHelp:NO];
        return;
    }

    self.audioEngine = [[AVAudioEngine alloc] init];
    AVAudioInputNode *inputNode = self.audioEngine.inputNode;
    AVAudioFormat *recordingFormat = [inputNode outputFormatForBus:0];
    if (!recordingFormat || recordingFormat.sampleRate <= 0 || recordingFormat.channelCount == 0) {
        [self emitError:@"Không lấy được định dạng micro. Hãy bật Cho phép truy cập đầy đủ hoặc mở lại app." needsPlistHelp:NO];
        [self deactivateAudioSession];
        return;
    }

    self.recognitionRequest = [[SFSpeechAudioBufferRecognitionRequest alloc] init];
    self.recognitionRequest.shouldReportPartialResults = YES;
    if (@available(iOS 13.0, *)) {
        if (cfg.preferOnDevice && self.speechRecognizer.supportsOnDeviceRecognition) {
            self.recognitionRequest.requiresOnDeviceRecognition = YES;
        }
    }
    if (@available(iOS 16.0, *)) {
        // Let MVIPunctuator control punctuation cleanly when smartPausePunctuation is ON,
        // so Apple's recognizer never turns spoken "dấu phẩy" into ".".
        self.recognitionRequest.addsPunctuation = !cfg.smartPausePunctuation;
    }
    if (cfg.language == MVILanguageVI) {
        NSMutableArray<NSString *> *hints = [NSMutableArray arrayWithArray:@[
            @"đì", @"ơ đì mé", @"đì mé", @"wtf", @"icon", @"biểu cảm",
            @"dấu phẩy", @"dấu chấm", @"chấm hỏi", @"xóa xóa xóa",
            @"xuống dòng đi", @"cách ra",
            @"dấu cộng", @"dấu trừ", @"dấu nhân", @"dấu chia", @"dấu bằng",
            @"triệu", @"triệu rưỡi", @"nghìn", @"ngàn",
            @"VoiceVI", @"LabanKey", @"Messenger", @"Zalo"
        ]];
        for (NSDictionary *rule in cfg.customReplacements) {
            NSString *from = rule[@"from"];
            if ([from isKindOfClass:[NSString class]] && from.length > 0) {
                [hints addObject:from];
            }
        }
        if (cfg.habitMemoryEnabled) {
            NSArray<NSString *> *learned = [[MVIHabitMemory shared] topSuggestedPhrases:30];
            if (learned.count > 0) {
                [hints addObjectsFromArray:learned];
            }
        }
        self.recognitionRequest.contextualStrings = hints;
    }

    MVILanguage activeLang = cfg.language;
    BOOL smartPause = cfg.smartPausePunctuation;
    double commaTh = cfg.commaPauseThreshold;
    double periodTh = cfg.periodPauseThreshold;

    __weak typeof(self) weakSelf = self;
    @try {
        [inputNode removeTapOnBus:0];
        [inputNode installTapOnBus:0
                        bufferSize:1024
                            format:nil
                             block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self.recognitionRequest appendAudioPCMBuffer:buffer];

            // Compute RMS for live ring pulse animation.
            if (buffer.floatChannelData && buffer.frameLength > 0) {
                float *data = buffer.floatChannelData[0];
                float sum = 0.0f;
                AVAudioFrameCount len = buffer.frameLength;
                for (AVAudioFrameCount i = 0; i < len; i++) {
                    sum += data[i] * data[i];
                }
                float rms = sqrtf(sum / (float)len);
                float norm = MIN(MAX(rms * 6.5f, 0.0f), 1.0f);
                NSTimeInterval dur = [NSDate timeIntervalSinceReferenceDate] - self.sessionStartTime;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (self.state == MVIStateListening) {
                        [self.delegate speechEngine:self didUpdateAudioLevel:norm duration:dur];
                    }
                });
            }
        }];
    } @catch (NSException *ex) {
        [self cleanupAppleSpeech];
        [self emitError:[NSString stringWithFormat:@"Lỗi mở Micro: %@", ex.reason ?: @"unknown"] needsPlistHelp:NO];
        return;
    }

    self.sessionStartTime = [NSDate timeIntervalSinceReferenceDate];
    [self.audioEngine prepare];
    NSError *startErr = nil;
    [self.audioEngine startAndReturnError:&startErr];
    if (startErr) {
        [self cleanupAppleSpeech];
        [self emitError:[NSString stringWithFormat:@"Không khởi động được AudioEngine: %@", startErr.localizedDescription]
         needsPlistHelp:NO];
        return;
    }

    NSString *status = (activeLang == MVILanguageVI) ? @"Đang nghe... (VI)" : @"Listening... (EN)";
    [self updateState:MVIStateListening status:status];

    self.recognitionTask = [self.speechRecognizer recognitionTaskWithRequest:self.recognitionRequest
                                                               resultHandler:^(SFSpeechRecognitionResult *result, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        if (result) {
            BOOL isFinal = result.isFinal;
            NSString *formatted = [MVIPunctuator formatTranscription:result.bestTranscription
                                                            language:activeLang
                                                             isFinal:isFinal
                                                          smartPause:smartPause
                                                      commaThreshold:commaTh
                                                     periodThreshold:periodTh];
            formatted = [[MVIOfflinePackManager shared] applyOfflineDictionaryToText:formatted language:activeLang];
            formatted = [[MVIHabitMemory shared] applyHabitCasingToText:formatted];
            self.latestFormattedText = formatted;
            if (isFinal) {
                self.finalizedOnce = YES;
                if ([MVIConfig shared].aiChatMode && formatted.length > 0) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [self cleanupAppleSpeechWithCancel:NO];
                        [self askGeminiWithText:formatted language:activeLang];
                    });
                    return;
                }
                [[MVIHabitMemory shared] learnFromText:formatted];
                // Build timestamped segments + flag low-confidence spans for review
                NSMutableArray<MVITranscriptSegment *> *segs = [NSMutableArray array];
                NSMutableString *curRaw = [NSMutableString string];
                NSTimeInterval segStart = 0;
                NSTimeInterval segEnd = 0;
                float confSum = 0;
                NSUInteger confCnt = 0;
                for (SFTranscriptionSegment *sfSeg in result.bestTranscription.segments) {
                    if (curRaw.length == 0) segStart = sfSeg.timestamp;
                    if (curRaw.length > 0) [curRaw appendString:@" "];
                    [curRaw appendString:(sfSeg.substring ?: @"")];
                    segEnd = MAX(segEnd, sfSeg.timestamp + sfSeg.duration);
                    if (sfSeg.confidence > 0) {
                        confSum += sfSeg.confidence;
                        confCnt++;
                    }
                    if (curRaw.length >= 48 || (sfSeg == result.bestTranscription.segments.lastObject)) {
                        MVITranscriptSegment *ts = [[MVITranscriptSegment alloc] init];
                        ts.startTime = segStart;
                        ts.endTime = segEnd;
                        ts.rawText = [curRaw copy];
                        ts.cleanText = [MVIPunctuator formatText:ts.rawText language:activeLang isFinal:NO];
                        ts.confidence = confCnt > 0 ? (confSum / (float)confCnt) : 0.0f;
                        ts.needsReview = (confCnt > 0 && ts.confidence < 0.45f);
                        [segs addObject:ts];
                        curRaw = [NSMutableString string];
                        confSum = 0;
                        confCnt = 0;
                    }
                }
                NSTimeInterval dur = MAX(segEnd, [NSDate timeIntervalSinceReferenceDate] - self.sessionStartTime);
                [self archiveCompletedRecordingWithAudioURL:nil
                                                   duration:dur
                                                   language:activeLang
                                                   provider:@"Apple Speech"
                                                      model:([MVIConfig shared].preferOnDevice ? @"on-device" : @"cloud")
                                                    rawText:(result.bestTranscription.formattedString ?: @"")
                                                  cleanText:formatted
                                                   segments:segs];
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self cleanupAppleSpeechWithCancel:NO];
                    [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
                    [self.delegate speechEngine:self didUpdateTranscript:formatted isFinal:YES];
                });
                return;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                [self.delegate speechEngine:self didUpdateTranscript:formatted isFinal:NO];
            });
        }

        if (error) {
            BOOL wasFinal = self.finalizedOnce;
            NSString *fallbackText = self.latestFormattedText ?: @"";
            if (wasFinal) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self cleanupAppleSpeechWithCancel:NO];
                });
                return;
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                [self cleanupAppleSpeechWithCancel:NO];
                // Code 1110 = no speech detected, 216 / 203 = cancelled/stopped cleanly.
                if (fallbackText.length > 0) {
                    NSString *finalized = [MVIPunctuator formatText:fallbackText language:activeLang isFinal:YES];
                    self.finalizedOnce = YES;
                    if ([MVIConfig shared].aiChatMode) {
                        [self askGeminiWithText:finalized language:activeLang];
                    } else {
                        [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
                        [self.delegate speechEngine:self didUpdateTranscript:finalized isFinal:YES];
                    }
                } else if (error.code == 1110 || error.code == 216 || error.code == 203 || error.code == 301) {
                    [self updateState:MVIStateIdle status:@"Không nghe rõ, thử lại"];
                } else {
                    [self emitError:[NSString stringWithFormat:@"Lỗi nhận dạng: %@", error.localizedDescription]
                     needsPlistHelp:NO];
                }
            });
        }
    }];
}

- (void)cleanupAppleSpeech {
    [self cleanupAppleSpeechWithCancel:YES];
}

- (void)cleanupAppleSpeechWithCancel:(BOOL)shouldCancel {
    void (^work)(void) = ^{
        if (self.audioEngine) {
            if (self.audioEngine.isRunning) {
                [self.audioEngine stop];
            }
            @try {
                [self.audioEngine.inputNode removeTapOnBus:0];
            } @catch (NSException *ignored) {}
            self.audioEngine = nil;
        }
        if (self.recognitionRequest) {
            [self.recognitionRequest endAudio];
            self.recognitionRequest = nil;
        }
        if (self.recognitionTask) {
            if (shouldCancel) {
                [self.recognitionTask cancel];
            }
            self.recognitionTask = nil;
        }
        [self deactivateAudioSession];
    };
    if ([NSThread isMainThread]) {
        work();
    } else {
        dispatch_async(dispatch_get_main_queue(), work);
    }
}

#pragma mark - Audio Recording (Voice Note & Whisper Fallback)

- (void)startAudioRecording {
    if (self.state != MVIStateIdle) {
        [self stop];
        return;
    }
    [self stopPlaybackIfNeeded];
    self.usingWhisperFallback = NO;

    __weak typeof(self) weakSelf = self;
    [self ensureMicrophonePermission:^(BOOL micGranted) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (![MVISpeechEngine hasMicrophoneUsageDescription]) {
            [self emitError:[NSString stringWithFormat:@"%@ không hỗ trợ quyền Micro trong hệ thống (thiếu NSMicrophoneUsageDescription). Hãy mở VoiceVI trong Messenger, Zalo, Telegram hoặc Ghi chú.", [MVISpeechEngine hostAppName]]
             needsPlistHelp:NO];
            return;
        }
        if (!micGranted) {
            [self emitError:[NSString stringWithFormat:@"Chưa cấp quyền Micro cho %@. Vào Cài đặt → %@ → bật Micro.", [MVISpeechEngine hostAppName], [MVISpeechEngine hostAppName]]
             needsPlistHelp:NO];
            return;
        }
        [self beginAudioRecorderInternalForWhisper:NO];
    }];
}

- (void)beginAudioRecorderInternalForWhisper:(BOOL)forWhisper {
    NSError *sessionErr = nil;
    [self configureAudioSessionForRecord:&sessionErr];
    if (sessionErr) {
        [self emitError:[NSString stringWithFormat:@"Lỗi AudioSession: %@", sessionErr.localizedDescription]
         needsPlistHelp:NO];
        return;
    }

    NSURL *url = [[MVIRecordingStore shared] allocateNewAudioFileURL];

    NSDictionary *settings = @{
        AVFormatIDKey: @(kAudioFormatMPEG4AAC),
        AVSampleRateKey: forWhisper ? @16000.0 : @44100.0,
        AVNumberOfChannelsKey: @1,
        AVEncoderBitRateKey: forWhisper ? @32000 : @64000,
        AVEncoderAudioQualityKey: @(AVAudioQualityHigh),
    };

    NSError *recErr = nil;
    self.audioRecorder = [[AVAudioRecorder alloc] initWithURL:url settings:settings error:&recErr];
    if (recErr || !self.audioRecorder) {
        [self deactivateAudioSession];
        [self emitError:[NSString stringWithFormat:@"Lỗi ghi âm: %@", recErr.localizedDescription ?: @"unknown"]
         needsPlistHelp:NO];
        return;
    }

    self.audioRecorder.delegate = self;
    self.audioRecorder.meteringEnabled = YES;
    [self.audioRecorder prepareToRecord];
    if (![self.audioRecorder record]) {
        self.audioRecorder = nil;
        [self deactivateAudioSession];
        [self emitError:@"Không thể bắt đầu ghi âm." needsPlistHelp:NO];
        return;
    }

    self.lastAudioFileURL = url;
    [self startMeterTimer];
    NSString *status = forWhisper
        ? ([MVIConfig shared].language == MVILanguageVI ? @"Đang nghe... (VI · API)" : @"Listening... (EN · API)")
        : @"Đang ghi âm...";
    [self updateState:(forWhisper ? MVIStateListening : MVIStateRecordingAudio) status:status];
}

#pragma mark - Stop / Cancel

- (void)stop {
    if (self.state == MVIStateIdle) return;

    if (self.usingTinyASR) {
        [self updateState:MVIStateTranscribing status:@"Đang hoàn thiện văn bản..."];
        [[MVITinyASREngine shared] stopLiveSession];
        return;
    }

    if (self.audioRecorder) {
        NSTimeInterval dur = [NSDate timeIntervalSinceReferenceDate] - self.sessionStartTime;
        self.lastAudioDuration = MAX(dur, 0.0);
        NSURL *url = self.audioRecorder.url;
        [self stopMeterTimer];
        [self.audioRecorder stop];
        self.audioRecorder = nil;
        [self deactivateAudioSession];

        if (self.usingWhisperFallback) {
            self.usingWhisperFallback = NO;
            MVIConfig *cfg = [MVIConfig shared];
            BOOL useGemini = (cfg.aiChatMode ||
                              [cfg.sttApiKey hasPrefix:@"AIza"] ||
                              [cfg.sttApiKey hasPrefix:@"AQ."] ||
                              [cfg.sttEndpointURL containsString:@"generativelanguage.googleapis.com"]);
            if (useGemini && cfg.aiChatMode) {
                [self.delegate speechEngine:self didUpdateTranscript:@"⏳ Gemini đang trả lời..." isFinal:NO];
            }
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                if (useGemini) {
                    [self uploadAudioToGeminiEndpoint:url];
                } else {
                    [self uploadAudioToWhisperEndpoint:url];
                }
            });
        } else {
            self.lastAudioFileURL = url;
            [self archiveCompletedRecordingWithAudioURL:url
                                               duration:self.lastAudioDuration
                                               language:[MVIConfig shared].language
                                               provider:@"Voice Note"
                                                  model:@"m4a"
                                                rawText:@""
                                              cleanText:@""
                                               segments:@[]];
            [self updateState:MVIStateIdle status:@"Đã lưu bản ghi âm"];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self.delegate speechEngine:self didFinishAudioRecording:url duration:self.lastAudioDuration];
            });
        }
        return;
    }

    if (self.audioEngine || self.recognitionRequest) {
        // Stop capturing audio and signal endOfAudio so Apple finalizes cleanly.
        if (self.audioEngine.isRunning) {
            [self.audioEngine stop];
        }
        @try {
            [self.audioEngine.inputNode removeTapOnBus:0];
        } @catch (NSException *ignored) {}
        [self.recognitionRequest endAudio];

        NSString *partial = self.latestFormattedText ?: @"";
        MVILanguage lang = [MVIConfig shared].language;
        [self updateState:MVIStateTranscribing status:@"Đang hoàn thiện văn bản..."];

        // Safety timer: finalize with last partial if Apple's callback stalls.
        __weak typeof(self) weakSelf = self;
        NSTimeInterval waitSec = [MVIConfig shared].aiChatMode ? 0.55 : 1.0;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(waitSec * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || self.finalizedOnce || self.state != MVIStateTranscribing) return;
            self.finalizedOnce = YES;
            NSString *finalText = [MVIPunctuator formatText:(self.latestFormattedText.length > 0 ? self.latestFormattedText : partial)
                                                   language:lang
                                                    isFinal:YES];
            [self cleanupAppleSpeech];
            if ([MVIConfig shared].aiChatMode && finalText.length > 0) {
                [self askGeminiWithText:finalText language:lang];
                return;
            }
            [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
            if (finalText.length > 0) {
                [self.delegate speechEngine:self didUpdateTranscript:finalText isFinal:YES];
            }
        });
    }
}

- (void)cancel {
    [self stopMeterTimer];
    [self stopPlaybackIfNeeded];
    self.finalizedOnce = YES;
    self.usingWhisperFallback = NO;

    if (self.usingTinyASR) {
        self.usingTinyASR = NO;
        [[MVITinyASREngine shared] cancelLiveSession];
        [self deactivateAudioSession];
    }

    if (self.audioRecorder) {
        NSURL *url = self.audioRecorder.url;
        [self.audioRecorder stop];
        self.audioRecorder = nil;
        if (url) {
            [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
        }
        [self deactivateAudioSession];
    }
    [self cleanupAppleSpeech];
    [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
}

#pragma mark - Whisper / OpenAI-Compatible Multipart Fallback

- (void)uploadAudioToWhisperEndpoint:(NSURL *)audioURL {
    MVIConfig *cfg = [MVIConfig shared];
    if (!cfg.cloudConsentGranted) {
        [self emitError:@"Đã tắt quyền gửi âm thanh lên Cloud AI. Bật lại trong Cài đặt nếu muốn dùng Online." needsPlistHelp:NO];
        return;
    }
    NSData *audioData = [NSData dataWithContentsOfURL:audioURL];
    if (!audioData || audioData.length < 256) {
        [self emitError:@"Bản ghi quá ngắn, hãy nói lại." needsPlistHelp:NO];
        return;
    }

    NSURL *endpoint = [NSURL URLWithString:cfg.sttEndpointURL];
    if (!endpoint) {
        [self emitError:@"STT Endpoint URL không hợp lệ." needsPlistHelp:NO];
        return;
    }

    MVILanguage lang = cfg.language;
    [self updateState:MVIStateTranscribing status:@"Đang chuyển giọng nói..."];

    NSString *boundary = [NSString stringWithFormat:@"----MVI%@", NSUUID.UUID.UUIDString];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:endpoint];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 30.0;
    [req setValue:[NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary]
forHTTPHeaderField:@"Content-Type"];
    if (cfg.sttApiKey.length > 0) {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", cfg.sttApiKey]
   forHTTPHeaderField:@"Authorization"];
    }

    NSMutableData *body = [NSMutableData data];
    void (^appendField)(NSString *, NSString *) = ^(NSString *name, NSString *value) {
        [body appendData:[[NSString stringWithFormat:@"--%@\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
        [body appendData:[[NSString stringWithFormat:@"Content-Disposition: form-data; name=\"%@\"\r\n\r\n%@\r\n", name, value]
                          dataUsingEncoding:NSUTF8StringEncoding]];
    };

    appendField(@"model", cfg.sttModel);
    appendField(@"language", [cfg shortLanguageCode]);
    appendField(@"response_format", @"json");
    if (lang == MVILanguageVI) {
        appendField(@"prompt", @"Xin chào, hôm nay bạn khỏe không? Vâng, cảm ơn bạn nhiều nhé.");
    }

    [body appendData:[[NSString stringWithFormat:@"--%@\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:[@"Content-Disposition: form-data; name=\"file\"; filename=\"audio.m4a\"\r\n"
                      dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:[@"Content-Type: audio/mp4\r\n\r\n" dataUsingEncoding:NSUTF8StringEncoding]];
    [body appendData:audioData];
    [body appendData:[[NSString stringWithFormat:@"\r\n--%@--\r\n", boundary] dataUsingEncoding:NSUTF8StringEncoding]];
    req.HTTPBody = body;

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                 completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        // Preserve original archived audio file (never delete original audio)
        self.lastAudioFileURL = audioURL;

        if (err) {
            [self emitError:[NSString stringWithFormat:@"Lỗi mạng STT: %@", err.localizedDescription] needsPlistHelp:NO];
            return;
        }
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)resp;
        if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
            NSString *raw = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
            NSString *shortRaw = raw.length > 140 ? [raw substringToIndex:140] : raw;
            [self emitError:[NSString stringWithFormat:@"STT HTTP %ld: %@", (long)http.statusCode, shortRaw] needsPlistHelp:NO];
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *text = [json isKindOfClass:[NSDictionary class]] ? json[@"text"] : nil;
        if (![text isKindOfClass:[NSString class]] || text.length == 0) {
            [self emitError:@"Không nhận được nội dung văn bản từ STT." needsPlistHelp:NO];
            return;
        }
        NSString *formatted = [MVIPunctuator formatText:text language:lang isFinal:YES];
        [self archiveCompletedRecordingWithAudioURL:audioURL
                                           duration:self.lastAudioDuration
                                           language:lang
                                           provider:@"Cloud Whisper"
                                              model:cfg.sttModel
                                            rawText:text
                                          cleanText:formatted
                                           segments:@[]];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.delegate speechEngine:self didUpdateTranscript:formatted isFinal:YES];
        });
        [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
    }];
    [task resume];
}

#pragma mark - Gemini Text Q&A (Fast Live Ask AI)

- (void)askGeminiWithText:(NSString *)question language:(MVILanguage)lang {
    MVIConfig *cfg = [MVIConfig shared];
    NSString *apiKey = [cfg.sttApiKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (apiKey.length == 0) {
        [self emitError:@"Chưa nhập Gemini API Key." needsPlistHelp:NO];
        return;
    }

    NSString *model = [cfg.sttModel stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (model.length == 0 ||
        [model.lowercaseString containsString:@"whisper"] ||
        [model isEqualToString:@"gemini-2.5-flash"] ||
        [model isEqualToString:@"gemini-2.5-flash-lite"]) {
        model = @"gemini-3.5-flash-lite";
    }

    NSString *encodedKey = [apiKey stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]] ?: apiKey;
    NSString *urlString = [NSString stringWithFormat:@"https://generativelanguage.googleapis.com/v1beta/models/%@:generateContent?key=%@", model, encodedKey];
    NSURL *endpoint = [NSURL URLWithString:urlString];
    if (!endpoint) {
        [self emitError:@"Gemini Endpoint URL không hợp lệ." needsPlistHelp:NO];
        return;
    }

    [self updateState:MVIStateTranscribing status:@"Gemini đang trả lời..."];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *preview = [NSString stringWithFormat:@"Hỏi: %@\n\n⏳ Gemini đang trả lời...", question];
        [self.delegate speechEngine:self didUpdateTranscript:preview isFinal:NO];
    });

    NSString *prompt = (lang == MVILanguageVI)
        ? [NSString stringWithFormat:@"Trả lời trực tiếp, ngắn gọn, tự nhiên bằng tiếng Việt cho câu hỏi sau (không giải thích dài dòng):\n%@", question]
        : [NSString stringWithFormat:@"Answer directly and concisely in English:\n%@", question];

    NSDictionary *payload = @{
        @"contents": @[
            @{
                @"parts": @[
                    @{ @"text": prompt }
                ]
            }
        ],
        @"generationConfig": @{
            @"temperature": @0.3
        }
    };

    NSError *jsonErr = nil;
    NSData *body = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&jsonErr];
    if (!body || jsonErr) {
        [self emitError:@"Lỗi đóng gói câu hỏi Gemini." needsPlistHelp:NO];
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:endpoint];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 25.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                 completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        if (err) {
            [self emitError:[NSString stringWithFormat:@"Lỗi mạng Gemini: %@", err.localizedDescription] needsPlistHelp:NO];
            return;
        }
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)resp;
        if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
            NSString *raw = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
            NSString *shortRaw = raw.length > 160 ? [raw substringToIndex:160] : raw;
            [self emitError:[NSString stringWithFormat:@"Gemini HTTP %ld: %@", (long)http.statusCode, shortRaw] needsPlistHelp:NO];
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *candidates = [json isKindOfClass:[NSDictionary class]] ? json[@"candidates"] : nil;
        NSDictionary *first = ([candidates isKindOfClass:[NSArray class]] && candidates.count > 0) ? candidates[0] : nil;
        NSDictionary *content = [first isKindOfClass:[NSDictionary class]] ? first[@"content"] : nil;
        NSArray *parts = [content isKindOfClass:[NSDictionary class]] ? content[@"parts"] : nil;
        NSDictionary *p0 = ([parts isKindOfClass:[NSArray class]] && parts.count > 0) ? parts[0] : nil;
        NSString *text = [p0 isKindOfClass:[NSDictionary class]] ? p0[@"text"] : nil;
        text = [text isKindOfClass:[NSString class]] ? [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : nil;

        if (text.length == 0) {
            [self emitError:@"Gemini không trả về câu trả lời." needsPlistHelp:NO];
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.delegate speechEngine:self didUpdateTranscript:text isFinal:YES];
        });
        [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
    }];
    [task resume];
}

#pragma mark - Gemini Audio Transcription

- (void)uploadAudioToGeminiEndpoint:(NSURL *)audioURL {
    MVIConfig *cfg = [MVIConfig shared];
    if (!cfg.cloudConsentGranted) {
        [self emitError:@"Đã tắt quyền gửi âm thanh lên Cloud AI. Bật lại trong Cài đặt nếu muốn dùng Online." needsPlistHelp:NO];
        return;
    }
    NSData *audioData = [NSData dataWithContentsOfURL:audioURL];
    if (!audioData || audioData.length < 256) {
        [self emitError:@"Bản ghi quá ngắn, hãy nói lại." needsPlistHelp:NO];
        return;
    }

    NSString *apiKey = [cfg.sttApiKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (apiKey.length == 0) {
        [self emitError:@"Chưa nhập Gemini API Key." needsPlistHelp:NO];
        return;
    }

    NSString *model = [cfg.sttModel stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (model.length == 0 ||
        [model.lowercaseString containsString:@"whisper"] ||
        [model isEqualToString:@"gemini-2.5-flash"] ||
        [model isEqualToString:@"gemini-2.5-flash-lite"]) {
        model = @"gemini-3.5-flash-lite";
    }

    NSString *encodedKey = [apiKey stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]] ?: apiKey;
    NSString *urlString = [NSString stringWithFormat:@"https://generativelanguage.googleapis.com/v1beta/models/%@:generateContent?key=%@", model, encodedKey];
    NSURL *endpoint = [NSURL URLWithString:urlString];
    if (!endpoint) {
        [self emitError:@"Gemini Endpoint URL không hợp lệ." needsPlistHelp:NO];
        return;
    }

    MVILanguage lang = cfg.language;
    BOOL isAIChat = cfg.aiChatMode;
    [self updateState:MVIStateTranscribing status:(isAIChat ? @"Gemini đang trả lời..." : @"Gemini đang nghe-chép...")];

    NSString *prompt = nil;
    if (isAIChat) {
        prompt = (lang == MVILanguageVI)
            ? @"Nghe câu hỏi hoặc yêu cầu trong đoạn âm thanh này và trả lời trực tiếp, ngắn gọn, tự nhiên bằng tiếng Việt."
            : @"Listen to the question or request in this audio and answer directly and concisely in English.";
    } else {
        prompt = (lang == MVILanguageVI)
            ? @"Nghe đoạn âm thanh và chép lại CHÍNH XÁC từng chữ người nói đã phát âm bằng tiếng Việt (có thể xen từ tiếng Anh). Tuyệt đối không bịa thêm chữ, không suy diễn, không giải thích, không thêm dấu ngoặc kép."
            : @"Transcribe the exact spoken words in this audio in English. Do not invent words, explain, or add quotes.";
    }

    NSDictionary *payload = @{
        @"contents": @[
            @{
                @"parts": @[
                    @{ @"text": prompt },
                    @{
                        @"inline_data": @{
                            @"mime_type": @"audio/mp4",
                            @"data": [audioData base64EncodedStringWithOptions:0]
                        }
                    }
                ]
            }
        ],
        @"generationConfig": @{
            @"temperature": (isAIChat ? @0.4 : @0.0)
        }
    };

    NSError *jsonErr = nil;
    NSData *body = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&jsonErr];
    if (!body || jsonErr) {
        [self emitError:@"Lỗi đóng gói dữ liệu Gemini." needsPlistHelp:NO];
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:endpoint];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 30.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = body;

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                 completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        // Preserve original archived audio file (never delete original audio)
        self.lastAudioFileURL = audioURL;

        if (err) {
            [self emitError:[NSString stringWithFormat:@"Lỗi mạng Gemini: %@", err.localizedDescription] needsPlistHelp:NO];
            return;
        }
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)resp;
        if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
            NSString *raw = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
            NSString *shortRaw = raw.length > 160 ? [raw substringToIndex:160] : raw;
            [self emitError:[NSString stringWithFormat:@"Gemini HTTP %ld: %@", (long)http.statusCode, shortRaw] needsPlistHelp:NO];
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSArray *candidates = [json isKindOfClass:[NSDictionary class]] ? json[@"candidates"] : nil;
        NSDictionary *first = ([candidates isKindOfClass:[NSArray class]] && candidates.count > 0) ? candidates[0] : nil;
        NSDictionary *content = [first isKindOfClass:[NSDictionary class]] ? first[@"content"] : nil;
        NSArray *parts = [content isKindOfClass:[NSDictionary class]] ? content[@"parts"] : nil;
        NSDictionary *p0 = ([parts isKindOfClass:[NSArray class]] && parts.count > 0) ? parts[0] : nil;
        NSString *text = [p0 isKindOfClass:[NSDictionary class]] ? p0[@"text"] : nil;
        text = [text isKindOfClass:[NSString class]] ? [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : nil;

        if (text.length == 0) {
            [self emitError:@"Gemini không trả về nội dung văn bản." needsPlistHelp:NO];
            return;
        }
        NSString *formatted = isAIChat ? text : [MVIPunctuator formatText:text language:lang isFinal:YES];
        if (!isAIChat) {
            [self archiveCompletedRecordingWithAudioURL:audioURL
                                               duration:self.lastAudioDuration
                                               language:lang
                                               provider:@"Google Gemini"
                                                  model:model
                                                rawText:text
                                              cleanText:formatted
                                               segments:@[]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.delegate speechEngine:self didUpdateTranscript:formatted isFinal:YES];
        });
        [self updateState:MVIStateIdle status:@"Bấm hoặc bấm giữ để ghi âm"];
    }];
    [task resume];
}

#pragma mark - Playback

- (void)stopPlaybackIfNeeded {
    if (self.audioPlayer) {
        [self.audioPlayer stop];
        self.audioPlayer = nil;
    }
    if (self.playbackCompletion) {
        void (^cb)(BOOL) = self.playbackCompletion;
        self.playbackCompletion = nil;
        cb(NO);
    }
}

- (void)togglePlaybackLastAudioWithCompletion:(void (^_Nullable)(BOOL playing))completion {
    if (self.audioPlayer && self.audioPlayer.isPlaying) {
        [self stopPlaybackIfNeeded];
        return;
    }
    if (!self.lastAudioFileURL || ![[NSFileManager defaultManager] fileExistsAtPath:self.lastAudioFileURL.path]) {
        if (completion) completion(NO);
        return;
    }
    NSError *err = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback
                    mode:AVAudioSessionModeDefault
                 options:AVAudioSessionCategoryOptionDefaultToSpeaker
                   error:nil];
    [session overrideOutputAudioPort:AVAudioSessionPortOverrideSpeaker error:nil];
    [session setActive:YES error:nil];
    self.audioPlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:self.lastAudioFileURL error:&err];
    if (err || !self.audioPlayer) {
        if (completion) completion(NO);
        return;
    }
    self.playbackCompletion = completion;
    self.audioPlayer.delegate = self;
    self.audioPlayer.volume = 1.0f;
    [self.audioPlayer prepareToPlay];
    [self.audioPlayer play];
    if (completion) completion(YES);
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    self.audioPlayer = nil;
    [self deactivateAudioSession];
    if (self.playbackCompletion) {
        void (^cb)(BOOL) = self.playbackCompletion;
        self.playbackCompletion = nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            cb(NO);
        });
    }
}

@end
