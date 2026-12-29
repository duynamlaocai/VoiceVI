#import <Foundation/Foundation.h>
#import "MVIRecordingStore.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MVIExportFormat) {
    MVIExportFormatTXT  = 0,
    MVIExportFormatSRT  = 1,
    MVIExportFormatVTT  = 2,
    MVIExportFormatJSON = 3,
    MVIExportFormatPDF  = 4,
};

@interface MVIExporter : NSObject

+ (nullable NSURL *)exportRecord:(MVIRecordingRecord *)record
                          format:(MVIExportFormat)format
                          useRaw:(BOOL)useRaw
               includeTimestamps:(BOOL)includeTimestamps;

@end

NS_ASSUME_NONNULL_END
