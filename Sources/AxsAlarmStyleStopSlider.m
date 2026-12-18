#import "AxsAlarmStyleStopSlider.h"
#import <QuartzCore/QuartzCore.h>

@interface AxsAlarmStyleStopSlider ()
@property (nonatomic, strong) UIView *slotView;
@property (nonatomic, strong) UIView *gripView;
@property (nonatomic, strong) CAGradientLayer *gripHighlight;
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
    _gripView.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1.0];
    _gripView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
    _gripView.layer.borderWidth = 1.0;
    // 握钮顶部橙黄高光（上方橙色胶囊投下的反光），只覆盖顶部、不做整圈外描边。
    _gripHighlight = [CAGradientLayer layer];
    _gripHighlight.colors = @[(id)[UIColor colorWithRed:1.0 green:0.66 blue:0.20 alpha:0.45].CGColor,
                               (id)[UIColor colorWithRed:1.0 green:0.58 blue:0.10 alpha:0.0].CGColor];
    _gripHighlight.locations = @[@0.0, @1.0];
    _gripHighlight.startPoint = CGPointMake(0.5, 0.0);
    _gripHighlight.endPoint = CGPointMake(0.5, 1.0);
    [_gripView.layer addSublayer:_gripHighlight];
    [self addSubview:_gripView];

    _squareView = [[UIView alloc] init];
    _squareView.backgroundColor = [UIColor whiteColor];
    [_gripView addSubview:_squareView];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.text = @"滑动以停止";
    _titleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.60];
    _titleLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightRegular];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_titleLabel];
}

- (CGFloat)axs_alarmstyle_gripDiameter {
    return MAX(28.0, CGRectGetHeight(self.bounds) - 12.0);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = CGRectGetHeight(self.bounds);
    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat d = [self axs_alarmstyle_gripDiameter];

    _slotView.frame = self.bounds;
    _slotView.layer.cornerRadius = h / 2.0;

    CGFloat inset = 6.0;
    _gripView.frame = CGRectMake(inset, (h - d) / 2.0, d, d);
    _gripView.layer.cornerRadius = d / 2.0;
    _gripHighlight.frame = _gripView.bounds;
    _gripHighlight.cornerRadius = d / 2.0;

    CGFloat sq = d * 0.32;
    _squareView.frame = CGRectMake((d - sq) / 2.0, (d - sq) / 2.0, sq, sq);
    _squareView.layer.cornerRadius = sq * 0.18;

    // 提示文字固定在握钮右侧区域内居中，握钮滑动时不跟随移动。
    CGFloat labelX = inset + d + 10.0;
    CGFloat labelW = MAX(0.0, w - labelX - inset);
    _titleLabel.frame = CGRectMake(labelX, 0.0, labelW, h);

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
    CGFloat inset = 6.0;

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
    CGFloat inset = 6.0;
    [UIView animateWithDuration:0.25 delay:0.0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.gripView.frame = [self axs_alarmstyle_gripFrameForX:inset];
        self.titleLabel.alpha = 1.0;
    } completion:nil];
}

- (void)axs_alarmstyle_complete {
    _fired = YES;
    CGFloat inset = 6.0;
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
