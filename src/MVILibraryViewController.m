#import "MVILibraryViewController.h"
#import "MVIRecordingStore.h"
#import "MVIExporter.h"
#import "MVIComposerBridge.h"
#import <AVFoundation/AVFoundation.h>

static NSString *MVILibFormatDuration(NSTimeInterval t) {
    int total = (int)MAX(0, llround(t));
    return [NSString stringWithFormat:@"%02d:%02d", total / 60, total % 60];
}

#pragma mark - Detail + Synced Audio Player ViewController

@interface MVIRecordingDetailViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, AVAudioPlayerDelegate>
@property (nonatomic, strong) MVIRecordingRecord *record;
@property (nonatomic, assign) BOOL showRaw;
@property (nonatomic, strong) UISegmentedControl *modeSegment;
@property (nonatomic, strong) UITableView *segmentTable;
@property (nonatomic, strong) UITextView *plainTextView;
@property (nonatomic, strong) UIView *playerBar;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *speedButton;
@property (nonatomic, strong) UISlider *scrubber;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, strong) NSTimer *syncTimer;
@property (nonatomic, assign) NSInteger activeSegmentIndex;
@property (nonatomic, assign) float playbackRate;
@end

@implementation MVIRecordingDetailViewController

- (instancetype)initWithRecord:(MVIRecordingRecord *)record {
    self = [super init];
    if (self) {
        _record = record;
        _activeSegmentIndex = -1;
        _playbackRate = 1.0f;
    }
    return self;
}

- (void)dealloc {
    [self stopPlayer];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.record.name;
    self.view.backgroundColor = [UIColor colorWithRed:0.08 green:0.08 blue:0.10 alpha:1.0];
    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }

    UIBarButtonItem *exportBtn = [[UIBarButtonItem alloc] initWithTitle:@"Xuất"
                                                                  style:UIBarButtonItemStylePlain
                                                                 target:self
                                                                 action:@selector(didTapExport)];
    UIBarButtonItem *copyBtn = [[UIBarButtonItem alloc] initWithTitle:@"Chép"
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(didTapCopy)];
    self.navigationItem.rightBarButtonItems = @[exportBtn, copyBtn];

    self.modeSegment = [[UISegmentedControl alloc] initWithItems:@[@"CLEAN (Chuẩn)", @"RAW (Gốc AI)"]];
    self.modeSegment.selectedSegmentIndex = 0;
    [self.modeSegment addTarget:self action:@selector(didChangeMode) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.modeSegment];

    self.segmentTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.segmentTable.backgroundColor = UIColor.clearColor;
    self.segmentTable.dataSource = self;
    self.segmentTable.delegate = self;
    self.segmentTable.separatorColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    [self.view addSubview:self.segmentTable];

    self.plainTextView = [[UITextView alloc] init];
    self.plainTextView.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1.0];
    self.plainTextView.textColor = UIColor.whiteColor;
    self.plainTextView.font = [UIFont systemFontOfSize:15.5];
    self.plainTextView.layer.cornerRadius = 12.0;
    self.plainTextView.editable = NO;
    [self.view addSubview:self.plainTextView];

    self.playerBar = [[UIView alloc] init];
    self.playerBar.backgroundColor = [UIColor colorWithWhite:0.13 alpha:1.0];
    self.playerBar.layer.cornerRadius = 16.0;
    [self.view addSubview:self.playerBar];

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.playButton setTitle:@"▶ Phát" forState:UIControlStateNormal];
    [self.playButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.playButton.backgroundColor = [UIColor colorWithRed:0.04 green:0.49 blue:1.0 alpha:1.0];
    self.playButton.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold];
    self.playButton.layer.cornerRadius = 16.0;
    [self.playButton addTarget:self action:@selector(didTapPlayPause) forControlEvents:UIControlEventTouchUpInside];
    [self.playerBar addSubview:self.playButton];

    self.speedButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.speedButton setTitle:@"1.0x" forState:UIControlStateNormal];
    [self.speedButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.speedButton.backgroundColor = [UIColor colorWithWhite:0.22 alpha:1.0];
    self.speedButton.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightSemibold];
    self.speedButton.layer.cornerRadius = 14.0;
    [self.speedButton addTarget:self action:@selector(didTapSpeed) forControlEvents:UIControlEventTouchUpInside];
    [self.playerBar addSubview:self.speedButton];

    self.scrubber = [[UISlider alloc] init];
    self.scrubber.minimumValue = 0.0f;
    self.scrubber.maximumValue = (float)MAX(self.record.duration, 1.0);
    [self.scrubber addTarget:self action:@selector(didScrub:) forControlEvents:UIControlEventValueChanged];
    [self.playerBar addSubview:self.scrubber];

    self.timeLabel = [[UILabel alloc] init];
    self.timeLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    self.timeLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
    self.timeLabel.textAlignment = NSTextAlignmentRight;
    self.timeLabel.text = [NSString stringWithFormat:@"00:00 / %@", MVILibFormatDuration(self.record.duration)];
    [self.playerBar addSubview:self.timeLabel];

    BOOL hasAudio = ([self.record resolvedAudioURL] != nil);
    self.playerBar.hidden = !hasAudio;
    [self refreshContent];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopPlayer];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat top = self.view.safeAreaInsets.top + 8.0;
    CGFloat bottom = MAX(self.view.safeAreaInsets.bottom, 12.0);

    self.modeSegment.frame = CGRectMake(16, top, w - 32, 32);

    CGFloat playerH = self.playerBar.hidden ? 0.0 : 92.0;
    CGFloat contentTop = CGRectGetMaxY(self.modeSegment.frame) + 10.0;
    CGFloat contentH = MAX(100.0, h - contentTop - playerH - bottom - 12.0);
    CGRect contentFrame = CGRectMake(12, contentTop, w - 24, contentH);
    self.segmentTable.frame = contentFrame;
    self.plainTextView.frame = contentFrame;

    if (!self.playerBar.hidden) {
        self.playerBar.frame = CGRectMake(12, h - bottom - playerH, w - 24, playerH);
        CGFloat pw = self.playerBar.bounds.size.width;
        self.scrubber.frame = CGRectMake(14, 10, pw - 28, 28);
        self.playButton.frame = CGRectMake(14, 46, 92, 34);
        self.speedButton.frame = CGRectMake(114, 48, 56, 30);
        self.timeLabel.frame = CGRectMake(176, 52, pw - 190, 22);
    }
}

