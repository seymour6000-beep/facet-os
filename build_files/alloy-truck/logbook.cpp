// Alloy's logbook for American Truck Simulator and Euro Truck Simulator 2 (3.1).
//
// A small add-on the game loads from its own plugins folder, through SCS Software's official
// telemetry kit (scs/, with its license). It does one thing: when you deliver a job, it adds
// one line of JSON to a file. It never changes the game, never reads anything else and never
// touches the network. Settings are none: Alloy puts the file there and takes it away again
// (system_files/usr/libexec/facet/truck.py).
//
// The file: ~/.local/share/alloy/truck/trips.jsonl. The Windows version (for the game under
// Proton) doesn't know your home folder, so it writes alloy-trips.jsonl next to itself and
// truck.py collects it.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "scs/scssdk_telemetry.h"
#ifdef _WIN32
#include <windows.h>
#define SHARED_FN extern "C" __declspec(dllexport)
#else
#include <sys/stat.h>
#define SHARED_FN extern "C" __attribute__((visibility("default")))
#endif

namespace {
scs_log_t say = nullptr;
char game[24] = "";

struct Job { char from[96], to[96], from_company[96], to_company[96], cargo[96]; float mass; unsigned long long income; };
Job job = {};
double driven = 0, burned = 0;              // km and litres since this job began, as we saw them
float last_odo = -1, last_fuel = -1;

void keep(char *into, size_t n, const char *s) {
    snprintf(into, n, "%s", s ? s : "");
    // never half a letter at the end
    size_t l = strlen(into);
    if (s && strlen(s) > l) { while (l > 0 && (into[l - 1] & 0xC0) == 0x80) l--; if (l > 0 && (into[l - 1] & 0x80)) l--; into[l] = 0; }
}
void quote(char *out, size_t n, const char *s) {
    size_t o = 0;
    out[o++] = '"';
    for (; *s && o + 8 < n; s++) {
        unsigned char c = (unsigned char)*s;
        if (c == '"' || c == '\\') { out[o++] = '\\'; out[o++] = (char)c; }
        else if (c < 0x20) o += (size_t)snprintf(out + o, n - o, "\\u%04x", c);
        else out[o++] = (char)c;
    }
    out[o++] = '"';
    out[o] = 0;
}
double number(const scs_value_t &v) {
    switch (v.type) {
        case SCS_VALUE_TYPE_bool: return v.value_bool.value ? 1 : 0;
        case SCS_VALUE_TYPE_s32: return v.value_s32.value;
        case SCS_VALUE_TYPE_u32: return v.value_u32.value;
        case SCS_VALUE_TYPE_s64: return (double)v.value_s64.value;
        case SCS_VALUE_TYPE_u64: return (double)v.value_u64.value;
        case SCS_VALUE_TYPE_float: return v.value_float.value;
        case SCS_VALUE_TYPE_double: return v.value_double.value;
        default: return 0;
    }
}
bool path(char *out, size_t n) {
#ifdef _WIN32
    HMODULE self = nullptr;
    if (!GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCSTR)&path, &self)) return false;
    DWORD l = GetModuleFileNameA(self, out, (DWORD)n);
    if (l == 0 || l >= n) return false;
    char *cut = strrchr(out, '\\');
    if (!cut || (size_t)(cut - out) + 20 >= n) return false;
    strcpy(cut + 1, "alloy-trips.jsonl");
    return true;
#else
    const char *home = getenv("HOME");
    if (!home || home[0] != '/') return false;
    static const char *const parts[] = {"/.local", "/.local/share", "/.local/share/alloy", "/.local/share/alloy/truck"};
    for (const char *p : parts) { if (snprintf(out, n, "%s%s", home, p) >= (int)n) return false; mkdir(out, 0755); }
    return snprintf(out, n, "%s/.local/share/alloy/truck/trips.jsonl", home) < (int)n;
#endif
}

void delivered(const scs_named_value_t *a) {
    double revenue = (double)job.income, xp = 0, damage = 0, km = 0, minutes = 0;
    for (; a && a->name; a++) {
        if (!strcmp(a->name, "revenue")) revenue = number(a->value);
        else if (!strcmp(a->name, "earned.xp")) xp = number(a->value);
        else if (!strcmp(a->name, "cargo.damage")) damage = number(a->value);
        else if (!strcmp(a->name, "distance.km")) km = number(a->value);
        else if (!strcmp(a->name, "delivery.time")) minutes = number(a->value);
    }
    char f[220], t[220], fc[220], tc[220], c[220], g[60], file[1100], line[2400];
    quote(f, sizeof f, job.from); quote(t, sizeof t, job.to); quote(fc, sizeof fc, job.from_company); quote(tc, sizeof tc, job.to_company); quote(c, sizeof c, job.cargo); quote(g, sizeof g, game);
    // whole numbers only: a game that set another language can turn 1.5 into 1,5
    int l = snprintf(line, sizeof line,
        "{\"v\":1,\"game\":%s,\"when\":%lld,\"from\":%s,\"to\":%s,\"fromCompany\":%s,\"toCompany\":%s,\"cargo\":%s,\"kg\":%lld,\"pay\":%lld,\"xp\":%lld,\"damage\":%lld,\"km\":%lld,\"minutes\":%lld,\"drivenM\":%lld,\"burnedMl\":%lld}\n",
        g, (long long)time(nullptr), f, t, fc, tc, c, (long long)job.mass, (long long)revenue, (long long)xp, (long long)(damage * 1000 + 0.5), (long long)km, (long long)minutes, (long long)(driven * 1000), (long long)(burned * 1000));
    bool ok = false;
    if (l > 0 && l < (int)sizeof line && path(file, sizeof file)) {
        FILE *o = fopen(file, "ab");
        if (o) { ok = fwrite(line, 1, (size_t)l, o) == (size_t)l; ok = fclose(o) == 0 && ok; }
    }
    if (say) say(ok ? SCS_LOG_TYPE_message : SCS_LOG_TYPE_error, ok ? "alloy logbook: delivery written down" : "alloy logbook: couldn't write the delivery down");
    driven = burned = 0;
}

