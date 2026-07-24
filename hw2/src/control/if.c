//
// Created by Wavjaby on 2026/3/26.
//

#include "if.h"

#include <WJCL/string/wjcl_string.h>

#include "lib/code_gen.h"
#include "compiler_util.h"
#include "scope.h"

inline bool code_if(Object* src) {
    compilerLog("> (if)\n");

    char cond[MAX_NAME_LENGTH];
    Object regCond = object_nameLiteralOrLoadReg(src, cond, MAX_NAME_LENGTH);
    if (regCond.type == OBJECT_TYPE_UNDEFINED) { object_free(src); return true; }

    ScopeData* scope = scope_pushType(SCOPE_IF_STMT);
    scope->u.ifInfo.elseifCount = 0;
    scope->u.ifInfo.containsElse = false;
    const int id = scope->id;

    buffPrintln(&ctx->code, "br i1 %s, label %%if%d.true, label %%if%d.false", cond, id, id);
    buffPrintlnS(&ctx->code, "if%d.true:", id);

    if (src->type == OBJECT_TYPE_SYMBOL) object_free(&regCond);
    object_free(src);
    return false;
}

inline bool code_elseIfLabel() {
    const ScopeData* scope = scope_peek();
    const int id = scope->id;
    const int n = scope->u.ifInfo.elseifCount;

    buffPrintln(&ctx->code, "br label %%if%d.endif", id);
    if (n == 0)
        buffPrintlnS(&ctx->code, "if%d.false:", id);
    else
        buffPrintlnS(&ctx->code, "if%d.elseif%d.false:", id, n - 1);
    return false;
}

inline bool code_elseIf(Object* src) {
    ScopeData* old = scope_peek();
    const int id = old->id;
    const int idx = old->u.ifInfo.elseifCount; // 此 elseif 的索引

    scope_dump();
    compilerLog("> (else if)\n");

    char cond[MAX_NAME_LENGTH];
    Object regCond = object_nameLiteralOrLoadReg(src, cond, MAX_NAME_LENGTH);
    if (regCond.type == OBJECT_TYPE_UNDEFINED) { object_free(src); return true; }

    ScopeData* scope = scope_pushId(SCOPE_IF_STMT, id);
    scope->u.ifInfo.elseifCount = idx + 1;
    scope->u.ifInfo.containsElse = false;

    buffPrintln(&ctx->code, "br i1 %s, label %%if%d.elseif%d.true, label %%if%d.elseif%d.false",
                cond, id, idx, id, idx);
    buffPrintlnS(&ctx->code, "if%d.elseif%d.true:", id, idx);

    if (src->type == OBJECT_TYPE_SYMBOL) object_free(&regCond);
    object_free(src);
    return false;
}

inline bool code_else() {
    const ScopeData* old = scope_peek();
    const int id = old->id;
    const int n = old->u.ifInfo.elseifCount;

    scope_dump();
    compilerLog("> (else)\n");

    ScopeData* scope = scope_pushId(SCOPE_IF_STMT, id);
    scope->u.ifInfo.elseifCount = n;
    scope->u.ifInfo.containsElse = true;

    buffPrintln(&ctx->code, "br label %%if%d.endif", id);
    if (n == 0)
        buffPrintlnS(&ctx->code, "if%d.false:", id);
    else
        buffPrintlnS(&ctx->code, "if%d.elseif%d.false:", id, n - 1);
    return false;
}

inline bool code_ifEnd() {
    const ScopeData* scope = scope_peek();
    const int id = scope->id;
    const int n = scope->u.ifInfo.elseifCount;
    const bool hasElse = scope->u.ifInfo.containsElse;

    if (hasElse) {
        buffPrintln(&ctx->code, "br label %%if%d.endif", id);
        scope_dump();
        buffPrintlnS(&ctx->code, "if%d.endif:", id);
    } else if (n == 0) {
        buffPrintln(&ctx->code, "br label %%if%d.false", id);
        scope_dump();
        buffPrintlnS(&ctx->code, "if%d.false:", id);
    } else {
        buffPrintln(&ctx->code, "br label %%if%d.endif", id);
        scope_dump();
        buffPrintlnS(&ctx->code, "if%d.elseif%d.false:", id, n - 1);
        buffPrintln(&ctx->code, "br label %%if%d.endif", id);
        buffPrintlnS(&ctx->code, "if%d.endif:", id);
    }
    compilerLog("< (if end)\n");
    return false;
}
