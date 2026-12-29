#import "MVIExporter.h"
#import <UIKit/UIKit.h>

static NSString *MVIFormatSRTTime(NSTimeInterval t, BOOL vtt) {
    int totalMs = (int)MAX(0, llround(t * 1000.0));
    int ms = totalMs % 1000;
    int s = (totalMs / 1000) % 60;
    int m = (totalMs / 60000) % 60;
    int h = totalMs / 3600000;
    return [NSString stringWithFormat:@"%02d:%02d:%02d%@%03d", h, m, s, (vtt ? @"." : @","), ms];
}

static NSString *MVIFormatShortTime(NSTimeInterval t) {
    int total = (int)MAX(0, llround(t));
    return [NSString stringWithFormat:@"%02d:%02d", total / 60, total % 60];
}

static NSString *MVISafeFilename(NSString *name) {
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:?%*|\"<>"];
    NSString *clean = [[name componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@"_"];
    clean = [clean stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return clean.length > 0 ? clean : @"VoiceVI_Transcript";
}

@implementation MVIExporter

+ (nullable NSURL *)exportRecord:(MVIRecordingRecord *)record
                          format:(MVIExportFormat)format
                          useRaw:(BOOL)useRaw
               includeTimestamps:(BOOL)includeTimestamps {
    if (!record) return nil;
    NSString *baseName = MVISafeFilename(record.name);
    NSString *ext = @"txt";
    switch (format) {
        case MVIExportFormatTXT:  ext = @"txt"; break;
        case MVIExportFormatSRT:  ext = @"srt"; break;
        case MVIExportFormatVTT:  ext = @"vtt"; break;
        case MVIExportFormatJSON: ext = @"json"; break;
        case MVIExportFormatPDF:  ext = @"pdf"; break;
    }

    NSURL *outURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
                                            [NSString stringWithFormat:@"%@.%@", baseName, ext]]];
    [[NSFileManager defaultManager] removeItemAtURL:outURL error:nil];

    if (format == MVIExportFormatJSON) {
        NSMutableArray *segs = [NSMutableArray array];
        for (MVITranscriptSegment *s in record.segments) {
            [segs addObject:[s toDictionary]];
        }
        NSDictionary *payload = @{
            @"id": record.recordID ?: @"",
            @"name": record.name ?: @"",
            @"duration": @(record.duration),
            @"created_at": @(record.createdAt),
            @"language": record.languageCode ?: @"vi",
            @"provider": record.providerName ?: @"",
            @"model": record.modelName ?: @"",
            @"raw_transcript": record.rawTranscript ?: @"",
            @"clean_transcript": record.cleanTranscript ?: @"",
            @"segments": segs,
        };
        NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:NSJSONWritingPrettyPrinted error:nil];
        if (data && [data writeToURL:outURL atomically:YES]) return outURL;
        return nil;
    }

    if (format == MVIExportFormatSRT || format == MVIExportFormatVTT) {
        BOOL vtt = (format == MVIExportFormatVTT);
        NSMutableString *buf = [NSMutableString string];
        if (vtt) [buf appendString:@"WEBVTT\n\n"];

        NSArray<MVITranscriptSegment *> *segs = record.segments;
        if (segs.count == 0) {
            NSString *txt = useRaw ? record.rawTranscript : record.cleanTranscript;
            if (!vtt) [buf appendString:@"1\n"];
            [buf appendFormat:@"%@ --> %@\n%@\n\n", MVIFormatSRTTime(0, vtt), MVIFormatSRTTime(MAX(record.duration, 1.0), vtt), txt ?: @""];
        } else {
            for (NSUInteger i = 0; i < segs.count; i++) {
                MVITranscriptSegment *s = segs[i];
                NSString *txt = useRaw ? s.rawText : s.cleanText;
                if (s.speakerLabel.length > 0) {
                    txt = [NSString stringWithFormat:@"%@: %@", s.speakerLabel, txt];
                }
                if (!vtt) [buf appendFormat:@"%lu\n", (unsigned long)(i + 1)];
                [buf appendFormat:@"%@ --> %@\n%@\n\n",
                 MVIFormatSRTTime(s.startTime, vtt),
                 MVIFormatSRTTime(MAX(s.endTime, s.startTime + 0.3), vtt),
                 txt ?: @""];
            }
        }
        if ([buf writeToURL:outURL atomically:YES encoding:NSUTF8StringEncoding error:nil]) return outURL;
        return nil;
    }

    // Build human-readable text for TXT and PDF
    NSMutableString *body = [NSMutableString string];
    [body appendFormat:@"%@\n", record.name ?: @"Bản ghi VoiceVI"];
    [body appendFormat:@"Chế độ: %@ · Thời lượng: %@ · %@\n\n",
     useRaw ? @"RAW (Gốc)" : @"CLEAN (Chuẩn hóa)",
     MVIFormatShortTime(record.duration),
     record.providerName.length > 0 ? record.providerName : @"Apple Speech"];

    if (includeTimestamps && record.segments.count > 0) {
        for (MVITranscriptSegment *s in record.segments) {
            NSString *txt = useRaw ? s.rawText : s.cleanText;
            NSString *spk = s.speakerLabel.length > 0 ? [NSString stringWithFormat:@"%@: ", s.speakerLabel] : @"";
            NSString *flag = s.needsReview ? @" [cần kiểm tra]" : @"";
            [body appendFormat:@"[%@ - %@] %@%@%@\n",
             MVIFormatShortTime(s.startTime), MVIFormatShortTime(s.endTime), spk, txt ?: @"", flag];
        }
    } else {
        [body appendString:(useRaw ? (record.rawTranscript ?: @"") : (record.cleanTranscript ?: @""))];
    }

    if (format == MVIExportFormatTXT) {
        if ([body writeToURL:outURL atomically:YES encoding:NSUTF8StringEncoding error:nil]) return outURL;
        return nil;
    }

    // Multi-page PDF via UIGraphicsPDFRenderer (native Vietnamese Unicode)
    CGRect pageRect = CGRectMake(0, 0, 595.2, 841.8); // A4
    CGFloat margin = 42.0;
    CGRect textRect = CGRectInset(pageRect, margin, margin);

    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.lineSpacing = 4.0;
    NSAttributedString *attr = [[NSAttributedString alloc] initWithString:body attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:12.0],
        NSForegroundColorAttributeName: UIColor.blackColor,
        NSParagraphStyleAttributeName: ps,
    }];

    NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:attr];
    NSLayoutManager *layout = [[NSLayoutManager alloc] init];
    [storage addLayoutManager:layout];

    UIGraphicsPDFRenderer *renderer = [[UIGraphicsPDFRenderer alloc] initWithBounds:pageRect];
    NSError *pdfErr = nil;
    BOOL ok = [renderer writePDFToURL:outURL withActions:^(UIGraphicsPDFRendererContext *ctx) {
        NSUInteger glyphIdx = 0;
        NSUInteger totalGlyphs = layout.numberOfGlyphs;
        if (totalGlyphs == 0) {
            [ctx beginPage];
            return;
        }
        while (glyphIdx < totalGlyphs) {
            NSTextContainer *container = [[NSTextContainer alloc] initWithSize:textRect.size];
            [layout addTextContainer:container];
            NSRange glyphRange = [layout glyphRangeForTextContainer:container];
            if (glyphRange.length == 0) break;
            [ctx beginPage];
            [layout drawGlyphsForGlyphRange:glyphRange atPoint:textRect.origin];
            glyphIdx = NSMaxRange(glyphRange);
        }
    } error:&pdfErr];

    return (ok && !pdfErr) ? outURL : nil;
}

@end
