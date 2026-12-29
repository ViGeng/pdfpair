#include "CHTTP.h"
#include <curl/curl.h>
#include <dispatch/dispatch.h>
#include <string.h>
#include <time.h>

typedef struct {
    CURL *handle;
    PPHTTPResponse response;
    unsigned char *output;
    size_t capacity;
    bool (^cancelled)(void);
    uint64_t idle_ns;
    uint64_t last_activity;
    curl_off_t transferred;
} Transfer;

static int progress(void *context, curl_off_t download_total, curl_off_t downloaded,
                    curl_off_t upload_total, curl_off_t uploaded) {
    (void)download_total;
    (void)upload_total;
    Transfer *t = context;
    if (t->cancelled()) {
        t->response.result = PPHTTPCancelled;
        return 1;
    }
    uint64_t now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
    if (t->transferred != downloaded + uploaded) {
        t->transferred = downloaded + uploaded;
        t->last_activity = now;
    } else if (now - t->last_activity >= t->idle_ns) {
        t->response.result = PPHTTPTimedOut;
        return 1;
    }
    return 0;
}

static size_t receive_header(char *data, size_t size, size_t count, void *context) {
    (void)data;
    Transfer *t = context;
    t->last_activity = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
    if (curl_easy_getinfo(t->handle, CURLINFO_RESPONSE_CODE, &t->response.status) != CURLE_OK)
        return 0;
    // The client only parses bodies for these three statuses. Stop before any other body.
    long status = t->response.status;
    if (status > 200 && status != 400 && status != 422) {
        t->response.result = PPHTTPComplete;
        return 0;
    }
    return size * count;
}

static size_t receive_body(char *data, size_t size, size_t count, void *context) {
    Transfer *t = context;
    // libcurl supplies bytes with size equal to one, including for chunked replies.
    if (size != 1 || count > t->capacity - t->response.length) {
        t->response.result = PPHTTPTooLarge;
        return 0;
    }
    memcpy(t->output + t->response.length, data, count);
    t->response.length += count;
    return count;
}

PPHTTPResponse pp_http_post(const char *url, const char *authorization, const void *json,
                            size_t length, long idle_ms, void *output, size_t capacity,
                            bool (^cancelled)(void)) {
    static dispatch_once_t once;
    static CURLcode initialization;
    dispatch_once(&once, ^{
        initialization = curl_global_init(CURL_GLOBAL_DEFAULT);
    });
    Transfer t = {.output = output,
                  .capacity = capacity,
                  .cancelled = cancelled,
                  .idle_ns = (uint64_t)idle_ms * 1000000};
    if (initialization != CURLE_OK || !(t.handle = curl_easy_init()))
        return t.response;

    struct curl_slist *headers = curl_slist_append(NULL, "Content-Type: application/json");
    if (!headers)
        goto cleanup;
    if (authorization) {
        struct curl_slist *updated = curl_slist_append(headers, authorization);
        if (!updated)
            goto cleanup;
        headers = updated;
    }

#define SET(option, value)                                                                         \
    do {                                                                                           \
        if (curl_easy_setopt(t.handle, option, value) != CURLE_OK)                                 \
            goto cleanup;                                                                          \
    } while (0)
    SET(CURLOPT_URL, url);
    SET(CURLOPT_PROTOCOLS_STR, "http,https");
    SET(CURLOPT_PROXY, "");
    SET(CURLOPT_FOLLOWLOCATION, 0L);
    SET(CURLOPT_NOSIGNAL, 1L);
    SET(CURLOPT_TIMEOUT_MS, 120000L);
    SET(CURLOPT_CONNECTTIMEOUT_MS, idle_ms);
    SET(CURLOPT_HTTPHEADER, headers);
    SET(CURLOPT_POSTFIELDSIZE_LARGE, (curl_off_t)length);
    SET(CURLOPT_POSTFIELDS, json);
    SET(CURLOPT_HEADERFUNCTION, receive_header);
    SET(CURLOPT_HEADERDATA, &t);
    SET(CURLOPT_WRITEFUNCTION, receive_body);
    SET(CURLOPT_WRITEDATA, &t);
    SET(CURLOPT_XFERINFOFUNCTION, progress);
    SET(CURLOPT_XFERINFODATA, &t);
    SET(CURLOPT_NOPROGRESS, 0L);
#undef SET
    t.last_activity = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
    if (cancelled()) {
        t.response.result = PPHTTPCancelled;
        goto cleanup;
    }
    CURLcode outcome = curl_easy_perform(t.handle);
    if (outcome == CURLE_OK)
        t.response.result = PPHTTPComplete;
    else if (outcome == CURLE_OPERATION_TIMEDOUT)
        t.response.result = PPHTTPTimedOut;

cleanup:
    curl_easy_cleanup(t.handle);
    curl_slist_free_all(headers);
    return t.response;
}
