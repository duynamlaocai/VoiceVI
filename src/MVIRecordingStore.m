#import "MVIRecordingStore.h"
#import <sqlite3.h>

@implementation MVITranscriptSegment

- (NSDictionary *)toDictionary {
    return @{
        @"start": @(self.startTime),
        @"end": @(self.endTime),
        @"raw": self.rawText ?: @"",
        @"clean": self.cleanText ?: @"",
        @"speaker": self.speakerLabel ?: @"",
        @"conf": @(self.confidence),
        @"review": @(self.needsReview),
    };
}

+ (instancetype)fromDictionary:(NSDictionary *)dict {
    MVITranscriptSegment *seg = [[MVITranscriptSegment alloc] init];
    seg.startTime = [dict[@"start"] doubleValue];
    seg.endTime = [dict[@"end"] doubleValue];
    seg.rawText = [dict[@"raw"] isKindOfClass:[NSString class]] ? dict[@"raw"] : @"";
    seg.cleanText = [dict[@"clean"] isKindOfClass:[NSString class]] ? dict[@"clean"] : seg.rawText;
    NSString *spk = [dict[@"speaker"] isKindOfClass:[NSString class]] ? dict[@"speaker"] : @"";
    seg.speakerLabel = spk.length > 0 ? spk : nil;
    seg.confidence = [dict[@"conf"] floatValue];
    seg.needsReview = [dict[@"review"] boolValue];
    return seg;
}

@end

@implementation MVIRecordingRecord

- (nullable NSURL *)resolvedAudioURL {
    if (self.audioRelativePath.length == 0) return nil;
    NSString *full = [[[MVIRecordingStore shared] recordingsDirectory] stringByAppendingPathComponent:self.audioRelativePath];
    if ([[NSFileManager defaultManager] fileExistsAtPath:full]) {
        return [NSURL fileURLWithPath:full];
    }
    return nil;
}

@end

@interface MVIRecordingStore ()
@property (nonatomic, assign) sqlite3 *db;
@property (nonatomic, strong) dispatch_queue_t dbQueue;
@end

@implementation MVIRecordingStore

+ (instancetype)shared {
    static MVIRecordingStore *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[MVIRecordingStore alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _dbQueue = dispatch_queue_create("com.neon.voicevi.sqlite", DISPATCH_QUEUE_SERIAL);
        [self openDatabase];
    }
    return self;
}

- (void)dealloc {
    if (_db) {
        sqlite3_close(_db);
        _db = NULL;
    }
}

