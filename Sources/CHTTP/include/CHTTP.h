#pragma once

#include <stdbool.h>
#include <stddef.h>

#if __has_include("../LocalEndpoint.h")
#include "../LocalEndpoint.h"
#else
#define PDFPAIR_BASE_URL "http://pdfpair.invalid/v1"
#endif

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
