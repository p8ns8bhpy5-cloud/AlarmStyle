#import "AxsAlarmStyleAppearance.h"
#import "AxsAlarmStyleStopSlider.h"
#import "AxsAlarmStyleActionButton.h"
#import "AxsAlarmStyleLog.h"
#import <objc/runtime.h>
#import <string.h>

// 真机诊断定位到的按钮类名（iPhone13 / iOS17）。
// 容器不再按固定类名锚定：以“停止”按钮所在 superview 为宿主，闹钟 / 计时器通吃。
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

// 递归收集子级 label 文本（部分原生按钮用子级 UIButtonLabel 设文本，自身 title 为空）。
static void axs_alarmstyle_collectLabelText(UIView *view, NSMutableString *out) {
    if (!view) return;
    @try {
        if ([view isKindOfClass:[UILabel class]]) {
            NSString *t = [(UILabel *)view text];
            if (t.length) [out appendString:t];
        }
        for (UIView *sub in view.subviews) axs_alarmstyle_collectLabelText(sub, out);
    } @catch (__unused NSException *e) {
    }
}

static NSString *axs_alarmstyle_buttonTitle(UIButton *b) {
    NSString *t = [b titleForState:UIControlStateNormal];
    if (t.length) return t;
    NSMutableString *child = [NSMutableString string];
    axs_alarmstyle_collectLabelText(b, child);
    return child.length ? [child copy] : nil;
}

// 从按钮向上回溯，取第一个全屏视图（宽≥300、高≥600）作为挂载宿主；
// 避免停止按钮位于内层小容器时，按小容器高度贴底导致按钮组整体偏上。
static UIView *axs_alarmstyle_fullscreenAncestor(UIView *v) {
    UIView *p = v;
    UIView *fallback = v;
    while (p) {
        CGFloat w = CGRectGetWidth(p.bounds);
        CGFloat h = CGRectGetHeight(p.bounds);
        if (w >= 300.0 && h >= 600.0) return p;
        fallback = p;
        p = p.superview;
    }
    return fallback;
}

