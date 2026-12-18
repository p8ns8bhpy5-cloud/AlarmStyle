#pragma once

#import <Foundation/Foundation.h>

@interface AxsAlarmStyleConfig : NSObject
+ (instancetype)axs_alarmstyle_shared;
- (BOOL)axs_alarmstyle_isEnabled;
- (id)axs_alarmstyle_valueForKey:(NSString *)key defaultValue:(id)defaultValue;
- (void)axs_alarmstyle_reload;
@end
