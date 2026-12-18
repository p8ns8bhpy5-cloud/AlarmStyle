#import "AxsAlarmStyleStopSlider.h"
#import <QuartzCore/QuartzCore.h>
#import "AxsAlarmStyleLog.h"
#import "AxsAlarmStylePaths.h"

@interface AxsAlarmStyleStopSlider ()
@property (nonatomic, strong) UIView *slotView;
@property (nonatomic, strong) UIView *gripHolder;
@property (nonatomic, strong) UIView *gripView;
@property (nonatomic, strong) UIImageView *gripBaseView;
@property (nonatomic, strong) UIImageView *gripGlowView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *titleHighlight;
@property (nonatomic, strong) CAGradientLayer *highlightMask;
@property (nonatomic, assign) CGFloat startGripX;
@property (nonatomic, assign) CGFloat maxTravel;
@property (nonatomic, assign) BOOL fired;
@property (nonatomic, assign) BOOL pressed;
@end

// 从资源目录按文件名加载握钮图片（路径加载，不依赖 asset bundle）。
static UIImage *axs_alarmstyle_gripImage(NSString *name) {
    NSString *path = axs_alarmstyle_resourcePath(
        [NSString stringWithFormat:@"/Library/AxsAlarmStyle/%@", name]);
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return nil;
    return [UIImage imageWithData:data scale:[UIScreen mainScreen].scale];
}

@implementation AxsAlarmStyleStopSlider

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _fired = NO;
        [self axs_alarmstyle_buildSubviews];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(axs_alarmstyle_handlePan:)];
        pan.cancelsTouchesInView = YES;
        [self addGestureRecognizer:pan];
    }
    return self;
}

- (void)axs_alarmstyle_buildSubviews {
    _slotView = [[UIView alloc] init];
    _slotView.backgroundColor = [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1.0];
    _slotView.userInteractionEnabled = NO;
    [self addSubview:_slotView];

    // gripHolder 只负责位置平移（无 transform），gripView 负责圆形外观与按压缩放，
    // 两层分离：拖动逐帧改 holder.frame，不会把缩放 transform 反解进 bounds 造成变形。
    _gripHolder = [[UIView alloc] init];
    _gripHolder.userInteractionEnabled = NO;
    [self addSubview:_gripHolder];

    _gripView = [[UIView alloc] init];
    _gripView.backgroundColor = [UIColor clearColor];
    _gripView.clipsToBounds = YES;
    [_gripHolder addSubview:_gripView];

    // 握钮底图：深黑圆底 + 居中白圆角方块（参考图合成，外围透明）。
    _gripBaseView = [[UIImageView alloc] initWithImage:axs_alarmstyle_gripImage(@"gripBase.png")];
    _gripBaseView.contentMode = UIViewContentModeScaleAspectFit;
    _gripBaseView.userInteractionEnabled = NO;
    [_gripView addSubview:_gripBaseView];

    // 顶部暖棕拱光层，叠在底图之上。
    _gripGlowView = [[UIImageView alloc] initWithImage:axs_alarmstyle_gripImage(@"gripGlow.png")];
    _gripGlowView.contentMode = UIViewContentModeScaleAspectFit;
    _gripGlowView.userInteractionEnabled = NO;
    [_gripView addSubview:_gripGlowView];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = @"滑动以停止";
    _titleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.30];
    _titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_titleLabel];

    // 扫光高亮层：同文字纯白，用横向窄高光带 mask 做出一道从左向右循环扫过的光泽（iOS7 解锁文字质感）。
    _titleHighlight = [[UILabel alloc] init];
    _titleHighlight.text = _titleLabel.text;
    _titleHighlight.font = _titleLabel.font;
    _titleHighlight.textAlignment = NSTextAlignmentCenter;
    _titleHighlight.textColor = [UIColor whiteColor];
    [self addSubview:_titleHighlight];

    _highlightMask = [CAGradientLayer layer];
    _highlightMask.colors = @[
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:1.0].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
    ];
    _highlightMask.locations = @[@0.0, @0.35, @0.50, @0.65, @1.0];
    _highlightMask.startPoint = CGPointMake(0.0, 0.5);
    _highlightMask.endPoint = CGPointMake(1.0, 0.5);
    _titleHighlight.layer.mask = _highlightMask;
}