// 递归找指定文案的按钮（不限制按钮类名，兼容闹钟/计时器不同按钮实现）。
static UIButton *axs_alarmstyle_findButton(UIView *root, NSString *title, NSUInteger depth) {
    if (!root || depth > 12) return nil;
    if ([root isKindOfClass:[UIButton class]]) {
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
// 作用：原生“停止”按钮加入窗口的那一帧即时隐藏，消除轮询首帧露出原生停止键的闪烁。
static IMP g_origButtonDidMoveToWindow = NULL;
static void (*g_origButtonDidMoveToWindowFn)(id, SEL) = NULL;
static BOOL g_buttonHookInstalled = NO;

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
    [host bringSubviewToFront:button];
    return button;
}

// 自建“铃铛图标 + 标题”横排行，整体水平居中。
static UIView *axs_alarmstyle_buildTitleRow(NSString *text, CGFloat width, UIView *host) {
    UIView *wrap = [[UIView alloc] init];
    wrap.frame = CGRectMake(0.0, 0.0, width, 34.0);

    // 闹钟用铃铛表盘，计时器用计时表盘。
    NSString *symbol = [text containsString:@"计时"] ? @"timer" : @"alarm.fill";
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

    icon.frame = CGRectMake(startX, (34.0 - iconW) / 2.0, iconW, iconW);
    label.frame = CGRectMake(startX + iconW + iconGap, 0.0, labelW, 34.0);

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
        NSString *title = axs_alarmstyle_buttonTitle((UIButton *)self);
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
        // 1) 遍历所有窗口，递归定位“停止”按钮；以其 superview 作为挂载宿主。
        UIButton *stopButton = nil;
        UIView *host = nil;
        for (UIView *win in axs_alarmstyle_windows()) {
            if (win.isHidden) continue;
            stopButton = axs_alarmstyle_findButton(win, @"停止", 0);
            if (stopButton) {
                host = axs_alarmstyle_fullscreenAncestor(stopButton) ?: win;
                break;
            }
        }

        // 没有停止按钮 = 闹钟/计时器界面已关闭，复原原生按钮。
        if (!stopButton) {
            axs_alarmstyle_teardown();
            return;
        }

        // 主动作与标题跨全部窗口查找，避免停止按钮与其分属不同父视图。
        UIButton *snoozeButton = nil;
        UIButton *repeatButton = nil;
        UILabel *titleLabel = nil;
        for (UIView *win in axs_alarmstyle_windows()) {
            if (win.isHidden) continue;
            if (!snoozeButton) snoozeButton = axs_alarmstyle_findButton(win, @"稍后提醒", 0);
            if (!repeatButton) repeatButton = axs_alarmstyle_findButton(win, @"重复", 0);
            if (!titleLabel) titleLabel = axs_alarmstyle_findTitleLabel(win, 0);
        }

        // 已挂载且宿主未变：保持现有外观，不恢复原生按钮、不重建，避免抖动闪烁。
        if (gSlider) {
            if (gAlarmContainer == host) {
                if (stopButton) gStopButton = stopButton;
                if (snoozeButton) gActiveNative = snoozeButton;
                if (repeatButton) gActiveNative = repeatButton;
                if (titleLabel) gTitleNative = titleLabel;
                return;
            }
            axs_alarmstyle_teardown();
        }

        gAlarmContainer = host;
        gStopButton = stopButton;

        CGFloat hostW = CGRectGetWidth(host.bounds);
        CGFloat hostH = CGRectGetHeight(host.bounds);
        // 几何按 iOS26 真机截图口径（iPhone13 逻辑 320×693）：两侧边距 13pt，
        // 胶囊高 82pt、滑块槽高 83pt，胶囊与槽间距 20pt，槽底距 50pt。
        CGFloat sideInset = 13.0;
        CGFloat buttonW = hostW - sideInset * 2.0;
        CGFloat buttonH = 82.0;   // 橙色胶囊高
        CGFloat slotH = 83.0;      // 滑块槽高
        CGFloat gap = 20.0;
        CGFloat bottomMargin = 50.0;

        // 滑块（停止）贴底。
        CGRect sliderFrame = CGRectMake(sideInset,
                                        hostH - bottomMargin - slotH,
                                        buttonW, slotH);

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
        // 拖动滑杆时，上方胶囊与标题行（图标+闹钟/计时器）随进度线性淡出，到终点全暗不可见；回弹后恢复。
        slider.axs_alarmstyle_onDrag = ^(CGFloat progress) {
            CGFloat alpha = MAX(0.0, 1.0 - progress);
            gActiveButton.alpha = alpha;
            gTitleView.alpha = alpha;
        };
        [host addSubview:slider];
        gSlider = slider;

        // 主动作胶囊：稍后提醒（闹钟）/ 重复（计时器）互斥，统一橙色，置于滑块上方。
        // 橙色对齐并排对比图原机 RGB(254,141,29)：更饱和偏红橙，蓝分量压到很低，不用随环境漂移的 systemOrange。
        UIColor *axsOrange = [UIColor colorWithRed:0.996 green:0.553 blue:0.114 alpha:1.0];
        UIButton *activeNative = snoozeButton ?: repeatButton;
        NSString *activeTitle = snoozeButton ? @"稍后提醒" : @"重复";
        if (activeNative) {
            gActiveNative = activeNative;
            activeNative.hidden = YES;
            CGRect activeFrame = CGRectMake(sideInset,
                                            CGRectGetMinY(sliderFrame) - gap - buttonH,
                                            buttonW, buttonH);
            gActiveButton = axs_alarmstyle_buildAction(
                activeNative, activeTitle, axsOrange, activeFrame, host);
            axs_alarmstyle_log(@"[APPEAR] active btn bg=%@ alpha=%.2f frame=%@ nativeHidden=%d nativeBg=%@ nativeFrame=%@",
                gActiveButton.backgroundColor.description, gActiveButton.alpha,
                NSStringFromCGRect(gActiveButton.frame), activeNative.hidden,
                activeNative.backgroundColor.description, NSStringFromCGRect(activeNative.frame));
        }

        // 标题行（图标 + 闹钟/计时器）置于主动作胶囊上方约 8pt；隐藏原生标题标签。
        if (titleLabel) {
            gTitleNative = titleLabel;
            NSString *titleText = [titleLabel.text copy];
            titleLabel.hidden = YES;
            CGFloat titleMinY = activeNative
                ? CGRectGetMinY(gActiveButton.frame) - 8.0 - 34.0
                : CGRectGetMinY(sliderFrame) - gap - 34.0;
            gTitleView = axs_alarmstyle_buildTitleRow(titleText, buttonW, host);
            gTitleView.frame = CGRectMake(sideInset, titleMinY, buttonW, 34.0);
        }

        axs_alarmstyle_log(@"[APPEAR] attached host=%@ bounds=%@ stop=%@ active=%@(%@) title=%@",
                           NSStringFromClass([host class]),
                           NSStringFromCGRect(host.bounds),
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
