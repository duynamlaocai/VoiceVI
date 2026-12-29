#import "MVISettingsViewController.h"
#import "MVILibraryViewController.h"
#import "MVIConfig.h"
#import "MVIComposerBridge.h"
#import "MVIFloatingButton.h"
#import "MVISpeechEngine.h"
#import "MVIOfflinePackManager.h"
#import "MVITinyASREngine.h"
#import "MVIHabitMemory.h"

typedef NS_ENUM(NSInteger, MVISettingsSection) {
    MVISettingsSectionToggles = 0,
    MVISettingsSectionActions = 1,
    MVISettingsSectionCount   = 2,
};

typedef NS_ENUM(NSInteger, MVIToggleRow) {
    MVIToggleRowTinyASR      = 0,
    MVIToggleRowSmartPunct   = 1,
    MVIToggleRowAutoHideKb   = 2,
    MVIToggleRowAutoInsert   = 3,
    MVIToggleRowHabitMem     = 4,
    MVIToggleRowOnDevice     = 5,
    MVIToggleRowCloudConsent = 6,
    MVIToggleRowDisableHere  = 7,
    MVIToggleRowCount        = 8,
};

typedef NS_ENUM(NSInteger, MVIActionRow) {
    MVIActionRowTinyASRDownload = 0,
    MVIActionRowTinyASRDelete   = 1,
    MVIActionRowLibrary         = 2,
    MVIActionRowIgnoredApps     = 3,
    MVIActionRowCustomRules     = 4,
    MVIActionRowOfflinePack     = 5,
    MVIActionRowDeleteOffline   = 6,
    MVIActionRowWhisperAPI      = 7,
    MVIActionRowGuide           = 8,
    MVIActionRowResetDefaults   = 9,
    MVIActionRowClearHabits     = 10,
    MVIActionRowCount           = 11,
};

@interface MVIIgnoredAppsViewController : UITableViewController
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, NSString *> *> *apps;
@end

@implementation MVIIgnoredAppsViewController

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
    self.title = @"Bỏ qua ứng dụng";
    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                           target:self
                                                                                           action:@selector(didTapAddBundleID)];
    [self buildAppList];
}

