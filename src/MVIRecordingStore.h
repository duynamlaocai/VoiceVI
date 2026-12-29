#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVITranscriptSegment : NSObject
@property (nonatomic, assign) NSTimeInterval startTime;
@property (nonatomic, assign) NSTimeInterval endTime;
@property (nonatomic, copy) NSString *rawText;
@property (nonatomic, copy) NSString *cleanText;
@property (nonatomic, copy, nullable) NSString *speakerLabel;
@property (nonatomic, assign) float confidence;
@property (nonatomic, assign) BOOL needsReview;

- (NSDictionary *)toDictionary;
+ (instancetype)fromDictionary:(NSDictionary *)dict;
@end

@interface MVIRecordingRecord : NSObject
@property (nonatomic, copy) NSString *recordID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *audioRelativePath;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, assign) NSTimeInterval createdAt;
@property (nonatomic, assign) int64_t fileSizeBytes;
@property (nonatomic, copy) NSString *languageCode;
@property (nonatomic, copy) NSString *providerName;
@property (nonatomic, copy) NSString *modelName;
@property (nonatomic, copy) NSString *rawTranscript;
@property (nonatomic, copy) NSString *cleanTranscript;
@property (nonatomic, copy) NSArray<MVITranscriptSegment *> *segments;
@property (nonatomic, copy) NSString *status;

- (nullable NSURL *)resolvedAudioURL;
@end

@interface MVIRecordingStore : NSObject

+ (instancetype)shared;

/// Directory where permanent original audio recordings are archived.
- (NSString *)recordingsDirectory;

/// Creates a new permanent .m4a file URL inside Application Support/VoiceVI/Recordings/.
- (NSURL *)allocateNewAudioFileURL;

/// Saves or updates a recording record in SQLite (WAL mode).
- (BOOL)saveRecord:(MVIRecordingRecord *)record;

/// Fetches all recordings ordered newest-first, optionally filtered by search query.
- (NSArray<MVIRecordingRecord *> *)fetchAllMatching:(nullable NSString *)searchQuery;

/// Deletes recording metadata and its archived audio file from disk.
- (BOOL)deleteRecordID:(NSString *)recordID;

/// Updates display name or edited clean transcript.
- (BOOL)renameRecordID:(NSString *)recordID newName:(NSString *)newName;
- (BOOL)updateCleanTranscriptForRecordID:(NSString *)recordID cleanText:(NSString *)cleanText segments:(NSArray<MVITranscriptSegment *> *)segments;

/// Total archived audio storage size in bytes.
- (int64_t)totalAudioStorageBytes;

@end

NS_ASSUME_NONNULL_END
