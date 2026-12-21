package logger

import (
	"fmt"
	"os"
	"sync"
	"time"

	"go.uber.org/zap"
	"go.uber.org/zap/zapcore"
	"gopkg.in/natefinch/lumberjack.v2"
)

// 定义全局的日志对象
var (
	Log   *zap.Logger        // 用于极速、强类型的结构化日志 (如 Log.Info("msg", zap.String("key", "val")))
	Sugar *zap.SugaredLogger // 用于灵活的、支持占位符的日志 (如 Sugar.Infof("err: %v", err))

	fileMu   sync.Mutex
	fileHook *lumberjack.Logger
)

// init 函数会在包导入时自动执行，提供一个默认的控制台日志
// 防止在 InitLogger 被调用前，其他包抢先打印日志导致 nil pointer panic
func init() {
	encoderConfig := zap.NewDevelopmentEncoderConfig()
	encoderConfig.EncodeTime = customTimeEncoder
	encoderConfig.EncodeLevel = zapcore.CapitalColorLevelEncoder // 控制台彩色级别

	core := zapcore.NewCore(
		zapcore.NewConsoleEncoder(encoderConfig),
		zapcore.AddSync(os.Stdout),
		zapcore.DebugLevel,
	)

	Log = zap.New(core, zap.AddCaller())
	Sugar = Log.Sugar()
}

// InitLogger 初始化全局日志器，支持双端输出 (文件 + 控制台)
func InitLogger(logFilePath string, isDebug, diagnosticEvents bool) {
	hook := &lumberjack.Logger{
		Filename:   logFilePath, // 日志文件路径，如 "./logs/gullix.log"
		MaxSize:    10,          // 每个日志文件最大尺寸 (MB)
		MaxBackups: 5,           // 保留旧文件的最大个数
		MaxAge:     30,          // 保留旧文件的最大天数
		Compress:   true,        // 是否压缩/归档旧文件 (gzip)
	}

	encoderConfig := zap.NewProductionEncoderConfig()
	encoderConfig.EncodeTime = customTimeEncoder            // 可读的时间格式
	encoderConfig.EncodeLevel = zapcore.CapitalLevelEncoder // 文件中不需要颜色控制符
	encoderConfig.EncodeCaller = zapcore.ShortCallerEncoder // 记录调用的文件名和行号

	fileEncoder := zapcore.NewJSONEncoder(encoderConfig)

	consoleEncoderConfig := zap.NewDevelopmentEncoderConfig()
	consoleEncoderConfig.EncodeTime = customTimeEncoder
	consoleEncoderConfig.EncodeLevel = zapcore.CapitalColorLevelEncoder
	consoleEncoder := zapcore.NewConsoleEncoder(consoleEncoderConfig)

	var level zapcore.Level
	var core zapcore.Core
	if isDebug {
		level = zap.DebugLevel // 开发模式：打印所有日志
		core = zapcore.NewTee(
			zapcore.NewCore(fileEncoder, zapcore.AddSync(hook), level),
			zapcore.NewCore(consoleEncoder, zapcore.AddSync(os.Stdout), level),
		)
	} else {
		level = zap.InfoLevel // 生产模式：忽略 Debug 级别的日志，提升性能
		core = zapcore.NewTee(
			zapcore.NewCore(fileEncoder, zapcore.AddSync(hook), level),
		)
	}

	options := []zap.Option{zap.AddCaller(), zap.AddStacktrace(zap.ErrorLevel)}
	if diagnosticEvents {
		options = append(options, zap.Hooks(func(entry zapcore.Entry) error {
			if entry.Level >= zap.ErrorLevel && entry.Caller.Defined {
				// The client receives a code location only. Messages and fields stay in core.log.
				_, _ = fmt.Fprintln(os.Stderr, "GULLIX_DIAGNOSTIC", entry.Caller.TrimmedPath())
			}
			return nil
		}))
	}
	Log = zap.New(core, options...)
	Sugar = Log.Sugar()

	fileMu.Lock()
	previous := fileHook
	fileHook = hook
	fileMu.Unlock()
	if previous != nil {
		_ = previous.Close()
	}

	Sugar.Infof("系统日志模块初始化成功，输出路径: %s", logFilePath)
}

// Include the timezone so logs from different hosts can be correlated.
func customTimeEncoder(t time.Time, enc zapcore.PrimitiveArrayEncoder) {
	enc.AppendString(t.Format("2006-01-02T15:04:05.000Z07:00"))
}

// Sync 释放缓冲，通常在程序退出 (defer) 时调用
func Sync() {
	_ = Log.Sync()
}

// Close flushes and closes the file sink. Embedded runtimes call it when the
// core stops so the log descriptor is not left open (and Windows temp
// directories can be removed); a later InitLogger opens a fresh file.
func Close() {
	_ = Log.Sync()
	fileMu.Lock()
	hook := fileHook
	fileHook = nil
	fileMu.Unlock()
	if hook != nil {
		_ = hook.Close()
	}
	Log = zap.NewNop()
	Sugar = Log.Sugar()
}
