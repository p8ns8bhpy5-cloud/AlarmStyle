#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// “滑动以停止”滑块：深色圆角长槽 + 左侧圆形握钮（内含白色方块）+ 灰色提示文字。
/// 纯 UIKit 自建，不引用私有类；拖到底部右端触发 onStop 回调，由外层复用原生停止动作。
@interface AxsAlarmStyleStopSlider : UIView

/// 拖到终点并完成时回调一次。
@property (nonatomic, copy, nullable) void (^axs_alarmstyle_onStop)(void);

/// 拖动进度回调（progress 0~1），上层据此让上方胶囊随拖动变暗。
@property (nonatomic, copy, nullable) void (^axs_alarmstyle_onDrag)(CGFloat progress);

/// 回弹到起点。
- (void)axs_alarmstyle_reset;

@end

NS_ASSUME_NONNULL_END
