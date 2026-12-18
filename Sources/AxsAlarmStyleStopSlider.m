#import "AxsAlarmStyleStopSlider.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kAxsGripInset = 1.0;   // 握钮与槽外框间距（pt）
static const CGFloat kAxsLabelGap = 10.0;  // 握钮右侧到文字的间距

@interface AxsAlarmStyleStopSlider ()
@property (nonatomic, strong) UIView *slotView;
@property (nonatomic, strong) UIView *gripView;
@property (nonatomic, strong) CAShapeLayer *gripArc;
@property (nonatomic, strong) CAShapeLayer *gripArcGlow;
@property (nonatomic, strong) UIView *squareView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, assign) CGFloat startGripX;
@property (nonatomic, assign) CGFloat maxTravel;
@property (nonatomic, assign) BOOL fired;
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

    _gripView = [[UIView alloc] init];
    // 暖调深灰圆底（顶部受橙色胶囊反光影响偏暖），非冷中性灰。
    _gripView.backgroundColor = [UIColor colorWithRed:0.17 green:0.155 blue:0.14 alpha:1.0];
    [self addSubview:_gripView];

    // 顶部橙黄高光弧线（上方橙色胶囊投下的反光），只在顶部一段，不做整圈填充/描边。
    _gripArcGlow = [CAShapeLayer layer];
    _gripArcGlow.strokeColor = [UIColor colorWithRed:1.0 green:0.60 blue:0.18 alpha:0.25].CGColor;
    _gripArcGlow.lineWidth = 6.0;
    _gripArcGlow.lineCap = kCALineCapRound;
    [_gripView.layer addSublayer:_gripArcGlow];

    _gripArc = [CAShapeLayer layer];
    _gripArc.strokeColor = [UIColor colorWithRed:1.0 green:0.66 blue:0.22 alpha:0.9].CGColor;
    _gripArc.lineWidth = 2.4;
    _gripArc.lineCap = kCALineCapRound;
    [_gripView.layer addSublayer:_gripArc];

    _squareView = [[UIView alloc] init];
    _squareView.backgroundColor = [UIColor whiteColor];
    [_gripView addSubview:_squareView];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = @"滑动以停止";
    _titleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.62];
    _titleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightRegular];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_titleLabel];
}

- (CGFloat)axs_alarmstyle_gripDiameter {
    // 握钮直径贴近槽高，上下各留约 1pt 间距。
    return MAX(28.0, CGRectGetHeight(self.bounds) - 2.0);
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
    [self axs_alarmstyle_layoutArcs:d];

    CGFloat sq = d * 0.32;
    _squareView.frame = CGRectMake((d - sq) / 2.0, (d - sq) / 2.0, sq, sq);
    _squareView.layer.cornerRadius = sq * 0.15;

    // 提示文字固定在握钮右侧剩余区域内，水平 + 垂直居中，握钮滑动时不跟随。
    CGFloat labelX = inset + d + kAxsLabelGap;
    CGFloat labelW = MAX(0.0, w - labelX - inset);
    CGFloat lineH = [_titleLabel.font lineHeight];
    _titleLabel.frame = CGRectMake(labelX, (h - lineH) / 2.0, labelW, lineH);

    _maxTravel = MAX(0.0, w - d - inset * 2.0);
    if (!_fired) {
        _gripView.frame = [self axs_alarmstyle_gripFrameForX:inset];
    }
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
    _titleLabel.alpha = MAX(0.0, 1.0 - progress * 1.6);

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
    } completion:nil];
}

- (void)axs_alarmstyle_complete {
    _fired = YES;
    CGFloat inset = kAxsGripInset;
    CGFloat endX = inset + _maxTravel;
    [UIView animateWithDuration:0.22 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.gripView.frame = [self axs_alarmstyle_gripFrameForX:endX];
        self.titleLabel.alpha = 0.0;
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
