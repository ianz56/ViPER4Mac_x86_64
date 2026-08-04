// ViPERDriver/Connection/AppLifecycleMonitor.cpp

#include "AppLifecycleMonitor.h"
#include "Common/DriverLogger.h"

#include <cstdlib>
#include <errno.h>
#include <signal.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static const char *kViPERPIDFile = "/tmp/viper4mac.pid";

AppLifecycleMonitor::AppLifecycleMonitor() = default;

AppLifecycleMonitor::~AppLifecycleMonitor() {
    stop();
}

void AppLifecycleMonitor::setOnAppGone(Callback cb) {
    onAppGone_ = std::move(cb);
}

void AppLifecycleMonitor::start() {
    if (timer_) return;

    LOG_INFO("Lifecycle", "Starting app lifecycle monitor (polling every 2s)");

    queue_ = dispatch_queue_create("com.viper4mac.lifecycle", DISPATCH_QUEUE_SERIAL);

    timer_ = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue_);

    dispatch_source_set_timer(
        timer_,
        dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC),
        2 * NSEC_PER_SEC,
        NSEC_PER_SEC / 2
    );

    AppLifecycleMonitor *self = this;
    dispatch_source_set_event_handler(timer_, ^{ self->checkAppAlive(); });

    dispatch_resume(timer_);
    LOG_INFO("Lifecycle", "Timer created and resumed on queue com.viper4mac.lifecycle");
}

void AppLifecycleMonitor::stop() {
    if (!timer_) return;

    dispatch_source_t t = timer_;
    timer_ = nullptr;

    dispatch_group_t group = dispatch_group_create();
    dispatch_group_enter(group);
    dispatch_source_set_cancel_handler(t, ^{ dispatch_group_leave(group); });
    dispatch_source_cancel(t);
    dispatch_group_wait(group, DISPATCH_TIME_FOREVER);

    queue_ = nullptr;
}

void AppLifecycleMonitor::checkAppAlive() {
    checkCount_++;

    if (checkCount_ % 30 == 1) {
        LOG_DEBUG(
            "Lifecycle",
            "Tick #%llu pid=%d wasAlive=%s",
            checkCount_,
            monitoredPID_,
            appWasAlive_ ? "yes" : "no"
        );
    }

    FILE *f = fopen(kViPERPIDFile, "r");
    if (!f) {
        if (appWasAlive_ && monitoredPID_ > 0) {
            int result = kill(monitoredPID_, 0);
            int err = errno;
            if (result == 0 || err == EPERM) {
                // PID file gone but process still alive — app is restarting
                LOG_INFO(
                    "Lifecycle",
                    "PID file missing but process %d still alive — waiting for new PID file",
                    monitoredPID_
                );
                return;
            }

            LOG_WARN(
                "Lifecycle", "PID file disappeared and process %d is gone — switching output",
                monitoredPID_
            );
            appWasAlive_ = false;
            monitoredPID_ = 0;
            if (onAppGone_) onAppGone_();
            switchToNextOutput();
        }
        return;
    }

    char buf[32] = {0};
    if (fgets(buf, sizeof(buf), f) == nullptr) {
        fclose(f);
        LOG_WARN("Lifecycle", "PID file empty, ignoring");
        return;
    }
    fclose(f);

    size_t blen = strlen(buf);
    if (blen > 0 && buf[blen - 1] == '\n') buf[blen - 1] = '\0';

    pid_t pid = static_cast<pid_t>(atoi(buf));
    if (pid <= 0) {
        LOG_WARN("Lifecycle", "Invalid PID in file: '%s'", buf);
        return;
    }

    if (monitoredPID_ != pid) {
        LOG_INFO("Lifecycle", "Monitoring new PID=%d (was %d)", pid, monitoredPID_);
        monitoredPID_ = pid;
    }

    int result = kill(pid, 0);
    int err = errno;

    if (result == 0 || err == EPERM) {
        if (!appWasAlive_) {
            LOG_INFO("Lifecycle", "App now alive PID=%d", pid);
            appWasAlive_ = true;
        }
    } else {
        if (appWasAlive_) {
            LOG_WARN(
                "Lifecycle",
                "*** APP DIED PID=%d errno=%d(%s) — switching output ***",
                pid,
                err,
                strerror(err)
            );
            appWasAlive_ = false;
            monitoredPID_ = 0;

            if (unlink(kViPERPIDFile) != 0) {
                LOG_WARN(
                    "Lifecycle",
                    "unlink(%s) failed errno=%d(%s) — truncating instead",
                    kViPERPIDFile,
                    errno,
                    strerror(errno)
                );
                int tfd = open(kViPERPIDFile, O_WRONLY | O_TRUNC);
                if (tfd >= 0) close(tfd);
            }

            if (onAppGone_) onAppGone_();
            switchToNextOutput();
        }
    }
}

void AppLifecycleMonitor::switchToNextOutput() {
    LOG_INFO("Lifecycle", "Looking for SwitchAudioSource...");

    const char *paths[] = {
        "/usr/local/bin/SwitchAudioSource", "/opt/homebrew/bin/SwitchAudioSource", nullptr
    };

    for (int i = 0; paths[i]; i++) {
        struct stat st;
        if (stat(paths[i], &st) == 0) {
            LOG_INFO("Lifecycle", "Found at %s — executing -n", paths[i]);

            char cmd[256];
            snprintf(cmd, sizeof(cmd), "%s -n 2>&1", paths[i]);

            FILE *pipe = popen(cmd, "r");
            if (pipe) {
                char result[256] = {0};
                fgets(result, sizeof(result), pipe);
                int status = pclose(pipe);

                size_t len = strlen(result);
                if (len > 0 && result[len - 1] == '\n') {
                    result[len - 1] = '\0';
                }

                LOG_INFO(
                    "Lifecycle",
                    "SwitchAudioSource result: \"%s\" (exit=%d)",
                    result,
                    status
                );
                return;
            } else {
                LOG_ERROR(
                    "Lifecycle",
                    "popen(%s) failed errno=%d(%s)",
                    paths[i],
                    errno,
                    strerror(errno)
                );
            }
        } else {
            LOG_DEBUG("Lifecycle", "Not found at %s", paths[i]);
        }
    }

    LOG_ERROR("Lifecycle", "SwitchAudioSource not found — user must switch manually");
}
