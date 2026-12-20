#ifndef QLN_MARKDOWN_H
#define QLN_MARKDOWN_H
#include <stddef.h>

/// Renders GitHub-flavoured Markdown (a NUL-terminated UTF-8 string) to HTML with cmark-gfm.
/// Returns a malloc'd, NUL-terminated string; the caller frees it with free().
char *qln_markdown_to_html(const char *text);

#endif
