#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <commctrl.h>
#include <shellapi.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

extern uint64_t blood_ui_post_event(uint64_t, uint64_t, uint64_t, int64_t, int64_t);

// Only the worker and the window thread share the completion batch. It outlives
// the HWND and is freed after the worker joins. Never call Blood under its lock.
typedef struct {
    uint32_t kind, mods;
    int32_t a, b;
    uint64_t time;
} Event;
_Static_assert(sizeof(Event) == 24, "ui.engine.HostEvent ABI");

typedef struct {
    LONG monitor_x, monitor_y, x, y;
} Position;

typedef struct {
    HWND hwnd;
    uint64_t host, live;
    void (*tick)(uint64_t);
    UINT_PTR timer;
    ULONGLONG last_tick;
    HDROP drop;
    UINT drop_event;
    Position restore, last;
    SIZE size;
    BOOL moving, placed, normal;
    SRWLOCK lock;
    Event batch[64];
    unsigned count;
    BOOL notified;
} Window;

static const WCHAR key[] = L"Software\\Vampy";

static BOOL load(const WCHAR *name, void *out, DWORD len) {
    DWORD bytes = len;
    return RegGetValueW(HKEY_CURRENT_USER, key, name, RRF_RT_REG_BINARY,
                        NULL, out, &bytes) == ERROR_SUCCESS && bytes == len;
}

static LONG clamp(LONG value, LONG lo, LONG hi) {
    return value < lo || hi < lo ? lo : value > hi ? hi : value;
}

// Preserve the last normal client size (logical pixels) even if closed
// maximized, minimized or in Blood UI's borderless fullscreen mode.
static void remember(Window *w) {
    HWND h = w->hwnd;
    if (!h || IsZoomed(h) || IsIconic(h) || !(GetWindowLongW(h, GWL_STYLE) & WS_THICKFRAME)) return;
    RECT r, client;
    MONITORINFO mi = { .cbSize = sizeof(mi) };
    UINT dpi = GetDpiForWindow(h);
    if (!dpi || !GetClientRect(h, &client) || !GetWindowRect(h, &r) ||
        !GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi) ||
        client.right <= 0 || client.bottom <= 0) return;
    w->last = (Position){ mi.rcMonitor.left, mi.rcMonitor.top,
        MulDiv(r.left - mi.rcWork.left, 96, dpi), MulDiv(r.top - mi.rcWork.top, 96, dpi) };
    w->size = (SIZE){ MulDiv(client.right, 96, dpi), MulDiv(client.bottom, 96, dpi) };
    w->normal = TRUE;
}

static void end_drag(Window *w) {
    w->moving = FALSE;
    if (w->timer) KillTimer(w->hwnd, w->timer);
    w->timer = 0;
}

static void drag_tick(Window *w) {
    ULONGLONG now = GetTickCount64();
    if (w->moving && w->live && now - w->last_tick >= 12) {
        w->last_tick = now;
        w->tick(w->live);
    }
}

static LRESULT CALLBACK window_proc(HWND h, UINT msg, WPARAM wp, LPARAM lp,
                                    UINT_PTR token, DWORD_PTR data) {
    Window *w = (Window *)data;
    switch (msg) {
    case WM_ENTERSIZEMOVE:
        w->moving = TRUE;
        if (!w->timer) w->timer = SetTimer(h, token, 15, NULL);
        break;
    case WM_TIMER:
        if (w->timer && wp == w->timer) {
            drag_tick(w);
            return 0;
        }
        break;
    // WM_TIMER is low priority and can starve during continuous input.
    case WM_MOVING:
    case WM_SIZING:
        drag_tick(w);
        break;
    case WM_EXITSIZEMOVE:
        end_drag(w);
        break;
    case WM_WINDOWPOSCHANGED:
        remember(w);
        break;
    case WM_DROPFILES:
        if (!w->drop && blood_ui_post_event(w->host, w->drop_event, 0, 0, 0))
            w->drop = (HDROP)wp;
        else
            DragFinish((HDROP)wp);
        return 0;
    case WM_NCDESTROY:
        end_drag(w);
        RemoveWindowSubclass(h, window_proc, token);
        w->hwnd = NULL;
        break;
    }
    return DefSubclassProc(h, msg, wp, lp);
}

Window *vampy_window_open(HWND hwnd, uint64_t host, UINT drop_event) {
    if (!hwnd) return NULL;
    Window *w = calloc(1, sizeof(*w));
    if (!w) return NULL;
    w->hwnd = hwnd;
    w->host = host;
    w->drop_event = drop_event;
    InitializeSRWLock(&w->lock);
    if (!SetWindowSubclass(hwnd, window_proc, (UINT_PTR)w, (DWORD_PTR)w)) {
        free(w);
        return NULL;
    }
    DragAcceptFiles(hwnd, TRUE);
    return w;
}

