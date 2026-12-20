#include "qln_markdown.h"
#include <pthread.h>
#include <string.h>
#include "cmark-gfm.h"
#include "cmark-gfm-core-extensions.h"

static pthread_once_t registered = PTHREAD_ONCE_INIT;
static void register_extensions(void) { cmark_gfm_core_extensions_ensure_registered(); }

char *qln_markdown_to_html(const char *text) {
    pthread_once(&registered, register_extensions);

    // Raw HTML is kept (notebooks use <img>, <br>, <div>...); "tagfilter"
    // neutralises <script>, <style>, <iframe> etc., and the page's
    // Content-Security-Policy blocks scripts and network access anyway.
    int options = CMARK_OPT_UNSAFE | CMARK_OPT_FOOTNOTES;
    cmark_parser *parser = cmark_parser_new(options);
    const char *names[] = { "table", "strikethrough", "autolink", "tasklist", "tagfilter" };
    for (size_t i = 0; i < sizeof names / sizeof *names; i++) {
        cmark_syntax_extension *ext = cmark_find_syntax_extension(names[i]);
        if (ext) cmark_parser_attach_syntax_extension(parser, ext);
    }
    cmark_parser_feed(parser, text, strlen(text));
    cmark_node *doc = cmark_parser_finish(parser);
    char *html = cmark_render_html(doc, options, cmark_parser_get_syntax_extensions(parser));
    cmark_node_free(doc);
    cmark_parser_free(parser);
    return html;
}
