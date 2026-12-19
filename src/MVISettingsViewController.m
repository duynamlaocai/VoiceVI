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
    MVIToggleRowAutoHideKb = 0,
    MVIToggleRowAutoInsert = 1,
    MVIToggleRowSmartPunct = 2,
    MVIToggleRowHabitMem   = 3,
    MVIToggleRowOnDevice   = 4,
    MVIToggleRowCount      = 5,
};

typedef NS_ENUM(NSInteger, MVIActionRow) {
    MVIActionRowOfflinePack = 0,
    MVIActionRowWhisperAPI  = 1,
    MVIActionRowGuide       = 2,
    MVIActionRowClearHabits = 3,
    MVIActionRowCount       = 4,
};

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
    return (section == MVISettingsSectionToggles) ? @"Tùy chọn hoạt động" : @"Dữ liệu & API";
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
                cell.textLabel.text = @"Tự động dấu câu (, . ?)";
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
        case MVIActionRowOfflinePack:
            cell.textLabel.text = pack.isPackInstalled ? @"Cập nhật gói Offline (VI/EN)" : @"Tải gói Offline (VI/EN)";
            cell.detailTextLabel.text = pack.isPackInstalled ? @"Đã tải" : @"Chưa tải";
            break;
        case MVIActionRowWhisperAPI:
            cell.textLabel.text = @"Cấu hình Whisper / Groq API";
            cell.detailTextLabel.text = cfg.sttApiKey.length > 0 ? @"Đã nhập" : @"Tùy chọn";
            break;
        case MVIActionRowGuide:
            cell.textLabel.text = @"Hướng dẫn dấu câu & icon";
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
        case MVIActionRowOfflinePack: {
            [MVIComposerBridge showToast:@"Đang tải gói Offline..."];
            __weak typeof(self) weakSelf = self;
            [[MVIOfflinePackManager shared] downloadOfflinePackWithProgress:nil completion:^(BOOL success, NSString *message) {
                [MVIComposerBridge showToast:message];
                [weakSelf.tableView reloadData];
            }];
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
                                                                   message:@"Điều khoản xác nhận:\n• Toàn bộ cụm từ & thói quen viết hoa đã học sẽ bị xóa vĩnh viễn và không thể khôi phục.\n• Hãy tích xác nhận bên dưới trước khi bấm OK."
                                                            preferredStyle:UIAlertControllerStyleAlert];

    UIAlertAction *okAction = [UIAlertAction actionWithTitle:@"OK (Xóa)"
                                                       style:UIAlertActionStyleDestructive
                                                     handler:^(UIAlertAction *a) {
        [[MVIHabitMemory shared] clearAllHabits];
        [self.tableView reloadData];
        [MVIComposerBridge showToast:@"Đã xóa dữ liệu thói quen"];
    }];
    okAction.enabled = NO;

    __block BOOL agreed = NO;
    UIAlertAction *checkAction = [UIAlertAction actionWithTitle:@"☐ Tôi đã đọc và đồng ý điều khoản"
                                                          style:UIAlertActionStyleDefault
                                                        handler:nil];
    // Use a custom button inside the alert's contentViewController for live checkbox toggling without closing the alert.
    UIViewController *boxVC = [[UIViewController alloc] init];
    boxVC.preferredContentSize = CGSizeMake(260, 44);
    UIButton *chk = [UIButton buttonWithType:UIButtonTypeSystem];
    chk.frame = CGRectMake(8, 4, 244, 36);
    chk.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    chk.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    chk.titleLabel.numberOfLines = 2;
    [chk setTitle:@"☐ Tôi đã đọc và đồng ý điều khoản" forState:UIControlStateNormal];
    [chk setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
    [chk addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        agreed = !agreed;
        okAction.enabled = agreed;
        [chk setTitle:(agreed ? @"☑ Tôi đã đọc và đồng ý điều khoản" : @"☐ Tôi đã đọc và đồng ý điều khoản")
             forState:UIControlStateNormal];
        [chk setTitleColor:(agreed ? UIColor.systemGreenColor : UIColor.systemBlueColor) forState:UIControlStateNormal];
    }] forControlEvents:UIControlEventTouchUpInside];
    [boxVC.view addSubview:chk];
    [alert setValue:boxVC forKey:@"contentViewController"];
    (void)checkAction;

    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:okAction];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