// Move the hidden window onto its destination *before* font measurement.
// Windows delivers WM_DPICHANGED synchronously. Reapply the offset only after
// the host has sized the client and clamped its outer frame to the work area.
uint64_t vampy_window_restore(Window *w, int size, int position) {
    if (!w) return 0;
    Position p;
    if (position && load(L"Position", &p, sizeof(p)) &&
        p.x >= -65536 && p.x <= 65536 && p.y >= -65536 && p.y <= 65536) {
        POINT pt = {p.monitor_x, p.monitor_y};
        MONITORINFO mi = { .cbSize = sizeof(mi) };
        HMONITOR target = MonitorFromPoint(pt, MONITOR_DEFAULTTONEAREST);
        if (GetMonitorInfoW(target, &mi)) {
            RECT r = mi.rcWork;
            if (target == MonitorFromWindow(w->hwnd, MONITOR_DEFAULTTONEAREST) ||
                SetWindowPos(w->hwnd, NULL, r.left, r.top, min(800, r.right-r.left),
                             min(500, r.bottom-r.top), SWP_NOZORDER | SWP_NOACTIVATE)) {
                w->restore = p;
                w->placed = TRUE;
            }
        }
    }
    SIZE s;
    if (size && load(L"ClientSize", &s, sizeof(s)) &&
        s.cx >= 360 && s.cx <= 16384 && s.cy >= 160 && s.cy <= 16384)
        return ((uint64_t)s.cy << 32) | (uint32_t)s.cx;
    return 0;
}

// Another Vampy window whose corner is already here.
typedef struct { HWND self; POINT at; BOOL found; } Stack;

static BOOL CALLBACK stacked(HWND h, LPARAM data) {
    Stack *s = (Stack *)data;
    WCHAR mine[64], other[64];
    RECT r;
    if (h == s->self || !IsWindowVisible(h) || IsIconic(h) || !GetWindowRect(h, &r) ||
        r.left != s->at.x || r.top != s->at.y) return TRUE;
    if (!GetClassNameW(s->self, mine, 64) || !GetClassNameW(h, other, 64) || wcscmp(mine, other)) return TRUE;
    s->found = TRUE;
    return FALSE;
}

void vampy_window_place(Window *w) {
    if (!w || !w->hwnd) return;
    HWND h = w->hwnd;
    RECT r;
    MONITORINFO mi = { .cbSize = sizeof(mi) };
    UINT dpi = GetDpiForWindow(h);
    if (w->placed && dpi && GetWindowRect(h, &r) &&
        GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi)) {
        RECT work = mi.rcWork;
        LONG x = clamp(work.left + MulDiv(w->restore.x, dpi, 96),
                       work.left, work.right - (r.right - r.left));
        LONG y = clamp(work.top + MulDiv(w->restore.y, dpi, 96),
                       work.top, work.bottom - (r.bottom - r.top));
        // Step down and right so a second window does not hide the first.
        for (int i = 0; i < 16; i++) {
            Stack s = { h, { x, y }, FALSE };
            EnumWindows(stacked, (LPARAM)&s);
            if (!s.found) break;
            x = clamp(x + MulDiv(28, dpi, 96), work.left, work.right - (r.right - r.left));
            y = clamp(y + MulDiv(28, dpi, 96), work.top, work.bottom - (r.bottom - r.top));
        }
        SetWindowPos(h, NULL, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        // Supersede any resize queued by the initial cross-monitor move.
        // The host's programmatic set_logical_size suppresses its WM_SIZE.
        RECT client;
        if (GetClientRect(h, &client) && client.right && client.bottom)
            SendMessageW(h, WM_SIZE, SIZE_RESTORED, MAKELPARAM(client.right, client.bottom));
    }
    remember(w);
}

void vampy_window_start(Window *w, uint64_t id, void (*tick)(uint64_t)) {
    if (!w) return;
    w->tick = tick;
    w->live = id;
}

void vampy_window_save(Window *w, int size, int position) {
    if (!w) return;
    w->live = 0;
    remember(w);
    if (!w->normal) return;
    if (size) RegSetKeyValueW(HKEY_CURRENT_USER, key, L"ClientSize", REG_BINARY, &w->size, sizeof(w->size));
    if (position) RegSetKeyValueW(HKEY_CURRENT_USER, key, L"Position", REG_BINARY, &w->last, sizeof(w->last));
}

void vampy_window_close(Window *w) {
    if (!w) return;
    if (w->hwnd) {
        w->live = 0;
        end_drag(w);
        DragAcceptFiles(w->hwnd, FALSE);
        if (!RemoveWindowSubclass(w->hwnd, window_proc, (UINT_PTR)w)) return;
    }
    if (w->drop) DragFinish(w->drop);
    free(w);
}

HDROP vampy_window_drop(Window *w) {
    HDROP drop = w->drop;
    w->drop = NULL;
    return drop;
}

// One outstanding host wake per batch, even if the modal loop consumes
// thousands of completions before the host can deliver that wake.
int vampy_window_queue(Window *w, uint32_t kind, uint32_t mods, int32_t a, int32_t b) {
    int result = 0;
    AcquireSRWLockExclusive(&w->lock);
    if (w->count < 64) {
        w->batch[w->count++] = (Event){kind, mods, a, b, 0};
        result = w->notified ? 1 : 2;
        w->notified = TRUE;
    }
    ReleaseSRWLockExclusive(&w->lock);
    return result;
}

uint64_t vampy_window_drain(Window *w, Event *events, size_t cap, int acknowledge) {
    if (!w || cap < 64) return 0;
    AcquireSRWLockExclusive(&w->lock);
    unsigned n = w->count;
    memcpy(events, w->batch, n * sizeof(Event));
    w->count = 0;
    if (acknowledge) w->notified = FALSE;
    ReleaseSRWLockExclusive(&w->lock);
    return n;
}
