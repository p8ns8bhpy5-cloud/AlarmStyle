#import "AxsAlarmStyleAppearance.h"
#import "AxsAlarmStyleStopSlider.h"
#import "AxsAlarmStyleLog.h"
#import <objc/runtime.h>
#import <string.h>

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

// ---------- 按钮出现拦截 hook ----------
// 目标：CSModalButton 的 didMoveToWindow（UIView 继承的无参方法）。
// 作用：容器内的原生“停止”按钮加入窗口的那一帧就隐藏，消除轮询首帧露出原生按键的闪烁。
static IMP g_origButtonDidMoveToWindow = NULL;
static void (*g_origButtonDidMoveToWindowFn)(id, SEL) = NULL;
static BOOL g_buttonHookInstalled = NO;

static BOOL axs_alarmstyle_descendantOfAlarmContainer(UIView *view) {
    UIView *p = view.superview;
    while (p) {
        if (axs_alarmstyle_isContainer(p)) return YES;
        p = p.superview;
    }
    return NO;
}

static void axs_alarmstyle_buttonDidMoveToWindow(id self, SEL _cmd) {
    // 先无条件放行原实现，保证系统行为不受影响。
    if (g_origButtonDidMoveToWindowFn) {
        g_origButtonDidMoveToWindowFn(self, _cmd);
    }
    @try {
        if (!self) return;
        if (![NSStringFromClass([self class]) isEqualToString:kAXSButtonClassName]) return;
        if (!axs_alarmstyle_descendantOfAlarmContainer((UIView *)self)) return;
        NSString *title = [(UIButton *)self titleForState:UIControlStateNormal];
        if ([title isEqualToString:@"停止"]) {
            ((UIView *)self).hidden = YES;
        }
    } @catch (NSException *e) {
        axs_alarmstyle_log(@"[APPEAR] button hook exception: %@ reason=%@", e.class, e.reason);
    }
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

        // 容器彻底消失（闹钟/计时器关闭）才复原原生按钮。
        if (!container) {
            axs_alarmstyle_teardown();
            return;
        }

        UIButton *stopButton = axs_alarmstyle_findButton(container, @"停止", 0);

        // 已挂载且仍是同一个容器：保持滑块，不恢复原生按钮、不重建，
        // 避免某轮视图树遍历没取到按钮就把原生按键放出来造成闪烁。
        if (gSlider) {
            if (gAlarmContainer == container) {
                if (stopButton) gStopButton = stopButton;
                return;
            }
            // 容器换了：先清理旧挂载再重新挂。
            axs_alarmstyle_teardown();
        }

        // 容器在、停止按钮还没就位：等待下一轮，不改动任何原生按钮可见性。
        if (!stopButton) {
            return;
        }

        gAlarmContainer = container;
        gStopButton = stopButton;

        // 同一轮先隐藏原生普通停止按钮，再加自建滑块，避免中间帧露出原生按键。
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

+ (void)axs_alarmstyle_installButtonHooks {
    if (g_buttonHookInstalled) return;
    @try {
        Class cls = NSClassFromString(kAXSButtonClassName);
        SEL sel = NSSelectorFromString(@"didMoveToWindow");
        Method m = cls ? class_getInstanceMethod(cls, sel) : NULL;
        if (!m) {
            axs_alarmstyle_log(@"[APPEAR] button hook: method not found");
            return;
        }
        unsigned argc = method_getNumberOfArguments(m);
        const char *enc = method_getTypeEncoding(m) ?: "";
        if (argc != 2 || strncmp(enc, "v@:", 3) != 0) {
            axs_alarmstyle_log(@"[APPEAR] button hook: signature skip argc=%u enc=%s", argc, enc);
            return;
        }
        g_origButtonDidMoveToWindow = method_getImplementation(m);
        g_origButtonDidMoveToWindowFn = (void (*)(id, SEL))g_origButtonDidMoveToWindow;
        method_setImplementation(m, (IMP)axs_alarmstyle_buttonDidMoveToWindow);
        g_buttonHookInstalled = YES;
        axs_alarmstyle_log(@"[APPEAR] button didMoveToWindow hook installed");
    } @catch (NSException *e) {
        axs_alarmstyle_log(@"[APPEAR] button hook install exception: %@ reason=%@", e.class, e.reason);
    }
}

@end
