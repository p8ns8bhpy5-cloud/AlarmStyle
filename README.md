# 闹钟样式 (AlarmStyle)

把 iOS17 闹钟 / 定时器到点全屏改为 iOS26 滑动停止样式：纯黑背景、超大白色时间、橙色“稍后提醒”、底部“滑动以停止”滑块。

## 环境

- rootless Tweak：NathanLR 半越狱，iOS 17.0，ElleKit / Substrate 兼容注入
- 注入进程：仅 `com.apple.springboard`（`AxsAlarmStyle.plist`）
- 偏好域：`com.axs.alarmstyle`；日志：`/var/mobile/Library/AlarmStyle.log`
- 纯 runtime：`method_setImplementation` 替换，不链 CydiaSubstrate / libellekit

## 当前阶段：诊断定位

首版**不改原生界面、不劫持动作链路**，只读遍历窗口，dump 闹钟 / 定时器全屏的真实控制器、视图树、控件文本 / 字体、按钮 target / action，用于在真机确认 iOS17 私有类名与动作链路，避免盲改导致注销（参考包即因重写动作转发链路点击后注销）。

### 复现与取日志

1. 装机注销后，设一个 1–2 分钟后响的闹钟；
2. 再设一个倒计时定时器，等待结束到点；
3. 到点全屏出现后，分别点一次“停止”“稍后提醒”；
4. 取回 `/var/mobile/Library/AlarmStyle.log` 回传。

### 零注入排查（三个文件分工）

- `/var/mobile/Library/AlarmStyle.install.log`：postinst 安装时写入，记录 dylib / plist 在传统目录 `DynamicLibraries/` 与真机扫描目录 `TweakInject/` 是否就位（不依赖注入）。
- `/var/mobile/Library/AlarmStyle.ctor`：dylib 被加载执行 ctor 时落盘。respring 后存在＝已注入；不存在＝未注入。
- `/var/mobile/Library/AlarmStyle.log`：运行诊断日志。若 `.ctor` 存在而 `.log` 缺失，是日志写入异常；两者都没有，是注入目录 / 过滤器问题。

## 模块

- `Sources/AxsAlarmStyleLog`：落盘日志（带轮转）
- `Sources/AxsAlarmStyleDiagnostics`：窗口收集 + 命中识别 + 视图树 / 按钮 action dump
- `Hooks/AxsAlarmStyleMain.xm`：入口 + 主线程轮询
