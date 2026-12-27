#pragma once
// TortoiseCamera crash-safe rotating logger (MIT)

#include <windows.h>
#include <cstdio>
#include <cstdarg>
#include <cwchar>
#include <share.h>

namespace tc {

class Logger {
public:
    void Init(const wchar_t* wowDir) {
        if (!lockInit_) {
            InitializeCriticalSection(&lock_);
            lockInit_ = true;
        }
        EnterCriticalSection(&lock_);
        wchar_t logsDir[MAX_PATH] = {};
        swprintf_s(logsDir, L"%s\\Logs", wowDir);
        CreateDirectoryW(logsDir, nullptr);
        swprintf_s(logPath_, L"%s\\TortoiseCamera.log", logsDir);
        wchar_t prevPath[MAX_PATH] = {};
        swprintf_s(prevPath, L"%s\\TortoiseCamera.log.1", logsDir);
        MoveFileExW(logPath_, prevPath, MOVEFILE_REPLACE_EXISTING);
        ready_ = true;
        LeaveCriticalSection(&lock_);
    }

    void Shutdown() {
        if (lockInit_) {
            DeleteCriticalSection(&lock_);
            lockInit_ = false;
        }
        ready_ = false;
    }

    void Write(const char* fmt, ...) {
        if (!lockInit_ || !ready_) return;
        char buf[1024] = {};
        va_list ap;
        va_start(ap, fmt);
        vsnprintf(buf, sizeof(buf) - 1, fmt, ap);
        va_end(ap);

        SYSTEMTIME st = {};
        GetLocalTime(&st);

        EnterCriticalSection(&lock_);
        FILE* f = _wfsopen(logPath_, L"a", _SH_DENYNO);
        if (f) {
            fprintf(f, "[%02u:%02u:%02u.%03u] %s\n",
                st.wHour, st.wMinute, st.wSecond, st.wMilliseconds, buf);
            fclose(f);
        }
        LeaveCriticalSection(&lock_);
    }

private:
    CRITICAL_SECTION lock_ = {};
    bool lockInit_ = false;
    bool ready_ = false;
    wchar_t logPath_[MAX_PATH] = {};
};

} // namespace tc
