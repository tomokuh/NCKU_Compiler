//
// Created by WavJaby on 2026/03/26.
//

#include "for.h"

#include <WJCL/string/wjcl_string.h>

#include "lib/code_gen.h"
#include "compiler_util.h"

bool code_forLoop(Object* src) {
    if (src->type == OBJECT_TYPE_UNDEFINED)
        goto FAILED;

    compilerLog("> (for loop, count: %s)\n", object_print(src));

    ScopeData* scope = scope_pushType(SCOPE_FOR_LOOP);
    const int id = scope->id;

    // 計數值升級到 I32 作為迴圈上界
    char count[MAX_NAME_LENGTH];
    Object regCount = object_loadRegAndPromote(src, OBJECT_TYPE_I32, count, MAX_NAME_LENGTH);
    if (regCount.type == OBJECT_TYPE_UNDEFINED) goto FAILED;
    scope->u.forLoop.symbol.type = OBJECT_TYPE_I32; // 計數器型別
    const char* ty = objectType2llvmType[OBJECT_TYPE_I32];

    buffPrintln(&ctx->code, "br label %%loop%d.entry", id);
    buffPrintlnS(&ctx->code, "loop%d.entry:", id);
    buffPrintln(&ctx->code, "br label %%loop%d.header", id);
    buffPrintlnS(&ctx->code, "loop%d.header:", id);
    buffPrintln(&ctx->code, "%%loop%d.i = phi %s [ 0, %%loop%d.entry ], [ %%loop%d.i.next, %%loop%d.update ]",
                id, ty, id, id, id);
    buffPrintln(&ctx->code, "%%loop%d.cond = icmp slt %s %%loop%d.i, %s", id, ty, id, count);
    buffPrintln(&ctx->code, "br i1 %%loop%d.cond, label %%loop%d.body, label %%loop%d.exit", id, id, id);
    buffPrintlnS(&ctx->code, "loop%d.body:", id);

    if (src->type == OBJECT_TYPE_SYMBOL) object_free(&regCount);
    object_free(src);
    return false;

FAILED:
    object_free(src);
    return true;
}

bool code_forLoopEnd(Object* obj) {
    const ScopeData* scope = scope_peek();
    const int id = scope->id;
    const char* ty = objectType2llvmType[scope->u.forLoop.symbol.type];

    buffPrintln(&ctx->code, "br label %%loop%d.update", id);
    buffPrintlnS(&ctx->code, "loop%d.update:", id);
    buffPrintln(&ctx->code, "%%loop%d.i.next = add nsw %s %%loop%d.i, 1", id, ty, id);
    buffPrintln(&ctx->code, "br label %%loop%d.header", id);
    buffPrintlnS(&ctx->code, "loop%d.exit:", id);

    scope_dump();
    compilerLog("< (for loop end)\n");
    return false;
}