//ViPERDriver/Common/DriverLogger.h
#pragma once

#include <cstdarg>
#include <cstdio>
#include <mutex>

class DriverLogger {
public:
    static DriverLogger &shared();

    void debug(const char *category, const char *fmt, ...)
        __attribute__((format(printf, 3, 4)));

    void info(const char *category, const char *fmt, ...)
        __attribute__((format(printf, 3, 4)));

    void warning(const char *category, const char *fmt, ...)
        __attribute__((format(printf, 3, 4)));

    void error(const char *category, const char *fmt, ...)
        __attribute__((format(printf, 3, 4)));

private:
    DriverLogger();
    ~DriverLogger();

    void openFile();
    void rotateIfNeeded();
    void logv(const char *level, const char *category, const char *fmt, va_list args);

    std::mutex mutex_;
    FILE *file_ = nullptr;
};

#define LOG_DEBUG(cat, ...) DriverLogger::shared().debug(cat, __VA_ARGS__)
#define LOG_INFO(cat, ...) DriverLogger::shared().info(cat, __VA_ARGS__)
#define LOG_WARN(cat, ...) DriverLogger::shared().warning(cat, __VA_ARGS__)
#define LOG_ERROR(cat, ...) DriverLogger::shared().error(cat, __VA_ARGS__)