DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64 arm64e

include AxsAlarmStyleBuild.mk
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AxsAlarmStyle
AxsAlarmStyle_FILES = $(wildcard Hooks/*.xm Sources/*.m)
AxsAlarmStyle_CFLAGS = -fobjc-arc -I./Headers -I./Sources \
                  -Wno-unused-function -Wno-unused-variable \
                  -Wno-unused-parameter -Wno-unused-value
AxsAlarmStyle_FRAMEWORKS = UIKit Foundation CoreFoundation
# NathanLR + ElleKit 进程内只有 libellekit，不保证导出 MSHookMessageEx。
# Logos internal generator：%hook 由 method_setImplementation 纯 runtime 替换，
# 不链 CydiaSubstrate/libellekit；未定义符号运行时由注入环境解析。
AxsAlarmStyle_LOGOS_DEFAULT_GENERATOR = internal
AxsAlarmStyle_LDFLAGS = -undefined dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