- (void)refreshContent {
    BOOL hasSegs = (self.record.segments.count > 0);
    self.segmentTable.hidden = !hasSegs;
    self.plainTextView.hidden = hasSegs;
    if (hasSegs) {
        [self.segmentTable reloadData];
    } else {
        self.plainTextView.text = self.showRaw ? self.record.rawTranscript : self.record.cleanTranscript;
    }
}

- (void)didChangeMode {
    self.showRaw = (self.modeSegment.selectedSegmentIndex == 1);
    [self refreshContent];
}

- (void)didTapCopy {
    NSString *txt = self.showRaw ? self.record.rawTranscript : self.record.cleanTranscript;
    [UIPasteboard generalPasteboard].string = txt ?: @"";
    [MVIComposerBridge showToast:(self.showRaw ? @"Đã chép bản RAW" : @"Đã chép bản CLEAN")];
}

- (void)didTapExport {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Xuất bản ghi"
                                                                   message:@"Chọn định dạng xuất file:"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    void (^runExport)(MVIExportFormat) = ^(MVIExportFormat fmt) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        NSURL *url = [MVIExporter exportRecord:self.record format:fmt useRaw:self.showRaw includeTimestamps:YES];
        if (!url) {
            [MVIComposerBridge showToast:@"Lỗi xuất file"];
            return;
        }
        UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
        if (share.popoverPresentationController) {
            share.popoverPresentationController.sourceView = self.view;
            share.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width - 40, 80, 1, 1);
        }
        [self presentViewController:share animated:YES completion:nil];
    };
    [sheet addAction:[UIAlertAction actionWithTitle:@"TXT (Văn bản + Timestamp)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { runExport(MVIExportFormatTXT); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"PDF (Tài liệu in/gửi)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { runExport(MVIExportFormatPDF); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"SRT (Phụ đề)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { runExport(MVIExportFormatSRT); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"VTT (WebVTT)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { runExport(MVIExportFormatVTT); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"JSON (Dữ liệu RAW + CLEAN)" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { runExport(MVIExportFormatJSON); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = self.view;
        sheet.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width - 40, 80, 1, 1);
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

#pragma mark - Synced Audio Playback

- (BOOL)preparePlayerIfNeeded {
    if (self.player) return YES;
    NSURL *url = [self.record resolvedAudioURL];
    if (!url) return NO;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:nil];
    [session setActive:YES error:nil];
    NSError *err = nil;
    self.player = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&err];
    if (err || !self.player) return NO;
    self.player.delegate = self;
    self.player.enableRate = YES;
    self.player.rate = self.playbackRate;
    [self.player prepareToPlay];
    self.scrubber.maximumValue = (float)MAX(self.player.duration, 0.1);
    return YES;
}

- (void)stopPlayer {
    [self.syncTimer invalidate];
    self.syncTimer = nil;
    if (self.player) {
        [self.player stop];
        self.player = nil;
    }
}

- (void)didTapPlayPause {
    if (![self preparePlayerIfNeeded]) {
        [MVIComposerBridge showToast:@"Không có file âm thanh gốc cho bản ghi này"];
        return;
    }
    if (self.player.isPlaying) {
        [self.player pause];
        [self.syncTimer invalidate];
        self.syncTimer = nil;
        [self.playButton setTitle:@"▶ Phát" forState:UIControlStateNormal];
    } else {
        self.player.rate = self.playbackRate;
        [self.player play];
        [self.playButton setTitle:@"⏸ Dừng" forState:UIControlStateNormal];
        __weak typeof(self) weakSelf = self;
        self.syncTimer = [NSTimer scheduledTimerWithTimeInterval:0.08 repeats:YES block:^(NSTimer *t) {
            [weakSelf onSyncTick];
        }];
    }
}

- (void)didTapSpeed {
    NSArray<NSNumber *> *rates = @[@0.75, @1.0, @1.25, @1.5, @2.0];
    NSUInteger next = 1;
    for (NSUInteger i = 0; i < rates.count; i++) {
        if (fabsf(rates[i].floatValue - self.playbackRate) < 0.05f) {
            next = (i + 1) % rates.count;
            break;
        }
    }
    self.playbackRate = rates[next].floatValue;
    [self.speedButton setTitle:[NSString stringWithFormat:@"%.2gx", self.playbackRate] forState:UIControlStateNormal];
    if (self.player) {
        self.player.rate = self.playbackRate;
    }
}

- (void)didScrub:(UISlider *)slider {
    if (![self preparePlayerIfNeeded]) return;
    self.player.currentTime = slider.value;
    [self onSyncTick];
}

- (void)onSyncTick {
    if (!self.player) return;
    NSTimeInterval cur = self.player.currentTime;
    self.scrubber.value = (float)cur;
    self.timeLabel.text = [NSString stringWithFormat:@"%@ / %@", MVILibFormatDuration(cur), MVILibFormatDuration(self.player.duration)];

    NSInteger found = -1;
    for (NSInteger i = 0; i < (NSInteger)self.record.segments.count; i++) {
        MVITranscriptSegment *s = self.record.segments[i];
        if (cur >= s.startTime && cur <= MAX(s.endTime, s.startTime + 0.25)) {
            found = i;
            break;
        }
    }
    if (found != self.activeSegmentIndex) {
        self.activeSegmentIndex = found;
        [self.segmentTable reloadData];
        if (found >= 0) {
            [self.segmentTable scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:found inSection:0]
                                     atScrollPosition:UITableViewScrollPositionMiddle
                                             animated:YES];
        }
    }
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    [self.syncTimer invalidate];
    self.syncTimer = nil;
    [self.playButton setTitle:@"▶ Phát" forState:UIControlStateNormal];
    self.activeSegmentIndex = -1;
    [self.segmentTable reloadData];
}

#pragma mark - Segment Table (Tap to Seek & Edit)

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.record.segments.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SegCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"SegCell"];
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.font = [UIFont systemFontOfSize:15.0];
        cell.detailTextLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightMedium];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    MVITranscriptSegment *seg = self.record.segments[indexPath.row];
    NSString *txt = self.showRaw ? seg.rawText : seg.cleanText;
    NSString *flag = seg.needsReview ? @"  ⚠️ Cần kiểm tra" : @"";
    NSString *spk = seg.speakerLabel.length > 0 ? [NSString stringWithFormat:@"%@ · ", seg.speakerLabel] : @"";

    cell.textLabel.text = txt;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%@ - %@%@",
                                 spk, MVILibFormatDuration(seg.startTime), MVILibFormatDuration(seg.endTime), flag];
    cell.detailTextLabel.textColor = seg.needsReview ? UIColor.systemOrangeColor : [UIColor colorWithWhite:0.58 alpha:1.0];

    BOOL isActive = (indexPath.row == self.activeSegmentIndex);
    cell.backgroundColor = isActive
        ? [UIColor colorWithRed:0.04 green:0.49 blue:1.0 alpha:0.22]
        : UIColor.clearColor;
    cell.textLabel.textColor = isActive ? UIColor.whiteColor : [UIColor colorWithWhite:0.92 alpha:1.0];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    MVITranscriptSegment *seg = self.record.segments[indexPath.row];
    if ([self preparePlayerIfNeeded]) {
        self.player.currentTime = seg.startTime;
        self.player.rate = self.playbackRate;
        [self.player play];
        [self.playButton setTitle:@"⏸ Dừng" forState:UIControlStateNormal];
        if (!self.syncTimer) {
            __weak typeof(self) weakSelf = self;
            self.syncTimer = [NSTimer scheduledTimerWithTimeInterval:0.08 repeats:YES block:^(NSTimer *t) {
                [weakSelf onSyncTick];
            }];
        }
        [self onSyncTick];
    }
}