- (void)buildAppList {
    NSMutableDictionary<NSString *, NSString *> *byBundle = [NSMutableDictionary dictionary];

    // 1. Current host app
    NSString *curID = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    if (curID.length > 0) {
        NSString *curName = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleDisplayName"]
            ?: [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"]
            ?: curID;
        byBundle[[curID lowercaseString]] = [NSString stringWithFormat:@"%@ (App đang mở)", curName];
    }

    // 2. Dynamic device scan via LSApplicationWorkspace (works in unsandboxed / system apps)
    Class wsCls = NSClassFromString(@"LSApplicationWorkspace");
    SEL defaultSel = NSSelectorFromString(@"defaultWorkspace");
    if (wsCls && [wsCls respondsToSelector:defaultSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        id ws = [wsCls performSelector:defaultSel];
        SEL allSel = NSSelectorFromString(@"allInstalledApplications");
        if (![ws respondsToSelector:allSel]) {
            allSel = NSSelectorFromString(@"allApplications");
        }
        if (ws && [ws respondsToSelector:allSel]) {
            NSArray *proxies = [ws performSelector:allSel];
            if ([proxies isKindOfClass:[NSArray class]]) {
                SEL idSel = NSSelectorFromString(@"applicationIdentifier");
                SEL nameSel = NSSelectorFromString(@"localizedName");
                SEL typeSel = NSSelectorFromString(@"applicationType");
                for (id proxy in proxies) {
                    NSString *bid = [proxy respondsToSelector:idSel] ? [proxy performSelector:idSel] : nil;
                    if (![bid isKindOfClass:[NSString class]] || bid.length == 0) continue;
                    NSString *appType = [proxy respondsToSelector:typeSel] ? [proxy performSelector:typeSel] : @"";
                    if ([appType isKindOfClass:[NSString class]] && [appType isEqualToString:@"Internal"]) continue;
                    NSString *name = [proxy respondsToSelector:nameSel] ? [proxy performSelector:nameSel] : bid;
                    if (![name isKindOfClass:[NSString class]] || name.length == 0) name = bid;
                    NSString *low = [bid lowercaseString];
                    if (!byBundle[low]) {
                        byBundle[low] = name;
                    }
                }
            }
        }
#pragma clang diagnostic pop
    }

    // 3. Built-in common apps so sandboxed processes still get a full selectable list
    NSArray<NSArray<NSString *> *> *builtins = @[
        @[@"com.facebook.messenger", @"Messenger"],
        @[@"com.facebook.facebook", @"Facebook"],
        @[@"ph.telegra.telegraph", @"Telegram"],
        @[@"com.zhiliaoapp.musically", @"TikTok"],
        @[@"com.burbn.instagram", @"Instagram"],
        @[@"com.burbn.barcelona", @"Threads"],
        @[@"com.google.ios.youtube", @"YouTube"],
        @[@"com.apple.mobilesafari", @"Safari"],
        @[@"com.google.chrome.ios", @"Chrome"],
        @[@"com.apple.mobilenotes", @"Ghi chú (Notes)"],
        @[@"com.apple.mobilesms", @"Tin nhắn (iMessage)"],
        @[@"com.google.gmail", @"Gmail"],
        @[@"com.beeasy.shopee.vn", @"Shopee"],
        @[@"com.grabtaxi.passenger", @"Grab"],
        @[@"com.mservice.com.vn.momotransfer", @"MoMo"],
        @[@"vn.com.techcombank.bb.app", @"Techcombank"],
        @[@"com.vnpay.vietcombank", @"Vietcombank"],
        @[@"com.mbmobile", @"MB Bank"],
        @[@"com.garena.game.kgvn", @"Liên Quân Mobile"],
        @[@"com.dts.freefireth", @"Free Fire"],
        @[@"com.tencent.ig", @"PUBG Mobile"],
        @[@"com.roblox.robloxmobile", @"Roblox"],
    ];
    for (NSArray<NSString *> *item in builtins) {
        NSString *low = [item[0] lowercaseString];
        if (!byBundle[low]) {
            byBundle[low] = item[1];
        }
    }

    // 4. Ensure any previously saved custom Bundle IDs remain visible
    for (NSString *saved in [MVIConfig shared].ignoredBundleIDs) {
        if (!byBundle[saved]) {
            byBundle[saved] = saved;
        }
    }

    NSMutableArray<NSDictionary<NSString *, NSString *> *> *list = [NSMutableArray array];
    for (NSString *bid in byBundle) {
        [list addObject:@{ @"bundleID": bid, @"name": byBundle[bid] ?: bid }];
    }
    [list sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        BOOL ia = [[MVIConfig shared] isBundleIDIgnored:a[@"bundleID"]];
        BOOL ib = [[MVIConfig shared] isBundleIDIgnored:b[@"bundleID"]];
        if (ia != ib) return ia ? NSOrderedAscending : NSOrderedDescending;
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];
    self.apps = list;
}

- (void)didTapAddBundleID {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Thêm Bundle ID cần bỏ qua"
                                                                   message:@"Nhập mã Bundle ID của app không muốn hiện icon nổi (vd: com.zhiliaoapp.musically)"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"com.example.app";
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Bỏ qua" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *bid = [[alert.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString] ?: @"";
        if (bid.length == 0) return;
        NSMutableArray *cur = [[MVIConfig shared].ignoredBundleIDs mutableCopy];
        if (![cur containsObject:bid]) {
            [cur addObject:bid];
            [MVIConfig shared].ignoredBundleIDs = cur;
        }
        [weakSelf buildAppList];
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.apps.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Tích chọn app không muốn hiện icon nổi Voice. Bấm + ở góc trên để thêm Bundle ID thủ công nếu app chưa có trong danh sách.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"IgnoredAppCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"IgnoredAppCell"];
    }
    NSDictionary *item = self.apps[indexPath.row];
    NSString *bid = item[@"bundleID"] ?: @"";
    NSString *name = item[@"name"] ?: bid;
    BOOL ignored = [[MVIConfig shared] isBundleIDIgnored:bid];

    cell.textLabel.text = name;
    cell.detailTextLabel.text = bid;
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    cell.accessoryType = ignored ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = self.apps[indexPath.row];
    NSString *bid = item[@"bundleID"] ?: @"";
    if (bid.length == 0) return;

    NSMutableArray<NSString *> *cur = [[MVIConfig shared].ignoredBundleIDs mutableCopy];
    BOOL wasIgnored = [cur containsObject:bid];
    if (wasIgnored) {
        [cur removeObject:bid];
    } else {
        [cur addObject:bid];
    }
    [MVIConfig shared].ignoredBundleIDs = cur;
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];

    NSString *curApp = [[[NSBundle mainBundle] bundleIdentifier] lowercaseString] ?: @"";
    if ([bid isEqualToString:curApp] && !wasIgnored) {
        [[MVIFloatingButton shared] setOverlayHidden:YES];
    }
}

