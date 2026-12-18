//
//  AxsAlarmStyleMain.xm
//  闹钟样式：闹钟 / 定时器到点全屏 iOS26 滑动样式。
//  首版为诊断定位构建：只遍历窗口 dump 闹钟/定时器全屏的真实结构、控件与
//  按钮 action，不改动原生界面、不劫持原生动作链路。
//
//  目标环境：iOS 17.0，NathanLR 半越狱 + ElleKit，仅注入 SpringBoard。
//  Logos internal generator：%hook 走 method_setImplementation 纯 runtime 替换，
//  不生成 MSHookMessageEx、不链接 CydiaSubstrate / libellekit。
//
%config(generator=internal);

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "AxsAlarmStyleConfig.h"
#import "AxsAlarmStyleLog.h"
#import "AxsAlarmStyleDiagnostics.h"

static NSTimer *axs_alarmstyle_pollTimer = nil;

static void axs_alarmstyle_pollOnce(void) {
    @try {
        if (![[AxsAlarmStyleConfig axs_alarmstyle_shared] axs_alarmstyle_isEnabled]) {
            return;
        }
        [AxsAlarmStyleDiagnostics axs_alarmstyle_dumpIfAlarmOrTimerScreen];
    } @catch (NSException *e) {
        axs_alarmstyle_log(@"[POLL] exception: %@ reason=%@", e.class, e.reason);
    }
}

static void axs_alarmstyle_installPolling(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (axs_alarmstyle_pollTimer) return;
        axs_alarmstyle_pollTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *_) {
            axs_alarmstyle_pollOnce();
        }];
        axs_alarmstyle_log(@"[BOOT] polling timer installed");
        axs_alarmstyle_pollOnce();
    });
}

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    axs_alarmstyle_log(@"[BOOT] SpringBoard didFinishLaunching");
    axs_alarmstyle_installPolling();
}

%end

%ctor {
    @autoreleasepool {
        [AxsAlarmStyleConfig axs_alarmstyle_shared];
        axs_alarmstyle_log(@"[CTOR] AlarmStyle injected (diagnostic build)");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            axs_alarmstyle_installPolling();
        });
    }
}
