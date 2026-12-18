# 闹钟样式 (AlarmStyle)

把 iOS17 闹钟 / 定时器到点全屏改为 iOS26 风格：橙色“稍后提醒 / 重复”点击胶囊 + 底部深色“滑动以停止”滑块；背景、大号时间、标题内容保持原生不动。

## 环境

- rootless Tweak：NathanLR 半越狱，iOS 17.0，ElleKit / Substrate 兼容注入
- 注入进程：仅 `com.apple.springboard`（`AxsAlarmStyle.plist`）
- 偏好域：`com.axs.alarmstyle`；日志：`/var/mobile/Library/AlarmStyle.log`
- 纯 runtime：`method_setImplementation` 替换，不链 CydiaSubstrate / libellekit

## 行为

- 轮询幂等挂载：定位原生“停止”按钮所在全屏视图，隐藏原生停止键，替换为自建滑块；拖动到底复用原生停止动作链路。
- 主动作胶囊：替换原生“稍后提醒 / 重复”按钮外观，点击仍走原生 `sendActionsForControlEvents` 链路，不重写动作转发。
- 拖动滑块时上方胶囊与标题行随进度淡出；滑块内提示文字全程常显；握钮顶部柔光随拖动进度淡出，滑到底消失。

## 排查文件

- `/var/mobile/Library/AlarmStyle.log`：运行日志（含 `[CTOR]` 构建标识、挂载与异常记录），带 512KB 轮转。
- `/var/mobile/Library/AlarmStyle.ctor`：dylib 被加载执行 ctor 时落盘；存在＝已注入，不存在＝未注入。
- `/var/mobile/Library/AlarmStyle.install.log`：postinst 安装时记录 dylib / plist 在 `DynamicLibraries/` 与 `TweakInject/` 是否就位。

## 模块

- `Sources/AxsAlarmStyleLog`：落盘日志（带轮转）
- `Sources/AxsAlarmStyleDiagnostics`：窗口收集 + 命中识别 + 视图树 / 按钮 action 诊断 dump（只读，不改界面）
- `Sources/AxsAlarmStyleAppearance`：宿主定位、原生按钮隐藏、自建胶囊 / 标题行 / 滑块挂载
- `Sources/AxsAlarmStyleStopSlider`：“滑动以停止”滑块（槽底、圆形握钮、白方块、提示文字与扫光）
- `Sources/AxsAlarmStyleActionButton`：橙色胶囊动作按钮
- `Hooks/AxsAlarmStyleMain.xm`：入口 + 主线程轮询
