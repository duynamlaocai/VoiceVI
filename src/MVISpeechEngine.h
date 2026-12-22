#import <Foundation/Foundation.h>
#import "MVIConfig.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MVIState) {
    MVIStateIdle = 0,
    MVIStateListening = 1,
    MVIStateRecordingAudio = 2,
    MVIStateTranscribing = 3,
};

@protocol MVISpeechEngineDelegate <NSObject>
- (void)speechEngine:(id)engine didChangeState:(MVIState)state statusText:(NSString *)statusText;
- (void)speechEngine:(id)engine didUpdateTranscript:(NSString *)text isFinal:(BOOL)isFinal;
- (void)speechEngine:(id)engine didUpdateAudioLevel:(float)level duration:(NSTimeInterval)duration;
- (void)speechEngine:(id)engine didFinishAudioRecording:(NSURL *)fileURL duration:(NSTimeInterval)duration;
- (void)speechEngine:(id)engine didFailWithError:(NSString *)message needsPlistHelp:(BOOL)needsPlistHelp;
@end

@interface MVISpeechEngine : NSObject

@property (nonatomic, weak, nullable) id<MVISpeechEngineDelegate> delegate;
@property (nonatomic, readonly) MVIState state;
@property (nonatomic, readonly, nullable) NSURL *lastAudioFileURL;
@property (nonatomic, readonly) NSTimeInterval lastAudioDuration;

+ (BOOL)hasSpeechRecognitionUsageDescription;
+ (BOOL)hasMicrophoneUsageDescription;

- (void)startTextDictation;
- (void)startAudioRecording;
- (void)askGeminiWithText:(NSString *)question language:(MVILanguage)lang;
- (void)stop;
- (void)cancel;

/// Plays back the most recently recorded .m4a voice note.
- (void)togglePlaybackLastAudioWithCompletion:(void (^_Nullable)(BOOL playing))completion;

@end

NS_ASSUME_NONNULL_END
