// ViPERDriver/Connection/AppLifecycleMonitor.h
#pragma once

#include <cstdint>
#include <dispatch/dispatch.h>
#include <functional>
#include <sys/types.h>

class AppLifecycleMonitor {
public:
    using Callback = std::function<void()>;

    AppLifecycleMonitor();
    ~AppLifecycleMonitor();

    void setOnAppGone(Callback cb);
    void start();
    void stop();

private:
    void checkAppAlive();
    void switchToNextOutput();

    dispatch_queue_t queue_ = nullptr;
    dispatch_source_t timer_ = nullptr;
    pid_t monitoredPID_ = 0;
    bool appWasAlive_ = false;
    uint64_t checkCount_ = 0;
    Callback onAppGone_;
};
