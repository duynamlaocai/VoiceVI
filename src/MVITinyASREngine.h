#import <Foundation/Foundation.h>
#import "MVIConfig.h"
#import "MVIRecordingStore.h"

NS_ASSUME_NONNULL_BEGIN

@interface MVITinyASREngine : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) BOOL isDownloading;
@property (nonatomic, readonly) BOOL isSessionActive;

- (BOOL)isModelInstalledForLanguage:(MVILanguage)language;
- (int64_t)installedModelsSizeBytes;

/// Downloads silero_vad.onnx.gz + vi.tzf.gz (or en-ru-uk.tzf.gz) from TelegramMessenger/TinyASR and decompresses them.
- (void)downloadModelForLanguage:(MVILanguage)language
                        progress:(void (^_Nullable)(float progress, NSString *status))progressBlock
                      completion:(void (^_Nullable)(BOOL success, NSString *message))completion;

/// Deletes all downloaded TinyASR models from disk and frees RAM.
- (void)removeAllModels;

/// Frees loaded model weights from RAM (e.g. on background or memory warning).
- (void)unloadModels;

/// Starts live 16kHz Mono streaming recognition via Telegram tinyasr C API.
- (BOOL)startLiveSessionForLanguage:(MVILanguage)language
                       contextTitle:(nullable NSString *)contextTitle
                           onUpdate:(void (^)(NSString *rawText, NSString *cleanText, NSArray<MVITranscriptSegment *> *segments, BOOL isFinal))onUpdate
                            onLevel:(void (^)(float level, NSTimeInterval duration))onLevel
                              error:(NSError **)error;

/// Finalizes the active live session and flushes final committed words.
- (void)stopLiveSession;

/// Cancels the active live session immediately.
- (void)cancelLiveSession;

@end

NS_ASSUME_NONNULL_END
