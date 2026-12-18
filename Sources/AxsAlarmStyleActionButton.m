#import "AxsAlarmStyleActionButton.h"

@interface AxsAlarmStyleActionButton ()
@property (nonatomic, strong) UILabel *titleLabel;
@end

@implementation AxsAlarmStyleActionButton

+ (instancetype)axs_alarmstyle_buttonWithTitle:(NSString *)title color:(UIColor *)color {
    AxsAlarmStyleActionButton *button = [[self alloc] initWithFrame:CGRectZero];
    button.axs_alarmstyle_title = [title copy];
    button.axs_alarmstyle_buttonColor = color ?: [UIColor colorWithWhite:1.0 alpha:0.12];
    button.titleLabel.text = button.axs_alarmstyle_title;
    button.backgroundColor = button.axs_alarmstyle_buttonColor;
    return button;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self axs_alarmstyle_buildSubviews];
        [self addTarget:self action:@selector(axs_alarmstyle_onTouchDown)
            forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(axs_alarmstyle_onTapInside)
            forControlEvents:UIControlEventTouchUpInside];
        [self addTarget:self action:@selector(axs_alarmstyle_onTouchUp)
            forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    }
    return self;
}

- (void)axs_alarmstyle_buildSubviews {
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightSemibold];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.userInteractionEnabled = NO;
    [self addSubview:_titleLabel];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _titleLabel.frame = self.bounds;
    self.layer.cornerRadius = CGRectGetHeight(self.bounds) / 2.0;
    self.clipsToBounds = YES;
}

- (void)axs_alarmstyle_onTouchDown {
    [UIView animateWithDuration:0.12 animations:^{
        self.alpha = 0.85;
    }];
}

- (void)axs_alarmstyle_onTouchUp {
    [UIView animateWithDuration:0.12 animations:^{
        self.alpha = 1.0;
    }];
}

- (void)axs_alarmstyle_onTapInside {
    [self axs_alarmstyle_onTouchUp];
    if (self.axs_alarmstyle_onTap) self.axs_alarmstyle_onTap();
}

@end
