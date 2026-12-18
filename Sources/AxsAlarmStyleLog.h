#pragma once

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

NS_ASSUME_NONNULL_BEGIN

// 诊断阶段始终落盘；路径见 axs_alarmstyle_logPath()。
void axs_alarmstyle_log(NSString * _Nullable format, ...) NS_FORMAT_FUNCTION(1, 2);
NSString *axs_alarmstyle_logPath(void);

NS_ASSUME_NONNULL_END

#ifdef __cplusplus
}
#endif
