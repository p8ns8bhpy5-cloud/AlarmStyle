#pragma once

#import <Foundation/Foundation.h>
#import "AxsAlarmStylePaths.h"

static NSString * const AxsAlarmStylePreferencesDomain = @"com.axs.alarmstyle";
static NSString * const AxsAlarmStylePreferencesChanged = @"com.axs.alarmstyle.preferences-changed";

static inline NSDictionary *axs_alarmstyle_readPreferences(void) {
    NSString *path = axs_alarmstyle_preferencesPath();
    NSDictionary *values = path.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:path] : nil;
    if ([values isKindOfClass:[NSDictionary class]]) {
        return values;
    }
    // Compatibility fallback, not a second writable file location.
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:AxsAlarmStylePreferencesDomain];
    [defaults synchronize];
    return [defaults persistentDomainForName:AxsAlarmStylePreferencesDomain] ?: @{};
}
