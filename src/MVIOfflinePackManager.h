#import <Foundation/Foundation.h>
#import "MVIConfig.h"

NS_ASSUME_NONNULL_BEGIN

@interface MVIOfflinePackManager : NSObject

+ (instancetype)shared;

/// Returns YES if an offline dictionary/phrase pack is installed on disk.
@property (nonatomic, readonly) BOOL isPackInstalled;
@property (nonatomic, readonly) NSUInteger entryCount;
@property (nonatomic, readonly) NSString *packVersion;
@property (nonatomic, readonly) BOOL isDownloading;

/// Checks iOS on-device SFSpeechRecognizer availability for the given language.
- (BOOL)isAppleOnDeviceSupportedForLanguage:(MVILanguage)language;

/// Downloads the latest offline pack from GitHub (falls back to built-in seed if offline).
- (void)downloadOfflinePackWithProgress:(void (^_Nullable)(float progress, NSString *status))progressBlock
                             completion:(void (^_Nullable)(BOOL success, NSString *message))completion;

/// Deletes the downloaded offline pack from disk.
- (void)removeOfflinePack;

/// Applies offline dictionary replacements (common Vietnamese/English spoken shortcuts & compounds).
- (NSString *)applyOfflineDictionaryToText:(NSString *)text language:(MVILanguage)language;

@end

NS_ASSUME_NONNULL_END
