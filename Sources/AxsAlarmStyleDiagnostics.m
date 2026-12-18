#import "AxsAlarmStyleDiagnostics.h"
#import "AxsAlarmStyleLog.h"

// 候选类名关键词（来自参考包逆向线索，真机以 dump 为准）。
static NSArray<NSString *> *axs_alarmstyle_classKeywords(void) {
    return @[@"Alarm", @"Timer", @"Fullscreen", @"ModalButton",
             @"ScheduledAlarm", @"CSFullscreen", @"CoverSheet"];
}

// 界面文本关键词（闹钟/定时器动作与标题）。
static NSArray<NSString *> *axs_alarmstyle_textKeywords(void) {
    return @[@"停止", @"稍后提醒", @"重复", @"闹钟", @"计时", @"滑动",
             @"Snooze", @"Stop", @"Repeat", @"Alarm", @"Timer"];
}

static NSArray<UIWindow *> *axs_alarmstyle_windows(void) {
    NSMutableArray<UIWindow *> *out = [NSMutableArray array];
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

static NSString *axs_alarmstyle_textOf(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) return [(UILabel *)v text];
    if ([v isKindOfClass:[UIButton class]]) {
        NSString *t = [(UIButton *)v titleForState:UIControlStateNormal];
        if (t.length) return t;
        // 部分原生按钮用子级 UIButtonLabel 设置文本，自身 title 为空，需递归取子级。
        NSMutableString *child = [NSMutableString string];
        axs_alarmstyle_collectLabelText(v, child);
        return child.length ? [child copy] : nil;
    }
    return nil;
}

static BOOL axs_alarmstyle_classMatches(NSString *cls) {
    if (cls.length == 0) return NO;
    for (NSString *k in axs_alarmstyle_classKeywords()) {
        if ([cls containsString:k]) return YES;
    }
    return NO;
}

static BOOL axs_alarmstyle_textMatches(NSString *text) {
    if (text.length == 0) return NO;
    for (NSString *k in axs_alarmstyle_textKeywords()) {
        if ([text containsString:k]) return YES;
    }
    return NO;
}

static UIViewController *axs_alarmstyle_controllerOf(UIView *v) {
    UIResponder *r = v;
    while (r) {
        if ([r isKindOfClass:[UIViewController class]]) return (UIViewController *)r;
        r = [r nextResponder];
    }
    return nil;
}

static void axs_alarmstyle_collectHits(UIView *view, NSMutableArray<UIView *> *hits) {
    if (!view) return;
    @try {
        NSString *cls = NSStringFromClass([view class]);
        NSString *text = axs_alarmstyle_textOf(view);
        if (axs_alarmstyle_classMatches(cls) || axs_alarmstyle_textMatches(text)) [hits addObject:view];
        for (UIView *sub in view.subviews) axs_alarmstyle_collectHits(sub, hits);
    } @catch (__unused NSException *e) {
    }
}

static NSString *axs_alarmstyle_describeButton(UIButton *b) {
    NSMutableString *s = [NSMutableString string];
    @try {
        UIControlEvents types[] = {UIControlEventTouchUpInside,
                                  UIControlEventTouchDown,
                                  UIControlEventTouchUpOutside};
        for (id target in b.allTargets) {
            NSString *tgt = NSStringFromClass([target class]);
            NSMutableArray<NSString *> *acts = [NSMutableArray array];
            for (int i = 0; i < 3; i++) {
                NSArray *a = [b actionsForTarget:target forControlEvent:types[i]];
                if (a.count) [acts addObjectsFromArray:a];
            }
            [s appendFormat:@" target=%@ events=0x%lx actions=%@",
             tgt, (unsigned long)b.allControlEvents, acts];
        }
    } @catch (__unused NSException *e) {
    }
    return s;
}

