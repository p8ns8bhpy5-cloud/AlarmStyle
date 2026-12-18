#import "AxsAlarmStyleAppearance.h"
#import "AxsAlarmStyleStopSlider.h"
#import "AxsAlarmStyleActionButton.h"
#import "AxsAlarmStyleLog.h"
#import <objc/runtime.h>
#import <string.h>

// 真机诊断定位到的容器类名（iPhone13 / iOS17）。
static NSString *const kAXSContainerClassName = @"CSFullscreenNotificationView";
static NSString *const kAXSButtonClassName = @"CSModalButton";

static UIView *gAlarmContainer = nil;
static UIButton *gStopButton = nil;
static AxsAlarmStyleStopSlider *gSlider = nil;

// 主动作原生按钮（稍后提醒=闹钟 / 重复=计时器，二者互斥）与自建橙色胶囊。
static UIButton *gActiveNative = nil;
static AxsAlarmStyleActionButton *gActiveButton = nil;

// 原生标题标签（闹钟 / 计时器）与自建“图标 + 标题”行。
static UILabel *gTitleNative = nil;
static UIView *gTitleView = nil;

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

// 递归找标题标签（闹钟 / 计时器）。
static UILabel *axs_alarmstyle_findTitleLabel(UIView *root, NSUInteger depth) {
    if (!root || depth > 12) return nil;
    if ([root isKindOfClass:[UILabel class]]) {
        NSString *t = [(UILabel *)root text];
        if ([t isEqualToString:@"闹钟"] || [t isEqualToString:@"计时器"]) {
            return (UILabel *)root;
        }
    }
    for (UIView *sub in root.subviews) {
        UILabel *hit = axs_alarmstyle_findTitleLabel(sub, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

// ---------- 清理 ----------
static void axs_alarmstyle_teardown(void) {
    @try {
        [gSlider removeFromSuperview];
        [gActiveButton removeFromSuperview];
        [gTitleView removeFromSuperview];
    } @catch (__unused NSException *e) {
    }
    gSlider = nil;
    gActiveButton = nil;
    gTitleView = nil;
    @try {
        if (gStopButton) gStopButton.hidden = NO;
        if (gActiveNative) gActiveNative.hidden = NO;
        if (gTitleNative) gTitleNative.hidden = NO;
    } @catch (__unused NSException *e) {
    }
    gStopButton = nil;
    gActiveNative = nil;
    gTitleNative = nil;
    gAlarmContainer = nil;
}

// ---------- 按钮出现拦截 hook ----------
// 目标：CSModalButton 的 didMoveToWindow（UIView 继承的无参方法）。
// 作用：只在容器内原生“停止”按钮加入窗口的那一帧隐藏，消除轮询首帧露出原生停止键的闪烁。
// 稍后提醒 / 重复不在此拦截：若本轮未被识别挂载，保持原生可见，避免“按钮凭空消失”。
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

// 用原生动作按钮代理自建 iOS26 胶囊；原生按钮隐藏，动作仍走原生 sendActions 链路。
static AxsAlarmStyleActionButton *axs_alarmstyle_buildAction(UIButton *native,
                                                              NSString *title,
                                                              UIColor *color,
                                                              CGRect frame,
                                                              UIView *host) {
    AxsAlarmStyleActionButton *button = [AxsAlarmStyleActionButton
        axs_alarmstyle_buttonWithTitle:title color:color];
    button.frame = frame;
    __weak UIButton *weakNative = native;
    button.axs_alarmstyle_onTap = ^{
        @try {
            [weakNative sendActionsForControlEvents:UIControlEventTouchUpInside];
        } @catch (NSException *e) {
            axs_alarmstyle_log(@"[APPEAR] action trigger exception: %@ reason=%@", e.class, e.reason);
        }
    };
    [host addSubview:button];
    return button;
}

// 自建“铃铛/表盘图标 + 标题”横排行，整体水平居中。
static UIView *axs_alarmstyle_buildTitleRow(NSString *text, CGFloat width, UIView *host) {
    UIView *wrap = [[UIView alloc] init];
    wrap.frame = CGRectMake(0.0, 0.0, width, 36.0);

    NSString *symbol = [text containsString:@"计时"] ? @"timer" : @"alarm";
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:22.0
                                                        weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc]
        initWithImage:[UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.tintColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    icon.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightSemibold];
    label.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    [label sizeToFit];

    const CGFloat iconW = 24.0;
    const CGFloat iconGap = 6.0;
    CGFloat labelW = label.frame.size.width;
    CGFloat totalW = iconW + iconGap + labelW;
    CGFloat startX = (width - totalW) / 2.0;

    icon.frame = CGRectMake(startX, (36.0 - iconW) / 2.0, iconW, iconW);
    label.frame = CGRectMake(startX + iconW + iconGap, 0.0, labelW, 36.0);

    [wrap addSubview:icon];
    [wrap addSubview:label];
    [host addSubview:wrap];
    return wrap;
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
        UIButton *snoozeButton = axs_alarmstyle_findButton(container, @"稍后提醒", 0);
        UIButton *repeatButton = axs_alarmstyle_findButton(container, @"重复", 0);
        UILabel *titleLabel = axs_alarmstyle_findTitleLabel(container, 0);

        // 已挂载且仍是同一个容器：保持现有外观，不恢复原生按钮、不重建，避免抖动闪烁。
        if (gSlider) {
            if (gAlarmContainer == container) {
                if (stopButton) gStopButton = stopButton;
                if (snoozeButton) gActiveNative = snoozeButton;
                if (repeatButton) gActiveNative = repeatButton;
                if (titleLabel) gTitleNative = titleLabel;
                return;
            }
            axs_alarmstyle_teardown();
        }

        // 停止按钮是挂载主锚点，还没就位则等待下一轮，不动任何原生按钮可见性。
        if (!stopButton) {
            return;
        }

        gAlarmContainer = container;
        gStopButton = stopButton;

        UIView *host = stopButton.superview ?: container;
        CGFloat hostW = CGRectGetWidth(host.bounds);
        CGFloat hostH = CGRectGetHeight(host.bounds);
        CGFloat sideInset = 20.0;
        CGFloat buttonW = hostW - sideInset * 2.0;
        CGFloat buttonH = 72.0;
        CGFloat gap = 14.0;
        CGFloat bottomMargin = 24.0;

        // 滑块（停止）贴底。
        CGRect sliderFrame = CGRectMake(sideInset,
                                        hostH - bottomMargin - buttonH,
                                        buttonW, buttonH);

        stopButton.hidden = YES;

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

        // 主动作胶囊：稍后提醒（闹钟）/ 重复（计时器）互斥，统一橙色，置于滑块上方。
        UIButton *activeNative = snoozeButton ?: repeatButton;
        NSString *activeTitle = snoozeButton ? @"稍后提醒" : @"重复";
        if (activeNative) {
            gActiveNative = activeNative;
            activeNative.hidden = YES;
            CGRect activeFrame = CGRectMake(sideInset,
                                            CGRectGetMinY(sliderFrame) - gap - buttonH,
                                            buttonW, buttonH);
            gActiveButton = axs_alarmstyle_buildAction(
                activeNative, activeTitle, [UIColor systemOrangeColor], activeFrame, host);
        }

        // 标题行（图标 + 闹钟/计时器）置于主动作胶囊上方约 8pt；隐藏原生标题标签。
        if (titleLabel) {
            gTitleNative = titleLabel;
            NSString *titleText = [titleLabel.text copy];
            titleLabel.hidden = YES;
            CGFloat titleMinY = activeNative
                ? CGRectGetMinY(gActiveButton.frame) - 8.0 - 36.0
                : CGRectGetMinY(sliderFrame) - gap - 36.0;
            gTitleView = axs_alarmstyle_buildTitleRow(titleText, buttonW, host);
            gTitleView.frame = CGRectMake(sideInset, titleMinY, buttonW, 36.0);
        }

        axs_alarmstyle_log(@"[APPEAR] attached container=%@ stop=%@ active=%@(%@) title=%@",
                           NSStringFromClass([container class]),
                           stopButton ? NSStringFromClass([stopButton class]) : @"-",
                           activeNative ? @"yes" : @"no",
                           activeTitle,
                           titleLabel ? @"yes" : @"no");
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
