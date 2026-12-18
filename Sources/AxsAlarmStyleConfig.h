#pragma once

#import <Foundation/Foundation.h>

@interface AxsAlarmStyleConfig : NSObject
+ (instancetype)axs_alarmstyle_shared;
- (BOOL)axs_alarmstyle_isEnabled;
- (void)axs_alarmstyle_reload;
@end