@end

@interface MVICustomRulesViewController : UITableViewController
@end

@implementation MVICustomRulesViewController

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
    self.title = @"Từ điển & Gọi tắt";
    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                           target:self
                                                                                           action:@selector(didTapAdd)];
}

- (void)didTapAdd {
    [self presentEditorForIndex:-1];
}

- (void)presentEditorForIndex:(NSInteger)index {
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *rules = [[MVIConfig shared].customReplacements mutableCopy];
    BOOL isEdit = (index >= 0 && index < (NSInteger)rules.count);
    NSDictionary *existing = isEdit ? rules[index] : nil;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:(isEdit ? @"Chỉnh sửa câu từ" : @"Thêm từ nhận diện / gọi tắt")
                                                                   message:@"• Ô 1: câu/từ bạn nói\n• Ô 2: chữ thay thế (để trống để tự xóa bỏ câu đó)"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Khi nói (vd: không được, anh ơi)";
        tf.text = existing[@"from"] ?: @"";
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Đổi thành (vd: k đc, để trống = xóa)";
        tf.text = existing[@"to"] ?: @"";
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *from = [alert.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        NSString *to = alert.textFields[1].text ?: @"";
        if (from.length == 0) return;
        NSDictionary *entry = @{ @"from": from, @"to": to };
        if (isEdit) {
            rules[index] = entry;
        } else {
            [rules addObject:entry];
        }
        [MVIConfig shared].customReplacements = rules;
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[MVIConfig shared].customReplacements.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Chạm vào dòng để sửa, vuốt sang trái để xóa. Bấm + ở góc trên để thêm quy tắc gọi tắt hoặc chỉnh sửa câu nói.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"RuleCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"RuleCell"];
    }
    NSArray *rules = [MVIConfig shared].customReplacements;
    NSDictionary *item = rules[indexPath.row];
    NSString *from = item[@"from"] ?: @"";
    NSString *to = item[@"to"] ?: @"";
    cell.textLabel.text = from;
    cell.detailTextLabel.text = to.length > 0 ? [NSString stringWithFormat:@"→ %@", to] : @"→ (xóa bỏ)";
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self presentEditorForIndex:indexPath.row];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        NSMutableArray *rules = [[MVIConfig shared].customReplacements mutableCopy];
        if (indexPath.row < (NSInteger)rules.count) {
            [rules removeObjectAtIndex:indexPath.row];
            [MVIConfig shared].customReplacements = rules;
            [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
        }
    }
}

@end

