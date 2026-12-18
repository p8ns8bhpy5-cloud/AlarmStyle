#import "AxsAlarmStyleConfig.h"
#import "AxsAlarmStylePreferences.h"

@interface AxsAlarmStyleConfig ()
@property (atomic, copy) NSDictionary *snapshot;
@property (nonatomic, strong) dispatch_queue_t reloadQueue;
@end

static void axs_alarmstyle_preferencesDidChange(CFNotificationCenterRef center, void *observer,
                                          CFStringRef name, const void *object, CFDictionaryRef info) {
    AxsAlarmStyleConfig *config = (__bridge AxsAlarmStyleConfig *)observer;
    dispatch_async(config.reloadQueue, ^{
        [config axs_alarmstyle_reload];
    });
}

@implementation AxsAlarmStyleConfig

+ (instancetype)axs_alarmstyle_shared {
    static AxsAlarmStyleConfig *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _reloadQueue = dispatch_queue_create("com.axs.alarmstyle.preferences", DISPATCH_QUEUE_SERIAL);
        [self axs_alarmstyle_reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self, axs_alarmstyle_preferencesDidChange,
            (__bridge CFStringRef)AxsAlarmStylePreferencesChanged, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        // Close the window between the first read and observer registration.
        dispatch_async(_reloadQueue, ^{ [self axs_alarmstyle_reload]; });
    }
    return self;
}

- (void)axs_alarmstyle_reload {
    self.snapshot = axs_alarmstyle_readPreferences();
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:AxsAlarmStylePreferencesChanged object:self];
    });
}

- (id)axs_alarmstyle_valueForKey:(NSString *)key defaultValue:(id)defaultValue {
    return self.snapshot[key] ?: defaultValue;
}

- (BOOL)axs_alarmstyle_isEnabled {
    id value = [self axs_alarmstyle_valueForKey:@"enabled" defaultValue:@(YES)];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : YES;
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            (__bridge const void *)self);
}

@end
