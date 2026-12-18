#import "AxsAlarmStyleStopSlider.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kAxsGripInset = 3.0;  // 握钮与槽外框间距（pt，上下左右一致）

@interface AxsAlarmStyleStopSlider ()
@property (nonatomic, strong) UIView *slotView;
@property (nonatomic, strong) UIView *haloView;
@property (nonatomic, strong) UIView *gripView;
@property (nonatomic, strong) CAGradientLayer *gripGradient;
@property (nonatomic, strong) CAShapeLayer *gripArc;
@property (nonatomic, strong) CAShapeLayer *gripArcGlow;
@property (nonatomic, strong) UIView *squareView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *titleHighlight;
@property (nonatomic, strong) CAGradientLayer *highlightMask;
@property (nonatomic, assign) CGFloat startGripX;
@property (nonatomic, assign) CGFloat maxTravel;
@property (nonatomic, assign) BOOL fired;
@property (nonatomic, assign) BOOL pressed;
@end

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
    _slotView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    _slotView.userInteractionEnabled = NO;
    [self addSubview:_slotView];

    // 按压态外圈光晕：比握钮略大一圈，按下时淡显，托在握钮下层。
    _haloView = [[UIView alloc] init];
    _haloView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    _haloView.alpha = 0.0;
    _haloView.userInteractionEnabled = NO;
    [self addSubview:_haloView];

    _gripView = [[UIView alloc] init];
    _gripView.backgroundColor = [UIColor clearColor];
    _gripView.clipsToBounds = YES;
    // 细外圈描边。
    _gripView.layer.borderWidth = 1.0;
    _gripView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;
    [self addSubview:_gripView];

    // 暖棕纵向渐变圆底：顶部受橙色胶囊反光偏暖棕，向下过渡到深灰。
    _gripGradient = [CAGradientLayer layer];
    _gripGradient.colors = @[
        (id)[UIColor colorWithRed:0.345 green:0.243 blue:0.149 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.141 green:0.133 blue:0.129 alpha:1.0].CGColor,
    ];
    _gripGradient.locations = @[@0.0, @1.0];
    _gripGradient.startPoint = CGPointMake(0.5, 0.0);
    _gripGradient.endPoint = CGPointMake(0.5, 1.0);
    [_gripView.layer addSublayer:_gripGradient];

    // 顶部金黄高光弧线（上方橙色胶囊投下的反光），只在顶部一段，不做整圈填充/描边。
    // 注意：CAShapeLayer 默认 fillColor 为黑色不透明，必须显式置透明，否则圆弧闭合后
    // 上半圆被填黑（壁纸背景下暴露为黑色半圆）。
    _gripArcGlow = [CAShapeLayer layer];
    _gripArcGlow.fillColor = [UIColor clearColor].CGColor;
    _gripArcGlow.strokeColor = [UIColor colorWithRed:1.0 green:0.70 blue:0.35 alpha:0.28].CGColor;
    _gripArcGlow.lineWidth = 7.0;
    _gripArcGlow.lineCap = kCALineCapRound;
    [_gripView.layer addSublayer:_gripArcGlow];

    _gripArc = [CAShapeLayer layer];
    _gripArc.fillColor = [UIColor clearColor].CGColor;
    _gripArc.strokeColor = [UIColor colorWithRed:1.0 green:0.74 blue:0.42 alpha:0.95].CGColor;
    _gripArc.lineWidth = 3.0;
    _gripArc.lineCap = kCALineCapRound;
    [_gripView.layer addSublayer:_gripArc];

    _squareView = [[UIView alloc] init];
    _squareView.backgroundColor = [UIColor whiteColor];
    [_gripView addSubview:_squareView];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = @"滑动以停止";
    _titleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.62];
    _titleLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightRegular];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_titleLabel];

    // 扫光高亮层：同文字白色，用横向渐变 mask 做出一道从左向右循环扫过的高光。
    _titleHighlight = [[UILabel alloc] init];
    _titleHighlight.text = _titleLabel.text;
    _titleHighlight.font = _titleLabel.font;
    _titleHighlight.textAlignment = NSTextAlignmentCenter;
    _titleHighlight.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    [self addSubview:_titleHighlight];

    _highlightMask = [CAGradientLayer layer];
    _highlightMask.colors = @[
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.9].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
    ];
    _highlightMask.locations = @[@0.0, @0.5, @1.0];
    _highlightMask.startPoint = CGPointMake(0.0, 0.5);
    _highlightMask.endPoint = CGPointMake(1.0, 0.5);
    _titleHighlight.layer.mask = _highlightMask;
}

- (CGFloat)axs_alarmstyle_gripDiameter {
    // 握钮直径贴近槽高，四周各留 3pt 间距。
    return MAX(28.0, CGRectGetHeight(self.bounds) - kAxsGripInset * 2.0);
}

