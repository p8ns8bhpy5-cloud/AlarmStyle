#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// iOS26 风格全宽胶囊动作按钮：自建外观，点击触发外层传入的原生动作代理。
/// 用于替换原生“稍后提醒”/“重复”按钮，保留原生动作链路，只替换外观与布局。
@interface AxsAlarmStyleActionButton : UIControl

@property (nonatomic, copy) NSString *axs_alarmstyle_title;
@property (nonatomic, strong) UIColor *axs_alarmstyle_buttonColor;
@property (nonatomic, copy, nullable) void (^axs_alarmstyle_onTap)(void);

+ (instancetype)axs_alarmstyle_buttonWithTitle:(NSString *)title
                                          color:(UIColor *)color;

@end

NS_ASSUME_NONNULL_END
