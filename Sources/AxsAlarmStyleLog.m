#import "AxsAlarmStyleLog.h"

static NSString *const kAXSLogPath = @"/var/mobile/Library/AlarmStyle.log";

NSString *axs_alarmstyle_logPath(void) {
    return kAXSLogPath;
}

static void axs_alarmstyle_appendLine(NSString *line) {
    @try {
        NSFileManager *fm = [NSFileManager defaultManager];
        unsigned long long size = 0;
        if ([fm fileExistsAtPath:kAXSLogPath]) {
            size = [[fm attributesOfItemAtPath:kAXSLogPath error:nil] fileSize];
        }
        // 简单轮转：超过 512KB 保留末尾 256KB，避免长期运行无限增长。
        if (size > 512 * 1024) {
            NSData *all = [NSData dataWithContentsOfFile:kAXSLogPath];
            if (all.length > 256 * 1024) {
                NSData *tail = [all subdataWithRange:NSMakeRange(all.length - 256 * 1024, 256 * 1024)];
                [tail writeToFile:kAXSLogPath atomically:YES];
            }
        }
        NSData *data = [[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:kAXSLogPath];
        if (fh) {
            [fh seekToEndOfFile];
            [fh writeData:data];
            [fh closeFile];
        } else {
            [data writeToFile:kAXSLogPath atomically:YES];
        }
    } @catch (__unused NSException *e) {
        // 日志绝不能反噬主流程。
    }
}

void axs_alarmstyle_log(NSString *format, ...) {
    if (!format) return;
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    axs_alarmstyle_appendLine([NSString stringWithFormat:@"%@ %@", [NSDate date], msg]);
}
