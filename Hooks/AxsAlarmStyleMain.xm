//  AxsAlarmStyleMain.xm
//  闹钟样式：闹钟 / 定时器到点全屏，仅重做“稍后提醒”点击胶囊与“滑动以停止”滑块；
//  背景、时间、标题保持原生不变。轮询幂等挂载外观，动作复用原生链路，不重写转发。
//
//  目标环境：iOS 17.0，NathanLR 半越狱 + ElleKit，仅注入 SpringBoard。
//  Logos internal generator：%hook 走 method_setImplementation 纯 runtime 替换，
//  不生成 MSHookMessageEx、不链接 CydiaSubstrate / libellekit。
//
%config(generator=internal);

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <time.h>
#import "AxsAlarmStyleConfig.h"
#import "AxsAlarmStyleAppearance.h"

// C 级早期标记：dylib 一旦被注入并执行 ctor 就落盘；该文件存在即说明已被加载。
static void axs_alarmstyle_touchCtorMarker(void) {
    FILE *m = fopen("/var/mobile/Library/AlarmStyle.ctor", "w");
    if (m) {
        fprintf(m, "%ld\n", (long)time(NULL));
        fclose(m);
    }
}

static NSTimer *axs_alarmstyle_pollTimer = nil;

static void axs_alarmstyle_pollOnce(void) {
    @try {
        if (![[AxsAlarmStyleConfig axs_alarmstyle_shared] axs_alarmstyle_isEnabled]) {
            return;
        }
        [AxsAlarmStyleAppearance axs_alarmstyle_refresh];
    } @catch (__unused NSException *e) {
    }
}

static void axs_alarmstyle_installPolling(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (axs_alarmstyle_pollTimer) return;
        [AxsAlarmStyleAppearance axs_alarmstyle_installButtonHooks];
        axs_alarmstyle_pollTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *_) {
            axs_alarmstyle_pollOnce();
        }];
        axs_alarmstyle_pollOnce();
    });
}

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    axs_alarmstyle_installPolling();
}

%end

%ctor {
    @autoreleasepool {
        axs_alarmstyle_touchCtorMarker();
        [AxsAlarmStyleConfig axs_alarmstyle_shared];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            axs_alarmstyle_installPolling();
        });
    }
}