- (NSString *)baseDirectory {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *root = paths.firstObject ?: NSTemporaryDirectory();
    NSString *dir = [root stringByAppendingPathComponent:@"VoiceVI"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)recordingsDirectory {
    NSString *dir = [[self baseDirectory] stringByAppendingPathComponent:@"Recordings"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSURL *)allocateNewAudioFileURL {
    NSString *name = [NSString stringWithFormat:@"rec_%@.m4a", NSUUID.UUID.UUIDString];
    return [NSURL fileURLWithPath:[[self recordingsDirectory] stringByAppendingPathComponent:name]];
}

- (void)openDatabase {
    NSString *dbPath = [[self baseDirectory] stringByAppendingPathComponent:@"voicevi.sqlite"];
    if (sqlite3_open_v2(dbPath.UTF8String, &_db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, NULL) != SQLITE_OK) {
        if (_db) {
            sqlite3_close(_db);
            _db = NULL;
        }
        return;
    }
    sqlite3_exec(_db, "PRAGMA journal_mode=WAL;", NULL, NULL, NULL);
    sqlite3_exec(_db, "PRAGMA synchronous=NORMAL;", NULL, NULL, NULL);

    const char *schema =
        "CREATE TABLE IF NOT EXISTS recordings ("
        "id TEXT PRIMARY KEY,"
        "name TEXT NOT NULL,"
        "audio_rel TEXT,"
        "duration REAL DEFAULT 0,"
        "created_at REAL NOT NULL,"
        "file_size INTEGER DEFAULT 0,"
        "lang TEXT DEFAULT 'vi',"
        "provider TEXT DEFAULT '',"
        "model TEXT DEFAULT '',"
        "raw_text TEXT DEFAULT '',"
        "clean_text TEXT DEFAULT '',"
        "segments_json TEXT DEFAULT '[]',"
        "status TEXT DEFAULT 'completed'"
        ");"
        "CREATE INDEX IF NOT EXISTS idx_recordings_created ON recordings(created_at DESC);";
    sqlite3_exec(_db, schema, NULL, NULL, NULL);
}

static NSString *MVISegmentsToJSON(NSArray<MVITranscriptSegment *> *segments) {
    if (segments.count == 0) return @"[]";
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:segments.count];
    for (MVITranscriptSegment *s in segments) {
        [arr addObject:[s toDictionary]];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:nil];
    return data ? ([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"[]") : @"[]";
}

static NSArray<MVITranscriptSegment *> *MVISegmentsFromJSON(NSString *jsonStr) {
    if (jsonStr.length < 2) return @[];
    NSData *data = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
    id obj = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![obj isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray<MVITranscriptSegment *> *out = [NSMutableArray array];
    for (id item in (NSArray *)obj) {
        if ([item isKindOfClass:[NSDictionary class]]) {
            [out addObject:[MVITranscriptSegment fromDictionary:item]];
        }
    }
    return out;
}

static NSString *MVIColString(sqlite3_stmt *stmt, int col) {
    const unsigned char *txt = sqlite3_column_text(stmt, col);
    return txt ? [NSString stringWithUTF8String:(const char *)txt] : @"";
}

- (BOOL)saveRecord:(MVIRecordingRecord *)record {
    if (!record || record.recordID.length == 0) return NO;
    __block BOOL ok = NO;
    dispatch_sync(self.dbQueue, ^{
        if (!self.db) return;
        const char *sql =
            "INSERT OR REPLACE INTO recordings "
            "(id, name, audio_rel, duration, created_at, file_size, lang, provider, model, raw_text, clean_text, segments_json, status) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);";
        sqlite3_stmt *stmt = NULL;
        if (sqlite3_prepare_v2(self.db, sql, -1, &stmt, NULL) == SQLITE_OK) {
            NSString *segJSON = MVISegmentsToJSON(record.segments);
            sqlite3_bind_text(stmt, 1, record.recordID.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 2, (record.name ?: @"Bản ghi").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 3, (record.audioRelativePath ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_double(stmt, 4, record.duration);
            sqlite3_bind_double(stmt, 5, record.createdAt > 0 ? record.createdAt : [[NSDate date] timeIntervalSince1970]);
            sqlite3_bind_int64(stmt, 6, record.fileSizeBytes);
            sqlite3_bind_text(stmt, 7, (record.languageCode ?: @"vi").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 8, (record.providerName ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 9, (record.modelName ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 10, (record.rawTranscript ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 11, (record.cleanTranscript ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 12, segJSON.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 13, (record.status ?: @"completed").UTF8String, -1, SQLITE_TRANSIENT);
            ok = (sqlite3_step(stmt) == SQLITE_DONE);
            sqlite3_finalize(stmt);
        }
    });
    return ok;
}

- (NSArray<MVIRecordingRecord *> *)fetchAllMatching:(nullable NSString *)searchQuery {
    __block NSMutableArray<MVIRecordingRecord *> *list = [NSMutableArray array];
    NSString *q = [searchQuery stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    dispatch_sync(self.dbQueue, ^{
        if (!self.db) return;
        const char *sql = q.length > 0
            ? "SELECT id, name, audio_rel, duration, created_at, file_size, lang, provider, model, raw_text, clean_text, segments_json, status "
              "FROM recordings WHERE name LIKE ? OR clean_text LIKE ? OR raw_text LIKE ? ORDER BY created_at DESC LIMIT 200;"
            : "SELECT id, name, audio_rel, duration, created_at, file_size, lang, provider, model, raw_text, clean_text, segments_json, status "
              "FROM recordings ORDER BY created_at DESC LIMIT 200;";
        sqlite3_stmt *stmt = NULL;
        if (sqlite3_prepare_v2(self.db, sql, -1, &stmt, NULL) == SQLITE_OK) {
            if (q.length > 0) {
                NSString *like = [NSString stringWithFormat:@"%%%@%%", q];
                sqlite3_bind_text(stmt, 1, like.UTF8String, -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(stmt, 2, like.UTF8String, -1, SQLITE_TRANSIENT);
                sqlite3_bind_text(stmt, 3, like.UTF8String, -1, SQLITE_TRANSIENT);
            }
            while (sqlite3_step(stmt) == SQLITE_ROW) {
                MVIRecordingRecord *r = [[MVIRecordingRecord alloc] init];
                r.recordID = MVIColString(stmt, 0);
                r.name = MVIColString(stmt, 1);
                r.audioRelativePath = MVIColString(stmt, 2);
                r.duration = sqlite3_column_double(stmt, 3);
                r.createdAt = sqlite3_column_double(stmt, 4);
                r.fileSizeBytes = sqlite3_column_int64(stmt, 5);
                r.languageCode = MVIColString(stmt, 6);
                r.providerName = MVIColString(stmt, 7);
                r.modelName = MVIColString(stmt, 8);
                r.rawTranscript = MVIColString(stmt, 9);
                r.cleanTranscript = MVIColString(stmt, 10);
                r.segments = MVISegmentsFromJSON(MVIColString(stmt, 11));
                r.status = MVIColString(stmt, 12);
                [list addObject:r];
            }
            sqlite3_finalize(stmt);
        }
    });
    return list;
}

- (BOOL)deleteRecordID:(NSString *)recordID {
    if (recordID.length == 0) return NO;
    __block NSString *audioRel = nil;
    __block BOOL ok = NO;
    dispatch_sync(self.dbQueue, ^{
        if (!self.db) return;
        sqlite3_stmt *q = NULL;
        if (sqlite3_prepare_v2(self.db, "SELECT audio_rel FROM recordings WHERE id = ?;", -1, &q, NULL) == SQLITE_OK) {
            sqlite3_bind_text(q, 1, recordID.UTF8String, -1, SQLITE_TRANSIENT);
            if (sqlite3_step(q) == SQLITE_ROW) {
                audioRel = MVIColString(q, 0);
            }
            sqlite3_finalize(q);
        }
        sqlite3_stmt *del = NULL;
        if (sqlite3_prepare_v2(self.db, "DELETE FROM recordings WHERE id = ?;", -1, &del, NULL) == SQLITE_OK) {
            sqlite3_bind_text(del, 1, recordID.UTF8String, -1, SQLITE_TRANSIENT);
            ok = (sqlite3_step(del) == SQLITE_DONE);
            sqlite3_finalize(del);
        }
    });
    if (audioRel.length > 0) {
        NSString *full = [[self recordingsDirectory] stringByAppendingPathComponent:audioRel];
        [[NSFileManager defaultManager] removeItemAtPath:full error:nil];
    }
    return ok;
}

- (BOOL)renameRecordID:(NSString *)recordID newName:(NSString *)newName {
    if (recordID.length == 0 || newName.length == 0) return NO;
    __block BOOL ok = NO;
    dispatch_sync(self.dbQueue, ^{
        if (!self.db) return;
        sqlite3_stmt *stmt = NULL;
        if (sqlite3_prepare_v2(self.db, "UPDATE recordings SET name = ? WHERE id = ?;", -1, &stmt, NULL) == SQLITE_OK) {
            sqlite3_bind_text(stmt, 1, newName.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 2, recordID.UTF8String, -1, SQLITE_TRANSIENT);
            ok = (sqlite3_step(stmt) == SQLITE_DONE);
            sqlite3_finalize(stmt);
        }
    });
    return ok;
}

- (BOOL)updateCleanTranscriptForRecordID:(NSString *)recordID cleanText:(NSString *)cleanText segments:(NSArray<MVITranscriptSegment *> *)segments {
    if (recordID.length == 0) return NO;
    __block BOOL ok = NO;
    dispatch_sync(self.dbQueue, ^{
        if (!self.db) return;
        sqlite3_stmt *stmt = NULL;
        if (sqlite3_prepare_v2(self.db, "UPDATE recordings SET clean_text = ?, segments_json = ? WHERE id = ?;", -1, &stmt, NULL) == SQLITE_OK) {
            NSString *segJSON = MVISegmentsToJSON(segments);
            sqlite3_bind_text(stmt, 1, (cleanText ?: @"").UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 2, segJSON.UTF8String, -1, SQLITE_TRANSIENT);
            sqlite3_bind_text(stmt, 3, recordID.UTF8String, -1, SQLITE_TRANSIENT);
            ok = (sqlite3_step(stmt) == SQLITE_DONE);
            sqlite3_finalize(stmt);
        }
    });
    return ok;
}

- (int64_t)totalAudioStorageBytes {
    NSString *dir = [self recordingsDirectory];
    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil];
    int64_t total = 0;
    for (NSString *f in files) {
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:[dir stringByAppendingPathComponent:f] error:nil];
        total += [attrs fileSize];
    }
    return total;
}

@end