@implementation MVISettingsViewController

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
    self.title = @"Cài đặt VoiceVI";
    if (@available(iOS 13.0, *)) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    }
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Xong"
                                                                              style:UIBarButtonItemStyleDone
                                                                             target:self
                                                                             action:@selector(didTapDone)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)didTapDone {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return MVISettingsSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (section == MVISettingsSectionToggles) ? MVIToggleRowCount : MVIActionRowCount;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return (section == MVISettingsSectionToggles) ? @"Dấu tự động & Tùy chọn" : @"Dữ liệu & API";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != MVISettingsSectionActions) return nil;
    MVIOfflinePackManager *pack = [MVIOfflinePackManager shared];
    MVITinyASREngine *tiny = [MVITinyASREngine shared];
    BOOL appleOffVI = [pack isAppleOnDeviceSupportedForLanguage:MVILanguageVI];
    int64_t tinyBytes = [tiny installedModelsSizeBytes];
    NSString *tinyStatus = tinyBytes > 0
        ? [NSString stringWithFormat:@"Đã cài (%.1f MB)", (double)tinyBytes / (1024.0 * 1024.0)]
        : @"Chưa tải";
    NSString *packStatus = pack.isPackInstalled
        ? [NSString stringWithFormat:@"Đã tải (%lu mục)", (unsigned long)pack.entryCount]
        : @"Chưa tải";
    return [NSString stringWithFormat:@"Telegram TinyASR: %@ · Từ điển Offline: %@ · Apple On-Device (VI): %@ · Thói quen: %lu câu",
            tinyStatus,
            packStatus,
            appleOffVI ? @"Sẵn sàng" : @"Chưa có",
            (unsigned long)[[MVIHabitMemory shared] learnedPhraseCount]];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    MVIConfig *cfg = [MVIConfig shared];

    if (indexPath.section == MVISettingsSectionToggles) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ToggleCell"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"ToggleCell"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
        UISwitch *sw = [[UISwitch alloc] init];
        sw.tag = indexPath.row;
        [sw addTarget:self action:@selector(didToggleSwitch:) forControlEvents:UIControlEventValueChanged];

        switch ((MVIToggleRow)indexPath.row) {
            case MVIToggleRowTinyASR:
                cell.textLabel.text = @"Telegram TinyASR (Offline miễn phí)";
                sw.on = cfg.useTinyASR;
                break;
            case MVIToggleRowAutoHideKb:
                cell.textLabel.text = @"Tự ẩn bàn phím khi ghi âm";
                sw.on = cfg.autoHideKeyboard;
                break;
            case MVIToggleRowAutoInsert:
                cell.textLabel.text = @"Tự động chèn vào ô nhập";
                sw.on = cfg.autoInsertOnStop;
                break;
            case MVIToggleRowSmartPunct:
                cell.textLabel.text = @"Dấu tự động (, . ?)";
                sw.on = cfg.smartPausePunctuation;
                break;
            case MVIToggleRowHabitMem:
                cell.textLabel.text = @"Ghi nhớ thói quen câu từ";
                sw.on = cfg.habitMemoryEnabled;
                break;
            case MVIToggleRowOnDevice:
                cell.textLabel.text = @"Ưu tiên Apple Offline 100%";
                sw.on = cfg.preferOnDevice;
                break;
            case MVIToggleRowCloudConsent:
                cell.textLabel.text = @"Cho phép gửi âm thanh lên Cloud AI";
                sw.on = cfg.cloudConsentGranted;
                break;
            case MVIToggleRowDisableHere: {
                NSString *appName = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleDisplayName"]
                    ?: [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"]
                    ?: @"app này";
                cell.textLabel.text = [NSString stringWithFormat:@"Bỏ qua %@ (ẩn icon)", appName];
                sw.on = cfg.disableInCurrentApp;
                break;
            }
            default:
                break;
        }
        cell.accessoryView = sw;
        return cell;
    }

    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ActionCell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"ActionCell"];
    }
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.text = nil;

    MVIOfflinePackManager *pack = [MVIOfflinePackManager shared];
    MVITinyASREngine *tiny = [MVITinyASREngine shared];
    BOOL tinyInstalled = [tiny isModelInstalledForLanguage:cfg.language];
    int64_t tinyBytes = [tiny installedModelsSizeBytes];
    switch ((MVIActionRow)indexPath.row) {
        case MVIActionRowTinyASRDownload: {
            NSString *langTag = (cfg.language == MVILanguageEN) ? @"EN ~35MB" : @"VI ~38MB";
            cell.textLabel.text = [NSString stringWithFormat:@"Tải model Telegram TinyASR (%@)", langTag];
            if (tiny.isDownloading) {
                cell.detailTextLabel.text = @"Đang tải...";
            } else {
                cell.detailTextLabel.text = tinyInstalled ? @"Đã cài ✓" : @"Chưa tải";
            }
            break;
        }
        case MVIActionRowTinyASRDelete:
            cell.textLabel.text = @"Xóa model Telegram TinyASR";
            cell.detailTextLabel.text = tinyBytes > 0
                ? [NSString stringWithFormat:@"%.1f MB", (double)tinyBytes / (1024.0 * 1024.0)]
                : @"Trống";
            cell.textLabel.textColor = tinyBytes > 0 ? UIColor.systemOrangeColor : [UIColor colorWithWhite:0.45 alpha:1.0];
            cell.accessoryType = UITableViewCellAccessoryNone;
            break;
        case MVIActionRowLibrary:
            cell.textLabel.text = @"Thư viện bản ghi & Xuất file";
            cell.detailTextLabel.text = @"RAW/CLEAN · PDF/SRT";
            break;
        case MVIActionRowIgnoredApps:
            cell.textLabel.text = @"Bỏ qua ứng dụng (danh sách app)";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu app", (unsigned long)cfg.ignoredBundleIDs.count];
            break;
        case MVIActionRowCustomRules:
            cell.textLabel.text = @"Từ điển cá nhân (thêm/bớt/gọi tắt)";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu mục", (unsigned long)cfg.customReplacements.count];
            break;
        case MVIActionRowOfflinePack:
            cell.textLabel.text = pack.isPackInstalled ? @"Cập nhật gói Offline (VI/EN)" : @"Tải gói Offline (VI/EN)";
            cell.detailTextLabel.text = pack.isPackInstalled ? @"Đã tải" : @"Chưa tải";
            break;
        case MVIActionRowDeleteOffline:
            cell.textLabel.text = @"Xóa gói Offline đã tải";
            cell.detailTextLabel.text = pack.isPackInstalled ? [NSString stringWithFormat:@"%lu mục", (unsigned long)pack.entryCount] : @"Trống";
            cell.textLabel.textColor = pack.isPackInstalled ? UIColor.systemOrangeColor : [UIColor colorWithWhite:0.45 alpha:1.0];
            cell.accessoryType = UITableViewCellAccessoryNone;
            break;
        case MVIActionRowWhisperAPI:
            cell.textLabel.text = @"Cấu hình Gemini / Groq / Whisper API";
            if (cfg.sttApiKey.length > 0) {
                cell.detailTextLabel.text = cfg.sttModel.length > 0 ? cfg.sttModel : @"Đã nhập";
            } else {
                cell.detailTextLabel.text = @"Tùy chọn";
            }
            break;
        case MVIActionRowGuide:
            cell.textLabel.text = @"Hướng dẫn dấu câu & icon";
            break;
        case MVIActionRowResetDefaults:
            cell.textLabel.text = @"Khôi phục cấu hình mặc định";
            cell.detailTextLabel.text = @"Apple";
            cell.accessoryType = UITableViewCellAccessoryNone;
            break;
        case MVIActionRowClearHabits:
            cell.textLabel.text = @"Xóa lịch sử thói quen đã học";
            cell.textLabel.textColor = UIColor.systemRedColor;
            cell.accessoryType = UITableViewCellAccessoryNone;
            break;
        default:
            break;
    }
    return cell;
}