- (void)axs_alarmstyle_layoutArcs:(CGFloat)d {
    CGFloat r = d / 2.0 - 3.0;
    CGPoint center = CGPointMake(d / 2.0, d / 2.0);
    // 顶部弧：从左上方 212° 经顶部到右上方 328°。
    CGFloat start = M_PI * 1.18;
    CGFloat end = M_PI * 1.82;
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:center
                                                        radius:r
                                                    startAngle:start
                                                      endAngle:end
                                                     clockwise:YES];
    _gripArc.path = path.CGPath;
    _gripArcGlow.path = path.CGPath;
    _gripArc.frame = CGRectMake(0, 0, d, d);
    _gripArcGlow.frame = CGRectMake(0, 0, d, d);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat d = [self axs_alarmstyle_gripDiameter];

    _slotView.frame = self.bounds;
    _slotView.layer.cornerRadius = h / 2.0;

    CGFloat inset = kAxsGripInset;
    _gripView.frame = CGRectMake(inset, (h - d) / 2.0, d, d);
    _gripView.layer.cornerRadius = d / 2.0;

    CGFloat haloPad = 4.0;
    _haloView.frame = CGRectMake(inset - haloPad, (h - d) / 2.0 - haloPad,
                                 d + haloPad * 2.0, d + haloPad * 2.0);
    _haloView.layer.cornerRadius = (d + haloPad * 2.0) / 2.0;
    _gripGradient.frame = _gripView.bounds;
    _gripGradient.cornerRadius = d / 2.0;
    [self axs_alarmstyle_layoutArcs:d];

    CGFloat sq = d * 0.32;
    _squareView.frame = CGRectMake((d - sq) / 2.0, (d - sq) / 2.0, sq, sq);
    _squareView.layer.cornerRadius = sq * 0.15;

    // 提示文字在槽内水平 + 垂直居中（整槽居中，与上方胶囊/标题居中对齐）。
    CGFloat lineH = [_titleLabel.font lineHeight];
    CGRect labelFrame = CGRectMake(0.0, (h - lineH) / 2.0, w, lineH);
    _titleLabel.frame = labelFrame;
    _titleHighlight.frame = labelFrame;
    [self axs_alarmstyle_startShimmer:labelFrame.size.width];

    _maxTravel = MAX(0.0, w - d - inset * 2.0);
    if (!_fired) {
        _gripView.frame = [self axs_alarmstyle_gripFrameForX:inset];
    }
}

// 文字高光从左向右循环扫过：mask 横向平移，白高光带在字形内移动。
- (void)axs_alarmstyle_startShimmer:(CGFloat)labelWidth {
    if (_fired || labelWidth <= 0.0) return;
    // 动画已在跑则不重启，避免 layoutSubviews 反复触发导致扫光不连贯。
    if ([_highlightMask animationForKey:@"axs_shimmer"]) return;
    CGFloat maskH = CGRectGetHeight(_titleHighlight.bounds);
    CGFloat maskW = labelWidth * 2.0;
    _highlightMask.frame = CGRectMake(-2.0 * labelWidth, 0.0, maskW, maskH);
    [_highlightMask removeAllAnimations];
    CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"position.x"];
    anim.fromValue = @(-labelWidth);
    anim.toValue = @(labelWidth);
    anim.duration = 2.4;
    anim.repeatCount = HUGE_VALF;
    anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_highlightMask addAnimation:anim forKey:@"axs_shimmer"];
}

// 按压态：握钮轻微放大，外圈光晕淡显；松开回弹。
- (void)axs_alarmstyle_setPressed:(BOOL)pressed {
    if (_pressed == pressed) return;
    _pressed = pressed;
    [UIView animateWithDuration:0.15 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        if (pressed) {
            self.gripView.transform = CGAffineTransformMakeScale(1.05, 1.05);
            self.haloView.alpha = 1.0;
            self.haloView.transform = CGAffineTransformMakeScale(1.06, 1.06);
        } else {
            self.gripView.transform = CGAffineTransformIdentity;
            self.haloView.alpha = 0.0;
            self.haloView.transform = CGAffineTransformIdentity;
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

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self axs_alarmstyle_setPressed:NO];
    [super touchesCancelled:touches withEvent:event];
}

- (CGRect)axs_alarmstyle_gripFrameForX:(CGFloat)x {
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat d = [self axs_alarmstyle_gripDiameter];
    return CGRectMake(x, (h - d) / 2.0, d, d);
}

- (void)axs_alarmstyle_handlePan:(UIPanGestureRecognizer *)pan {
    if (_fired) return;
    CGFloat inset = kAxsGripInset;

    if (pan.state == UIGestureRecognizerStateBegan) {
        _startGripX = CGRectGetMinX(_gripView.frame);
    }

    CGFloat tx = [pan translationInView:self].x;
    CGFloat x = _startGripX + tx;
    x = MAX(inset, MIN(inset + _maxTravel, x));

    _gripView.frame = [self axs_alarmstyle_gripFrameForX:x];

    CGFloat progress = _maxTravel > 0 ? (x - inset) / _maxTravel : 0.0;
    CGFloat fade = MAX(0.0, 1.0 - progress * 1.6);
    _titleLabel.alpha = fade;
    _titleHighlight.alpha = fade;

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
    CGFloat inset = kAxsGripInset;
    [UIView animateWithDuration:0.25 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.gripView.frame = [self axs_alarmstyle_gripFrameForX:inset];
        self.titleLabel.alpha = 1.0;
        self.titleHighlight.alpha = 1.0;
    } completion:^(BOOL finished) {
        [self axs_alarmstyle_startShimmer:CGRectGetWidth(self.bounds)];
    }];
}

- (void)axs_alarmstyle_complete {
    _fired = YES;
    [self axs_alarmstyle_setPressed:NO];
    CGFloat inset = kAxsGripInset;
    CGFloat endX = inset + _maxTravel;
    [_highlightMask removeAllAnimations];
    [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.gripView.frame = [self axs_alarmstyle_gripFrameForX:endX];
        self.titleLabel.alpha = 0.0;
        self.titleHighlight.alpha = 0.0;
    } completion:^(BOOL finished) {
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
