#include "expression.h"

#include "lib/code_gen.h"
#include "compiler_util.h"
#include "object.h"
#include "scope.h"

static inline bool object_sameRegister(const Object* a, const Object* b) {
    return a->type == OBJECT_TYPE_REGISTER && b->type == OBJECT_TYPE_REGISTER &&
        a->value.symbol->index == b->value.symbol->index;
}

static inline bool isExpressionOperationLegal(const ExpOp eop, const ObjectType targetType) {
    if (ExpOp_isArithmetic(eop) && !ObjectType_isNumber(targetType)) {
        if (eop == OP_ADD && targetType == OBJECT_TYPE_STR) {
            // String concatenation is legal
        } else {
            yyerrorf("運算符號『%s』不適用於『%s』之屬\n", expOp2str[eop], objectType2str[targetType]);
            return false;
        }
    }
    if (ExpOp_isBooleanOnly(eop) && targetType != OBJECT_TYPE_BOOL) {
        yyerrorf("運算符號『%s』不適用於『%s』之屬\n", expOp2str[eop], objectType2str[targetType]);
        return false;
    }
    if (eop == OP_MOD && !ObjectType_isInteger(targetType)) {
        yyerrorf("運算符號『%s』不適用於『%s』之屬\n", expOp2str[eop], objectType2str[targetType]);
        return false;
    }
    return true;
}

Object code_expression(const ExpOp eop, const bool opLeft, Object* a, Object* b,
                       const YYLTYPE* aLoc, const YYLTYPE* bLoc) {
    ObjectType aValueType = object_getValueType(a), bValueType = object_getValueType(b);

    const ObjectType targetType = object_getPromotedType(aValueType, bValueType);

    if (!isExpressionOperationLegal(eop, targetType))
        goto FAILED;

    // 比較/邏輯運算結果為布林，其餘為提升後型別
    const ObjectType resultType = ExpOp_isOutputLogic(eop) ? OBJECT_TYPE_BOOL : targetType;

    // opLeft（以）為真：左 = a、右 = b；為假（於）：左 = b、右 = a
    Object* L = opLeft ? a : b;
    Object* R = opLeft ? b : a;

    compilerLog("exp %s %s %s -> reg<%s>\n",
                object_print(L), opDebugNames[eop], object_print(R), objectType2str[resultType]);

    // 載入兩側運算元（並升級到 targetType），先左後右以維持暫存器編號順序
    char cacheL[MAX_NAME_LENGTH], cacheR[MAX_NAME_LENGTH];
    Object regL = object_loadRegAndPromote(L, targetType, cacheL, MAX_NAME_LENGTH);
    if (regL.type == OBJECT_TYPE_UNDEFINED) goto FAILED;
    Object regR = object_loadRegAndPromote(R, targetType, cacheR, MAX_NAME_LENGTH);
    if (regR.type == OBJECT_TYPE_UNDEFINED) {
        if (L->type == OBJECT_TYPE_SYMBOL) object_free(&regL);
        goto FAILED;
    }

    const SymbolData resultReg = object_createRegisterSymbol(resultType);

    if (targetType == OBJECT_TYPE_STR && eop == OP_ADD) {
        // 字串相加 → runtime 連接
        buffPrintln(&ctx->code, "%%reg%s = call ptr @wy_rt_str_concat(ptr %s, ptr %s)",
                    resultReg.name, cacheL, cacheR);
    } else {
        const char* opType = ObjectType_isFloat(targetType) ? opIRFloatNames[eop] : opIRIntNames[eop];
        const char* llvmTypeName = objectType2llvmType[targetType];
        buffPrintln(&ctx->code, "%%reg%s = %s %s %s, %s",
                    resultReg.name, opType, llvmTypeName, cacheL, cacheR);
    }

    if (L->type == OBJECT_TYPE_SYMBOL) object_free(&regL);
    if (R->type == OBJECT_TYPE_SYMBOL) object_free(&regR);

    if (!object_sameRegister(a, b)) object_free(a);
    object_free(b);
    return (Object){OBJECT_TYPE_REGISTER, .value.symbol = cloneStruct(SymbolData, &resultReg)};

FAILED:
    if (!object_sameRegister(a, b)) object_free(a);
    object_free(b);
    return (Object){.type = OBJECT_TYPE_UNDEFINED, .value = {}};
}

Object code_expressionMod(ExpOp dop, ExpOp eop, bool op_left, Object* a, Object* b,
                          YYLTYPE* dopLoc, YYLTYPE* eopLoc) {
    if (dop != OP_DIV) {
        yyerrorf("欲問所餘，必先用除\n");
        goto FAILED;
    }
    return code_expression(eop, op_left, a, b, dopLoc, eopLoc);

FAILED:
    if (!object_sameRegister(a, b)) object_free(a);
    object_free(b);
    return (Object){.type = OBJECT_TYPE_UNDEFINED, .value = {}};
}

Object code_expressionChain(ExpOp eop, bool op_left, Object* a, Object* b,
                            YYLTYPE* aLoc, YYLTYPE* bLoc) {
    return code_expression(eop, op_left, a, b, aLoc, bLoc);
}

Object code_expressionChainMod(ExpOp dop, ExpOp eop, bool op_left, Object* a, Object* b,
                               YYLTYPE* dopLoc, YYLTYPE* eopLoc) {
    if (dop != OP_DIV) {
        yyerrorf("欲問所餘，必先用除\n");
        object_free(a);
        object_free(b);
        return (Object){.type = OBJECT_TYPE_UNDEFINED, .value = {}};
    }
    return code_expressionChain(eop, op_left, a, b, dopLoc, eopLoc);
}