- (void)didToggleSwitch:(UISwitch *)sender {
    MVIConfig *cfg = [MVIConfig shared];
    switch ((MVIToggleRow)sender.tag) {
        case MVIToggleRowTinyASR:
            cfg.useTinyASR = sender.on;
            if (sender.on && ![[MVITinyASREngine shared] isModelInstalledForLanguage:cfg.language]) {
                [MVIComposerBridge showToast:@"Chưa có model TinyASR — bấm 'Tải model Telegram TinyASR' bên dưới"];
            }
            break;
        case MVIToggleRowAutoHideKb: cfg.autoHideKeyboard = sender.on; break;
        case MVIToggleRowAutoInsert: cfg.autoInsertOnStop = sender.on; break;
        case MVIToggleRowSmartPunct: cfg.smartPausePunctuation = sender.on; break;
        case MVIToggleRowHabitMem:   cfg.habitMemoryEnabled = sender.on; break;
        case MVIToggleRowOnDevice:     cfg.preferOnDevice = sender.on; break;
        case MVIToggleRowCloudConsent: cfg.cloudConsentGranted = sender.on; break;
        case MVIToggleRowDisableHere:
            cfg.disableInCurrentApp = sender.on;
            if (sender.on) {
                [[MVIFloatingButton shared] setOverlayHidden:YES];
                [MVIComposerBridge showToast:@"Đã bỏ qua app này — icon nổi sẽ ẩn"];
            }
            break;
        default: break;
    }
    if (self.onConfigChanged) {
        self.onConfigChanged();
    }
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != MVISettingsSectionActions) return;

    switch ((MVIActionRow)indexPath.row) {
        case MVIActionRowTinyASRDownload: {
            MVITinyASREngine *tiny = [MVITinyASREngine shared];
            if (tiny.isDownloading) {
                [MVIComposerBridge showToast:@"Đang tải model TinyASR, vui lòng chờ..."];
                break;
            }
            MVILanguage lang = [MVIConfig shared].language;
            [MVIComposerBridge showToast:@"Bắt đầu tải Telegram TinyASR (~38MB)..."];
            __weak typeof(self) weakSelf = self;
            [tiny downloadModelForLanguage:lang progress:^(float progress, NSString *status) {
                if ((int)(progress * 100) % 25 == 0 || progress >= 0.99f) {
                    [MVIComposerBridge showToast:status];
                }
            } completion:^(BOOL success, NSString *message) {
                if (success) {
                    [MVIConfig shared].useTinyASR = YES;
                    if (weakSelf.onConfigChanged) weakSelf.onConfigChanged();
                }
                [MVIComposerBridge showToast:message];
                [weakSelf.tableView reloadData];
            }];
            [self.tableView reloadData];
            break;
        }
        case MVIActionRowTinyASRDelete: {
            MVITinyASREngine *tiny = [MVITinyASREngine shared];
            if ([tiny installedModelsSizeBytes] == 0) {
                [MVIComposerBridge showToast:@"Chưa có model TinyASR nào để xóa"];
                break;
            }
            UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Xóa model TinyASR"
                                                                             message:@"Xóa toàn bộ file model Telegram TinyASR khỏi máy?"
                                                                      preferredStyle:UIAlertControllerStyleAlert];
            [confirm addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
            __weak typeof(self) weakSelf = self;
            [confirm addAction:[UIAlertAction actionWithTitle:@"Xóa" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
                [tiny removeAllModels];
                [MVIConfig shared].useTinyASR = NO;
                if (weakSelf.onConfigChanged) weakSelf.onConfigChanged();
                [weakSelf.tableView reloadData];
                [MVIComposerBridge showToast:@"Đã xóa model Telegram TinyASR"];
            }]];
            [self presentViewController:confirm animated:YES completion:nil];
            break;
        }
        case MVIActionRowLibrary: {
            MVILibraryViewController *libVC = [[MVILibraryViewController alloc] init];
            [self.navigationController pushViewController:libVC animated:YES];
            break;
        }
        case MVIActionRowIgnoredApps: {
            MVIIgnoredAppsViewController *ignoredVC = [[MVIIgnoredAppsViewController alloc] init];
            [self.navigationController pushViewController:ignoredVC animated:YES];
            break;
        }
        case MVIActionRowCustomRules: {
            MVICustomRulesViewController *rulesVC = [[MVICustomRulesViewController alloc] init];
            [self.navigationController pushViewController:rulesVC animated:YES];
            break;
        }
        case MVIActionRowOfflinePack: {
            [MVIComposerBridge showToast:@"Đang tải gói Offline..."];
            __weak typeof(self) weakSelf = self;
            [[MVIOfflinePackManager shared] downloadOfflinePackWithProgress:nil completion:^(BOOL success, NSString *message) {
                [MVIComposerBridge showToast:message];
                [weakSelf.tableView reloadData];
            }];
            break;
        }
        case MVIActionRowDeleteOffline: {
            MVIOfflinePackManager *pack = [MVIOfflinePackManager shared];
            if (!pack.isPackInstalled) {
                [MVIComposerBridge showToast:@"Chưa có gói Offline nào để xóa"];
                break;
            }
            UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Xóa gói Offline"
                                                                             message:@"Xóa toàn bộ dữ liệu gói từ điển Offline đã tải về máy?"
                                                                      preferredStyle:UIAlertControllerStyleAlert];
            [confirm addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
            __weak typeof(self) weakSelf = self;
            [confirm addAction:[UIAlertAction actionWithTitle:@"Xóa" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
                [pack removeOfflinePack];
                [weakSelf.tableView reloadData];
                [MVIComposerBridge showToast:@"Đã xóa gói Offline"];
            }]];
            [self presentViewController:confirm animated:YES completion:nil];
            break;
        }
        case MVIActionRowWhisperAPI: {
            __weak typeof(self) weakSelf = self;
            [self dismissViewControllerAnimated:YES completion:^{
                if (weakSelf.onRequestWhisperConfig) weakSelf.onRequestWhisperConfig();
            }];
            break;
        }
        case MVIActionRowGuide: {
            __weak typeof(self) weakSelf = self;
            [self dismissViewControllerAnimated:YES completion:^{
                if (weakSelf.onRequestGuide) weakSelf.onRequestGuide();
            }];
            break;
        }
        case MVIActionRowResetDefaults: {
            UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Khôi phục mặc định"
                                                                             message:@"Đưa toàn bộ công tắc, API Key và vị trí nút nổi về mặc định ban đầu?"
                                                                      preferredStyle:UIAlertControllerStyleAlert];
            [confirm addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
            __weak typeof(self) weakSelf = self;
            [confirm addAction:[UIAlertAction actionWithTitle:@"Mặc định" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
                [[MVIConfig shared] resetDefaults];
                [weakSelf.tableView reloadData];
                if (weakSelf.onConfigChanged) weakSelf.onConfigChanged();
                [MVIComposerBridge showToast:@"Đã khôi phục cấu hình mặc định"];
            }]];
            [self presentViewController:confirm animated:YES completion:nil];
            break;
        }
        case MVIActionRowClearHabits: {
            [self presentClearHabitsConfirmation];
            break;
        }
        default:
            break;
    }
}