@end

#pragma mark - Library List ViewController

@interface MVILibraryViewController () <UISearchResultsUpdating>
@property (nonatomic, copy) NSArray<MVIRecordingRecord *> *records;
@property (nonatomic, strong) UISearchController *searchController;
@end

@implementation MVILibraryViewController

- (instancetype)init {
    if (@available(iOS 13.0, *)) {
        self = [super initWithStyle:UITableViewStyleInsetGrouped];
    } else {
        self = [super initWithStyle:UITableViewStyleGrouped];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Thư viện bản ghi";
    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Tìm tên hoặc nội dung bản ghi...";
    self.navigationItem.searchController = self.searchController;
    [self reloadRecordsWithQuery:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadRecordsWithQuery:self.searchController.searchBar.text];
}

- (void)reloadRecordsWithQuery:(nullable NSString *)query {
    self.records = [[MVIRecordingStore shared] fetchAllMatching:query];
    [self.tableView reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self reloadRecordsWithQuery:searchController.searchBar.text];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.records.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    int64_t bytes = [[MVIRecordingStore shared] totalAudioStorageBytes];
    NSString *sizeStr = [NSByteCountFormatter stringFromByteCount:bytes countStyle:NSByteCountFormatterCountStyleFile];
    return [NSString stringWithFormat:@"Tổng: %lu bản ghi · Dung lượng âm thanh gốc: %@\nVuốt sang trái để xóa, chạm vào bản ghi để nghe đồng bộ và xuất TXT/PDF/SRT/VTT/JSON.",
            (unsigned long)self.records.count, sizeStr];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"RecCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"RecCell"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    MVIRecordingRecord *r = self.records[indexPath.row];
    cell.textLabel.text = r.name;
    NSString *snippet = r.cleanTranscript.length > 0 ? r.cleanTranscript : r.rawTranscript;
    if (snippet.length > 52) snippet = [[snippet substringToIndex:52] stringByAppendingString:@"..."];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", MVILibFormatDuration(r.duration), snippet.length > 0 ? snippet : @"(Chỉ có âm thanh)"];
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.58 alpha:1.0];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    MVIRecordingRecord *r = self.records[indexPath.row];
    MVIRecordingDetailViewController *detail = [[MVIRecordingDetailViewController alloc] initWithRecord:r];
    [self.navigationController pushViewController:detail animated:YES];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        MVIRecordingRecord *r = self.records[indexPath.row];
        [[MVIRecordingStore shared] deleteRecordID:r.recordID];
        [self reloadRecordsWithQuery:self.searchController.searchBar.text];
    }
}

@end
