#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, MVILanguage) {
    MVILanguageVI = 0,
    MVILanguageEN = 1,
};

typedef NS_ENUM(NSInteger, MVIMode) {
    MVIModeAudio = 0,
    MVIModeText  = 1,
};

@interface MVIConfig : NSObject

+ (instancetype)shared;

@property (nonatomic, assign) MVILanguage language;
@property (nonatomic, assign) MVIMode mode;
@property (nonatomic, assign) BOOL smartPausePunctuation;
@property (nonatomic, assign) BOOL autoInsertOnStop;
@property (nonatomic, assign) BOOL autoCopyFallback;
@property (nonatomic, assign) BOOL preferOnDevice;
@property (nonatomic, assign) BOOL useTinyASR;
@property (nonatomic, assign) BOOL habitMemoryEnabled;
@property (nonatomic, assign) BOOL autoHideKeyboard;
@property (nonatomic, assign) BOOL aiChatMode;
@property (nonatomic, assign) BOOL disableInCurrentApp;
@property (nonatomic, assign) BOOL cloudConsentGranted;
@property (nonatomic, assign) double commaPauseThreshold;
@property (nonatomic, assign) double periodPauseThreshold;
@property (nonatomic, assign) double floatingX;
@property (nonatomic, assign) double floatingY;
@property (nonatomic, assign) BOOL hasSavedFloatingPosition;
@property (nonatomic, copy) NSString *sttEndpointURL;
@property (nonatomic, copy) NSString *sttApiKey;
@property (nonatomic, copy) NSString *sttModel;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, NSString *> *> *customReplacements;
@property (nonatomic, copy) NSArray<NSString *> *ignoredBundleIDs;

- (NSString *)localeIdentifier;
- (NSString *)shortLanguageCode;
- (BOOL)isBundleIDIgnored:(NSString *)bundleID;
- (BOOL)isCurrentAppIgnored;
- (void)resetDefaults;

@end
