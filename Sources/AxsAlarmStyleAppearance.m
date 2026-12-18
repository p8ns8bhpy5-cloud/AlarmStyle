#import "AxsAlarmStyleAppearance.h"
#import "AxsAlarmStyleStopSlider.h"
#import "AxsAlarmStyleLog.h"

// 真机诊断定位到的容器类名（iPhone13 / iOS17）。
static NSString *const kAXSContainerClassName = @"CSFullscreenNotificationView";
static NSString *const kAXSButtonClassName = @"CSModalButton";

static UIView *gAlarmContainer = nil;
static UIButton *gStopButton = nil;
static AxsAlarmStyleStopSlider *gSlider = nil;

// ---------- 窗口收集 ----------
static NSMutableArray<UIView *> *axs_alarmstyle_windows(void) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        for (UIScene *sc in app.connectedScenes) {
            if ([sc respondsToSelector:@selector(windows)]) {
                for (UIWindow *w in [(id)sc windows]) {
                    if (w) [out addObject:w];
                }
            }
        }
    } @catch (__unused NSException *e) {
    }
    return out;
}

static BOOL axs_alarmstyle_isContainer(UIView *v) {
    return [NSStringFromClass([v class]) isEqualToString:kAXSContainerClassName];
}

// 递归找第一个容器；限深避免异常遍历。
static UIView *axs_alarmstyle_findContainer(UIView *root, NSUInteger depth) {
    if (!root || depth > 12) return nil;
    if (axs_alarmstyle_isContainer(root)) return root;
    for (UIView *sub in root.subviews) {
        UIView *hit = axs_alarmstyle_findContainer(sub, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

static NSString *axs_alarmstyle_buttonTitle(UIButton *b) {
    return [b titleForState:UIControlStateNormal];
}

// 递归找指定文案的按钮。
static UIButton *axs_alarmstyle_findButton(UIView *root, NSString *title, NSUInteger depth) {
    if (!root || depth > 12) return nil;
    if ([root isKindOfClass:[UIButton class]] &&
        [NSStringFromClass([root class]) isEqualToString:kAXSButtonClassName]) {
        if ([axs_alarmstyle_buttonTitle((UIButton *)root) isEqualToString:title]) {
            return (UIButton *)root;
        }
    }
    for (UIView *sub in root.subviews) {
        UIButton *hit = axs_alarmstyle_findButton(sub, title, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

// ---------- 清理 ----------
static void axs_alarmstyle_teardown(void) {
    @try {
        [gSlider removeFromSuperview];
    } @catch (__unused NSException *e) {
    }
    gSlider = nil;
    @try {
        if (gStopButton) gStopButton.hidden = NO;
    } @catch (__unused NSException *e) {
    }
    gStopButton = nil;
    gAlarmContainer = nil;
}

@implementation AxsAlarmStyleAppearance

+ (void)axs_alarmstyle_refresh {
    @try {
        UIView *container = nil;
        for (UIView *win in axs_alarmstyle_windows()) {
            if (win.isHidden) continue;
            container = axs_alarmstyle_findContainer(win, 0);
            if (container) break;
        }

        if (!container) {
            axs_alarmstyle_teardown();
            return;
        }

        UIButton *stopButton = axs_alarmstyle_findButton(container, @"停止", 0);

        // 容器消失或停止按钮还没就位：先清理，等待下一轮。
        if (!stopButton) {
            axs_alarmstyle_teardown();
            return;
        }

        // 同一容器同一按钮：幂等，不重复挂载。
        if (gSlider && gAlarmContainer == container && gStopButton == stopButton) {
            return;
        }

        // 换了新容器 / 新按钮：先清理旧挂载。
        axs_alarmstyle_teardown();

        gAlarmContainer = container;
        gStopButton = stopButton;

        // 隐藏原生普通停止按钮，用自建滑块替换其位置。
        stopButton.hidden = YES;

        UIView *host = stopButton.superview ?: container;
        CGRect hostBounds = host.bounds;
        CGFloat sideInset = 18.0;
        CGFloat slotHeight = 64.0;
        CGFloat centerY = CGRectGetMidY(stopButton.frame);
        CGRect sliderFrame = CGRectMake(sideInset,
                                        centerY - slotHeight / 2.0,
                                        CGRectGetWidth(hostBounds) - sideInset * 2.0,
                                        slotHeight);

        AxsAlarmStyleStopSlider *slider = [[AxsAlarmStyleStopSlider alloc] initWithFrame:sliderFrame];
        __weak UIButton *weakStop = stopButton;
        slider.axs_alarmstyle_onStop = ^{
            @try {
                // 复用原生停止按钮的原生点击链路，不重写动作转发。
                [weakStop sendActionsForControlEvents:UIControlEventTouchUpInside];
            } @catch (NSException *e) {
                axs_alarmstyle_log(@"[APPEAR] stop trigger exception: %@ reason=%@", e.class, e.reason);
            }
        };
        [host addSubview:slider];
        gSlider = slider;

        axs_alarmstyle_log(@"[APPEAR] slider attached on container=%@ stop=%@",
                           NSStringFromClass([container class]),
                           NSStringFromClass([stopButton class]));
    } @catch (NSException *e) {
        axs_alarmstyle_log(@"[APPEAR] refresh exception: %@ reason=%@", e.class, e.reason);
    }
}

@end
