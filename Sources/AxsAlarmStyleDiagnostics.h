#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// 首版诊断定位：只读遍历 SpringBoard 窗口，识别闹钟/定时器全屏并把视图树、
// 控件文本、字体、按钮 target/action 落到日志；不改动原生界面、不劫持动作。
@interface AxsAlarmStyleDiagnostics : NSObject

// 遍历所有窗口；命中闹钟/定时器全屏时完整 dump。返回是否命中。
+ (BOOL)axs_alarmstyle_dumpIfAlarmOrTimerScreen;

@end

NS_ASSUME_NONNULL_END
