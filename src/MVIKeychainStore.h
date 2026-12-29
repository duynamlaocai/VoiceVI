#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MVIKeychainStore : NSObject

+ (void)setString:(NSString *)value forKey:(NSString *)key;
+ (nullable NSString *)stringForKey:(NSString *)key;
+ (void)deleteKey:(NSString *)key;

@end

NS_ASSUME_NONNULL_END
