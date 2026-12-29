#pragma once

#include <stdbool.h>
#include <stddef.h>

typedef enum {
    PPHTTPFailed,
    PPHTTPComplete,
    PPHTTPCancelled,
    PPHTTPTimedOut,
    PPHTTPTooLarge
} PPHTTPResult;

typedef struct {
    PPHTTPResult result;
    long status;
    size_t length;
} PPHTTPResponse;

// All buffers and the cancellation check belong to the caller for this synchronous call.
PPHTTPResponse pp_http_post(const char *url, const char *authorization, const void *json,
                            size_t length, long idle_ms, void *output, size_t capacity,
                            bool (^cancelled)(void));