- (void)presentClearHabitsConfirmation {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Xóa lịch sử thói quen"
                                                                   message:@"Điều khoản xác nhận:\n• Toàn bộ cụm từ & thói quen viết hoa đã học sẽ bị xóa vĩnh viễn và không thể khôi phục.\n• Chạm trực tiếp vào ô vuông bên dưới và chờ 9 giây trước khi bấm OK."
                                                            preferredStyle:UIAlertControllerStyleAlert];

    UIAlertAction *okAction = [UIAlertAction actionWithTitle:@"OK (9s)"
                                                       style:UIAlertActionStyleDestructive
                                                     handler:^(UIAlertAction *a) {
        [[MVIHabitMemory shared] clearAllHabits];
        [self.tableView reloadData];
        [MVIComposerBridge showToast:@"Đã xóa dữ liệu thói quen"];
    }];
    okAction.enabled = NO;

    __block BOOL agreed = NO;
    __block NSInteger secondsLeft = 9;
    __block NSTimer *countdownTimer = nil;

    UIViewController *boxVC = [[UIViewController alloc] init];
    boxVC.preferredContentSize = CGSizeMake(260, 44);

    UIButton *chkBox = [UIButton buttonWithType:UIButtonTypeCustom];
    chkBox.frame = CGRectMake(12, 11, 22, 22);
    chkBox.layer.cornerRadius = 5.0;
    chkBox.layer.borderWidth = 1.6;
    chkBox.layer.borderColor = UIColor.systemBlueColor.CGColor;
    chkBox.backgroundColor = UIColor.clearColor;
    chkBox.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    [chkBox setTitle:@"" forState:UIControlStateNormal];
    [chkBox setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [boxVC.view addSubview:chkBox];

    UILabel *termsLbl = [[UILabel alloc] initWithFrame:CGRectMake(42, 4, 210, 36)];
    termsLbl.text = @"Tôi đã đọc và đồng ý điều khoản";
    termsLbl.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    termsLbl.textColor = UIColor.labelColor;
    termsLbl.numberOfLines = 2;
    termsLbl.userInteractionEnabled = NO;
    [boxVC.view addSubview:termsLbl];

    [chkBox addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        agreed = !agreed;
        if (agreed) {
            chkBox.backgroundColor = UIColor.systemGreenColor;
            chkBox.layer.borderColor = UIColor.systemGreenColor.CGColor;
            [chkBox setTitle:@"✓" forState:UIControlStateNormal];
            secondsLeft = 9;
            okAction.enabled = NO;
            [okAction setValue:[NSString stringWithFormat:@"OK (%lds)", (long)secondsLeft] forKey:@"title"];
            [countdownTimer invalidate];
            countdownTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
                secondsLeft--;
                if (secondsLeft <= 0) {
                    [t invalidate];
                    countdownTimer = nil;
                    if (agreed) {
                        [okAction setValue:@"OK (Xóa)" forKey:@"title"];
                        okAction.enabled = YES;
                    }
                } else {
                    [okAction setValue:[NSString stringWithFormat:@"OK (%lds)", (long)secondsLeft] forKey:@"title"];
                }
            }];
        } else {
            [countdownTimer invalidate];
            countdownTimer = nil;
            chkBox.backgroundColor = UIColor.clearColor;
            chkBox.layer.borderColor = UIColor.systemBlueColor.CGColor;
            [chkBox setTitle:@"" forState:UIControlStateNormal];
            okAction.enabled = NO;
            [okAction setValue:@"OK (9s)" forKey:@"title"];
        }
    }] forControlEvents:UIControlEventTouchUpInside];

    [alert setValue:boxVC forKey:@"contentViewController"];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        [countdownTimer invalidate];
        countdownTimer = nil;
    }]];
    [alert addAction:okAction];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
