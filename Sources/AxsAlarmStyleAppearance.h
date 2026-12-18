#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 检测闹钟 / 定时器全屏通知容器，把原生普通“停止”按钮替换为自建“滑动以停止”滑块；
/// 稍后提醒保持原生按钮与原生动作不变。轮询挂载 + 按钮出现拦截即时隐藏。
@interface AxsAlarmStyleAppearance : NSObject

/// 轮询入口：幂等挂载 / 清理。
+ (void)axs_alarmstyle_refresh;

/// 安装按钮出现拦截 hook（didMoveToWindow），即时隐藏容器内的原生停止按钮，消除首帧闪烁。
+ (void)axs_alarmstyle_installButtonHooks;

@end

NS_ASSUME_NONNULL_END
