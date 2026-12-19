#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVISettingsViewController : UITableViewController

@property (nonatomic, copy, nullable) void (^onConfigChanged)(void);
@property (nonatomic, copy, nullable) void (^onRequestWhisperConfig)(void);
@property (nonatomic, copy, nullable) void (^onRequestGuide)(void);

@end

NS_ASSUME_NONNULL_END
