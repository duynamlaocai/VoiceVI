#import "MVISettingsViewController.h"
#import "MVIConfig.h"
#import "MVIComposerBridge.h"
#import "MVISpeechEngine.h"
#import "MVIOfflinePackManager.h"
#import "MVIHabitMemory.h"

typedef NS_ENUM(NSInteger, MVISettingsSection) {
    MVISettingsSectionToggles = 0,
    MVISettingsSectionActions = 1,
    MVISettingsSectionCount   = 2,
};

typedef NS_ENUM(NSInteger, MVIToggleRow) {
    MVIToggleRowSmartPunct = 0,
    MVIToggleRowAutoHideKb = 1,
    MVIToggleRowAutoInsert = 2,
    MVIToggleRowHabitMem   = 3,
    MVIToggleRowOnDevice   = 4,
    MVIToggleRowCount      = 5,
};

typedef NS_ENUM(NSInteger, MVIActionRow) {
    MVIActionRowCustomRules   = 0,
    MVIActionRowOfflinePack   = 1,
    MVIActionRowDeleteOffline = 2,
    MVIActionRowWhisperAPI    = 3,
    MVIActionRowGuide         = 4,
    MVIActionRowResetDefaults = 5,
    MVIActionRowClearHabits   = 6,
    MVIActionRowCount         = 7,
};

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
    BOOL appleOffVI = [pack isAppleOnDeviceSupportedForLanguage:MVILanguageVI];
    NSString *packStatus = pack.isPackInstalled
        ? [NSString stringWithFormat:@"Đã tải (%lu mục)", (unsigned long)pack.entryCount]
        : @"Chưa tải";
    return [NSString stringWithFormat:@"Gói từ điển Offline: %@ · Apple On-Device (VI): %@ · Thói quen: %lu câu",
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
    switch ((MVIActionRow)indexPath.row) {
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
        case MVIToggleRowAutoHideKb: cfg.autoHideKeyboard = sender.on; break;
        case MVIToggleRowAutoInsert: cfg.autoInsertOnStop = sender.on; break;
        case MVIToggleRowSmartPunct: cfg.smartPausePunctuation = sender.on; break;
        case MVIToggleRowHabitMem:   cfg.habitMemoryEnabled = sender.on; break;
        case MVIToggleRowOnDevice:   cfg.preferOnDevice = sender.on; break;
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
