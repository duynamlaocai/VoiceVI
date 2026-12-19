#import <Foundation/Foundation.h>
#import <Speech/Speech.h>
#import "MVIConfig.h"

NS_ASSUME_NONNULL_BEGIN

@interface MVIPunctuator : NSObject

/// Builds formatted text from SFSpeech transcription segments using pause timing
/// and spoken Vietnamese/English punctuation commands.
+ (NSString *)formatTranscription:(SFTranscription *)transcription
                         language:(MVILanguage)language
                          isFinal:(BOOL)isFinal
                       smartPause:(BOOL)smartPause
                  commaThreshold:(double)commaThreshold
                  periodThreshold:(double)periodThreshold;

/// Formats plain text (e.g. from Whisper/REST STT fallback or manual input)
/// with spoken punctuation commands, spacing, and capitalization.
+ (NSString *)formatText:(NSString *)rawText
                language:(MVILanguage)language
                 isFinal:(BOOL)isFinal;

/// Returns YES if a clause reads as a question in the selected language.
+ (BOOL)isQuestionClause:(NSString *)clause language:(MVILanguage)language;

@end

NS_ASSUME_NONNULL_END