static void axs_alarmstyle_describe(UIView *v, NSUInteger depth, NSMutableString *out) {
    if (!v || depth > 12) return;
    @try {
        NSString *indent = [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0];
        NSString *cls = NSStringFromClass([v class]);
        NSString *text = axs_alarmstyle_textOf(v);
        UIFont *font = nil;
        if ([v isKindOfClass:[UILabel class]]) font = [(UILabel *)v font];
        if ([v isKindOfClass:[UIButton class]]) font = [(UIButton *)v titleLabel].font;
        [out appendFormat:@"\n%@- %@ frame=%@ hidden=%d alpha=%.2f sub=%lu",
         indent, cls, NSStringFromCGRect(v.frame), v.hidden, v.alpha,
         (unsigned long)v.subviews.count];
        if (text.length) [out appendFormat:@" text=\"%@\"", text];
        if (font) [out appendFormat:@" font=%@", font.description];
        if (v.backgroundColor) [out appendFormat:@" bg=%@", v.backgroundColor.description];
        if ([v isKindOfClass:[UIButton class]]) {
            [out appendFormat:@"%@", axs_alarmstyle_describeButton((UIButton *)v)];
        }
        for (UIView *sub in v.subviews) axs_alarmstyle_describe(sub, depth + 1, out);
    } @catch (__unused NSException *e) {
    }
}

// 结构签名 + 节流，避免同一界面每帧重复 dump。
static NSString *gLastSignature = nil;
static NSTimeInterval gLastDumpTime = 0;

static NSString *axs_alarmstyle_signature(NSArray<UIView *> *hits) {
    NSMutableString *s = [NSMutableString string];
    for (UIView *v in hits) {
        [s appendFormat:@"%@|%@|%@;", NSStringFromClass([v class]),
         axs_alarmstyle_textOf(v), NSStringFromCGRect(v.frame)];
    }
    return s;
}

@implementation AxsAlarmStyleDiagnostics

+ (BOOL)axs_alarmstyle_dumpIfAlarmOrTimerScreen {
    BOOL hit = NO;
    @try {
        NSArray<UIWindow *> *windows = axs_alarmstyle_windows();
        NSMutableString *overview = [NSMutableString string];
        [overview appendFormat:@"[OVERVIEW] windows=%lu", (unsigned long)windows.count];

        NSMutableArray<UIView *> *allHits = [NSMutableArray array];
        for (UIWindow *win in windows) {
            if (win.isHidden) continue;
            UIViewController *vc = axs_alarmstyle_controllerOf(win);
            [overview appendFormat:@" win=%@ frame=%@ vc=%@",
             NSStringFromClass([win class]), NSStringFromCGRect(win.frame),
             vc ? NSStringFromClass([vc class]) : @"-"];
            NSMutableArray<UIView *> *hits = [NSMutableArray array];
            axs_alarmstyle_collectHits(win, hits);
            if (hits.count) {
                [allHits addObjectsFromArray:hits];
                hit = YES;
            }
        }

        // 概览节流：结构签名变化才落盘。
        NSString *sig = axs_alarmstyle_signature(allHits);
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (![sig isEqualToString:gLastSignature] || (now - gLastDumpTime) > 10) {
            axs_alarmstyle_log(@"%@", overview);
        }

        if (!hit) return NO;

        // 强命中：类名匹配，或出现任一动作/标题文本（停止/稍后提醒/重复/滑动以停止/闹钟/计时器）。
        BOOL strong = NO;
        for (UIView *v in allHits) {
            NSString *cls = NSStringFromClass([v class]);
            if (axs_alarmstyle_classMatches(cls)) strong = YES;
            NSString *text = axs_alarmstyle_textOf(v);
            if (text.length) strong = YES;
        }
        if (!strong) return NO;

        if ([sig isEqualToString:gLastSignature] && (now - gLastDumpTime) < 3) {
            return YES;
        }
        gLastSignature = [sig copy];
        gLastDumpTime = now;

        NSMutableString *tree = [NSMutableString string];
        [tree appendFormat:@"\n[ALARM-DUMP] hits=%lu", (unsigned long)allHits.count];
        for (UIView *win in windows) {
            if (win.isHidden) continue;
            UIViewController *vc = axs_alarmstyle_controllerOf(win);
            [tree appendFormat:@"\n=== window %@ vc=%@ title=%@ ===",
             NSStringFromClass([win class]),
             vc ? NSStringFromClass([vc class]) : @"-",
             vc ? vc.title : @"-"];
            axs_alarmstyle_describe(win, 0, tree);
        }
        axs_alarmstyle_log(@"%@", tree);
    } @catch (NSException *e) {
        axs_alarmstyle_log(@"[DIAG] exception: %@ reason=%@", e.class, e.reason);
    }
    return hit;
}

@end