- (CGFloat)axs_alarmstyle_gripDiameter {
    // 握钮直径比外框（槽高）大 1.5pt，四周各探出约 0.75pt；方块为圆内一体图标，随圆缩放。
    return MAX(28.0, CGRectGetHeight(self.bounds) + 1.5);
}

- (CGFloat)axs_alarmstyle_gripInset {
    CGFloat h = CGRectGetHeight(self.bounds);
    return (h - [self axs_alarmstyle_gripDiameter]) / 2.0;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat d = [self axs_alarmstyle_gripDiameter];

    _slotView.frame = self.bounds;
    _slotView.layer.cornerRadius = h / 2.0;

    CGFloat inset = [self axs_alarmstyle_gripInset];
    _gripHolder.frame = CGRectMake(inset, (h - d) / 2.0, d, d);
    _gripView.frame = _gripHolder.bounds;
    _gripView.layer.cornerRadius = d / 2.0;

    _gripBaseView.frame = _gripView.bounds;
    _gripGlowView.frame = _gripView.bounds;

    // 提示文字在槽内水平 + 垂直居中（整槽居中，与上方胶囊/标题居中对齐）。
    CGFloat lineH = [_titleLabel.font lineHeight];
    CGRect labelFrame = CGRectMake(0.0, (h - lineH) / 2.0, w, lineH);
    _titleLabel.frame = labelFrame;
    _titleHighlight.frame = labelFrame;
    [self axs_alarmstyle_startShimmer:labelFrame.size.width];

    _maxTravel = MAX(0.0, w - d - inset * 2.0);
    if (!_fired) {
        _gripHolder.frame = [self axs_alarmstyle_gripFrameForX:inset];
    }

    static BOOL axsLoggedGeometry = NO;
    if (!axsLoggedGeometry) {
        axsLoggedGeometry = YES;
        axs_alarmstyle_log(@"[SLIDER] bounds=%@ d=%.1f holder=%@ grip=%@ gripBounds=%@ base=%@ glow=%@",
            NSStringFromCGRect(self.bounds), d,
            NSStringFromCGRect(_gripHolder.frame),
            NSStringFromCGRect(_gripView.frame),
            NSStringFromCGRect(_gripView.bounds),
            NSStringFromCGRect(_gripBaseView.frame),
            NSStringFromCGRect(_gripGlowView.frame));
    }
}

// 文字高光从左向右循环扫过：mask 横向平移，白高光带在字形内移动。
// 关键帧：88% 时长慢扫过文字，末尾 12% 在右外短暂停留后再开始下一轮（停留短）。
- (void)axs_alarmstyle_startShimmer:(CGFloat)labelWidth {
    if (_fired || labelWidth <= 0.0) return;
    // 动画已在跑则不重启，避免 layoutSubviews 反复触发导致扫光不连贯。
    if ([_highlightMask animationForKey:@"axs_shimmer"]) return;
    CGFloat maskH = CGRectGetHeight(_titleHighlight.bounds);
    CGFloat maskW = labelWidth * 2.0;
    _highlightMask.frame = CGRectMake(-2.0 * labelWidth, 0.0, maskW, maskH);
    [_highlightMask removeAllAnimations];
    CAKeyframeAnimation *anim = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
    anim.values = @[@(-labelWidth), @(labelWidth), @(labelWidth)];
    anim.keyTimes = @[@0.0, @0.92, @1.0];
    anim.duration = 3.6;
    anim.repeatCount = HUGE_VALF;
    anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_highlightMask addAnimation:anim forKey:@"axs_shimmer"];
}

// 按压态缩放比：按住时握钮直径比外框（槽高）大 1.5pt，以松开态直径换算缩放系数。
- (CGFloat)axs_alarmstyle_pressedScale {
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat d = [self axs_alarmstyle_gripDiameter];
    CGFloat pressedD = h + 1.5;
    return d > 0.0 ? pressedD / d : 1.0;
}