SCSAPI_VOID on_event(const scs_event_t event, const void *const info, const scs_context_t) {
    if (!info) return;
    if (event == SCS_TELEMETRY_EVENT_configuration) {
        const scs_telemetry_configuration_t *c = static_cast<const scs_telemetry_configuration_t *>(info);
        if (!c->id || strcmp(c->id, "job")) return;
        Job j = {};
        for (const scs_named_value_t *a = c->attributes; a && a->name; a++) {
            const char *s = a->value.type == SCS_VALUE_TYPE_string ? a->value.value_string.value : nullptr;
            if (!strcmp(a->name, "source.city")) keep(j.from, sizeof j.from, s);
            else if (!strcmp(a->name, "destination.city")) keep(j.to, sizeof j.to, s);
            else if (!strcmp(a->name, "source.company")) keep(j.from_company, sizeof j.from_company, s);
            else if (!strcmp(a->name, "destination.company")) keep(j.to_company, sizeof j.to_company, s);
            else if (!strcmp(a->name, "cargo")) keep(j.cargo, sizeof j.cargo, s);
            else if (!strcmp(a->name, "cargo.mass")) j.mass = (float)number(a->value);
            else if (!strcmp(a->name, "income")) j.income = (unsigned long long)number(a->value);
        }
        // no job any more: keep the last one, the delivery may be told after this
        if (!j.to[0] && !j.cargo[0]) return;
        // the same job again (the trailer was loaded, or the save was opened): go on counting
        if (strcmp(j.from, job.from) || strcmp(j.to, job.to) || strcmp(j.cargo, job.cargo) || strcmp(j.to_company, job.to_company)) driven = burned = 0;
        job = j;
    } else if (event == SCS_TELEMETRY_EVENT_gameplay) {
        const scs_telemetry_gameplay_event_t *g = static_cast<const scs_telemetry_gameplay_event_t *>(info);
        if (!g->id) return;
        if (!strcmp(g->id, "job.delivered")) delivered(g->attributes);
        else if (!strcmp(g->id, "job.cancelled")) driven = burned = 0;
    }
}
// Small steps only: another truck, a tow or a full tank isn't driving.
SCSAPI_VOID on_odometer(const scs_string_t, const scs_u32_t, const scs_value_t *const v, const scs_context_t) {
    if (!v || v->type != SCS_VALUE_TYPE_float) return;
    float n = v->value_float.value, d = n - last_odo;
    if (last_odo >= 0 && d > 0 && d < 2) driven += d;
    last_odo = n;
}
SCSAPI_VOID on_fuel(const scs_string_t, const scs_u32_t, const scs_value_t *const v, const scs_context_t) {
    if (!v || v->type != SCS_VALUE_TYPE_float) return;
    float n = v->value_float.value, d = last_fuel - n;
    if (last_fuel >= 0 && d > 0 && d < 2) burned += d;
    last_fuel = n;
}
}  // namespace

SHARED_FN SCSAPI_RESULT scs_telemetry_init(const scs_u32_t version, const scs_telemetry_init_params_t *const params) {
    // job.delivered came with 1.01 of the kit's interface
    if (version != SCS_TELEMETRY_VERSION_1_01 || !params) return SCS_RESULT_unsupported;
    const scs_telemetry_init_params_v101_t *p = static_cast<const scs_telemetry_init_params_v101_t *>(params);
    say = p->common.log;
    keep(game, sizeof game, p->common.game_id);
    job = Job();
    driven = burned = 0;
    last_odo = last_fuel = -1;
    if (p->register_for_event(SCS_TELEMETRY_EVENT_configuration, on_event, nullptr) != SCS_RESULT_ok || p->register_for_event(SCS_TELEMETRY_EVENT_gameplay, on_event, nullptr) != SCS_RESULT_ok) {
        if (say) say(SCS_LOG_TYPE_error, "alloy logbook: this version of the game doesn't tell about deliveries");
        return SCS_RESULT_generic_error;
    }
    // (without these there's just no fuel figure)
    p->register_for_channel("truck.odometer", SCS_U32_NIL, SCS_VALUE_TYPE_float, SCS_TELEMETRY_CHANNEL_FLAG_none, on_odometer, nullptr);
    p->register_for_channel("truck.fuel.amount", SCS_U32_NIL, SCS_VALUE_TYPE_float, SCS_TELEMETRY_CHANNEL_FLAG_none, on_fuel, nullptr);
    if (say) say(SCS_LOG_TYPE_message, "alloy logbook: ready");
    return SCS_RESULT_ok;
}
SHARED_FN SCSAPI_VOID scs_telemetry_shutdown(void) { say = nullptr; }
