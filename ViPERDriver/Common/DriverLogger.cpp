// ViPERDriver/Common/DriverLogger.cpp

#include "DriverLogger.h"

#include <cstring>
#include <ctime>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

static const char *kViPERLogDir = "/Library/Logs/ViPER4Mac";
static const char *kViPERLogFile = "/Library/Logs/ViPER4Mac/driver.log";
static const char *kViPERLogOld = "/Library/Logs/ViPER4Mac/driver.old.log";
static const size_t kMaxLogFileSize = 2 * 1024 * 1024; // 2 MB

DriverLogger::DriverLogger() {
    mkdir(kViPERLogDir, 0755);
    openFile();
}

DriverLogger::~DriverLogger() {
    std::lock_guard<std::mutex> lock(mutex_);
    if (file_) {
        fclose(file_);
        file_ = nullptr;
    }
}

DriverLogger &DriverLogger::shared() {
    static DriverLogger instance;
    return instance;
}

void DriverLogger::openFile() {
    file_ = fopen(kViPERLogFile, "a");
}

void DriverLogger::rotateIfNeeded() {
    if (!file_) return;

    struct stat st;
    if (stat(kViPERLogFile, &st) == 0
        && static_cast<size_t>(st.st_size) > kMaxLogFileSize) {
        fclose(file_);
        file_ = nullptr;
        unlink(kViPERLogOld);
        rename(kViPERLogFile, kViPERLogOld);
        openFile();
    }
}

void DriverLogger::logv(
    const char *level, const char *category, const char *fmt, va_list args
) {
    std::lock_guard<std::mutex> lock(mutex_);
    rotateIfNeeded();

    if (!file_) {
        openFile();
        if (!file_) return;
    }

    struct timeval tv;
    gettimeofday(&tv, nullptr);

    struct tm tm;
    localtime_r(&tv.tv_sec, &tm);

    char timestamp[32];
    int len = static_cast<int>(
        strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", &tm)
    );
    snprintf(
        timestamp + len,
        sizeof(timestamp) - len,
        ".%03d",
        static_cast<int>(tv.tv_usec / 1000)
    );

    fprintf(file_, "%s [%s][%s] ", timestamp, category, level);
    vfprintf(file_, fmt, args);
    fprintf(file_, "\n");
    fflush(file_);
}

void DriverLogger::debug(const char *category, const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    logv("DEBUG", category, fmt, args);
    va_end(args);
}

void DriverLogger::info(const char *category, const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    logv("INFO", category, fmt, args);
    va_end(args);
}

void DriverLogger::warning(const char *category, const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    logv("WARN", category, fmt, args);
    va_end(args);
}

void DriverLogger::error(const char *category, const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    logv("ERROR", category, fmt, args);
    va_end(args);
}