// 按压态：整体圆形握钮以圆心为锚点向外扩散放大（anchorPoint 中心），弹簧丝滑过渡。
// 按住态直径比外框大 1.5pt；拖动期间保持放大，松手 / 结束后才复位。
- (void)axs_alarmstyle_setPressed:(BOOL)pressed {
    if (_pressed == pressed) return;
    _pressed = pressed;
    _gripView.layer.anchorPoint = CGPointMake(0.5, 0.5);
    CGFloat scale = [self axs_alarmstyle_pressedScale];
    [UIView animateWithDuration:0.35
                          delay:0.0
         usingSpringWithDamping:0.55
          initialSpringVelocity:0.30
                        options:0
                     animations:^{
        if (pressed) {
            self.gripView.transform = CGAffineTransformMakeScale(scale, scale);
        } else {
            self.gripView.transform = CGAffineTransformIdentity;
        }
    } completion:nil];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_fired) [self axs_alarmstyle_setPressed:YES];
    [super touchesBegan:touches withEvent:event];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self axs_alarmstyle_setPressed:NO];
    [super touchesEnded:touches withEvent:event];
}

// 注意：pan 接管后会以 touchesCancelled 结束原始触摸，这里不再复位按压态，
// 由手势结束路径（回弹 / 完成）统一复位，保证拖动中握钮保持放大。
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];
}

- (CGRect)axs_alarmstyle_gripFrameForX:(CGFloat)x {
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat d = [self axs_alarmstyle_gripDiameter];
    return CGRectMake(x, (h - d) / 2.0, d, d);
}

- (void)axs_alarmstyle_handlePan:(UIPanGestureRecognizer *)pan {
    if (_fired) return;
    CGFloat inset = [self axs_alarmstyle_gripInset];

    if (pan.state == UIGestureRecognizerStateBegan) {
        _startGripX = CGRectGetMinX(_gripHolder.frame);
        // 拖动开始即保持按压放大，防止 touch cancel 把状态回弹。
        [self axs_alarmstyle_setPressed:YES];
    }

    CGFloat tx = [pan translationInView:self].x;
    CGFloat x = _startGripX + tx;
    x = MAX(inset, MIN(inset + _maxTravel, x));

    _gripHolder.frame = [self axs_alarmstyle_gripFrameForX:x];

    CGFloat progress = _maxTravel > 0 ? (x - inset) / _maxTravel : 0.0;
    // 滑块内“滑动以停止”提示文字全程常显，不随拖动淡出；仅上方胶囊与标题行由 onDrag 回调淡出。
    if (self.axs_alarmstyle_onDrag) self.axs_alarmstyle_onDrag(progress);

    if (pan.state == UIGestureRecognizerStateEnded ||
        pan.state == UIGestureRecognizerStateCancelled) {
        if (progress >= 0.65) {
            [self axs_alarmstyle_complete];
        } else {
            [self axs_alarmstyle_animateBack];
        }
    }
}

- (void)axs_alarmstyle_animateBack {
    CGFloat inset = [self axs_alarmstyle_gripInset];
    [UIView animateWithDuration:0.25 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.gripHolder.frame = [self axs_alarmstyle_gripFrameForX:inset];
        self.titleLabel.alpha = 1.0;
        self.titleHighlight.alpha = 1.0;
    } completion:^(BOOL finished) {
        [self axs_alarmstyle_setPressed:NO];
        if (self.axs_alarmstyle_onDrag) self.axs_alarmstyle_onDrag(0.0);
        [self axs_alarmstyle_startShimmer:CGRectGetWidth(self.bounds)];
    }];
}

- (void)axs_alarmstyle_complete {
    _fired = YES;
    [self axs_alarmstyle_setPressed:NO];
    CGFloat inset = [self axs_alarmstyle_gripInset];
    CGFloat endX = inset + _maxTravel;
    [_highlightMask removeAllAnimations];
    [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.gripHolder.frame = [self axs_alarmstyle_gripFrameForX:endX];
    } completion:^(BOOL finished) {
        if (self.axs_alarmstyle_onDrag) self.axs_alarmstyle_onDrag(1.0);
        if (self.axs_alarmstyle_onStop) {
            self.axs_alarmstyle_onStop();
        }
    }];
}

- (void)axs_alarmstyle_reset {
    _fired = NO;
    [self axs_alarmstyle_animateBack];
}

@end
