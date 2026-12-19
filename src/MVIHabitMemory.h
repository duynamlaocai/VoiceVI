#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVIHabitMemory : NSObject

+ (instancetype)shared;

/// Learns phrases, sentence frequency, and user capitalization habits from finalized text.
- (void)learnFromText:(NSString *)text;

/// Returns top frequently used phrases/sentences ordered by recency & frequency.
- (NSArray<NSString *> *)topSuggestedPhrases:(NSUInteger)limit;

/// Applies learned capitalization / word-casing habits (e.g. proper names, frequent acronyms).
- (NSString *)applyHabitCasingToText:(NSString *)text;

/// Total number of learned phrases currently stored.
- (NSUInteger)learnedPhraseCount;

/// Clears all learned habits.
- (void)clearAllHabits;

@end

NS_ASSUME_NONNULL_END
