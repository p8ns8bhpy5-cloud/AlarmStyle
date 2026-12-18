#pragma once

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

NS_ASSUME_NONNULL_BEGIN

// 始终落盘到 /var/mobile/Library/AlarmStyle.log。
void axs_alarmstyle_log(NSString * _Nullable format, ...) NS_FORMAT_FUNCTION(1, 2);

NS_ASSUME_NONNULL_END

#ifdef __cplusplus
}
#endif
