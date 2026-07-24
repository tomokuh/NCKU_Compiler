/* Definition section */
%code requires {
    # define YYLTYPE_IS_DECLARED 1
    # define YYLTYPE_IS_TRIVIAL 1
}

%{
    #include "compiler_util.h"
    #include "main.h"
    #include "expression.h"
    #include "value_data.h"
    #include "scope.h"
    #include "control/for.h"
    #include "control/if.h"
    #include "control/while.h"
    #include "control/function.h"
%}

%define parse.error custom
%locations

/* Variable or self-defined structure */
%union {
    ObjectType var_type;

    bool b_var;
    ScientificNotation n_var;
    char *s_var;

    Object obj_val;
    ValueData val_data;

    FuncCallInfo* func_call;

    bool exp_left;
    ExpOp exp_op;
}
/* Token — quick start 最小集合，實作各規則時依需要自行補充 */
%token COMMENT
%token HERE_ARE HERE_IS_A SAID NAME_IT
%token PRINT TO_CALL
%token RETURN

/* 賦值 / 取值 / 流程控制 / 函式 / 陣列關鍵字 */
%token PAST TOPIC SET ITS IS_THUS
%token ELSE ELSE_IF IF WHILE_TRUE FOR TIMES BREAK END
%token TO_PERFORM REQUIRE_ARGS FUNC_BEGIN FUNC_END_FOR FUNC_END CALL
%token LENGTH PUSH THOSE TAKE

%token <n_var> NUMBER_LIT
%token <b_var> BOOL_LIT
%token <var_type> VAR_TYPE VAR_TYPE_FUNC
%token <s_var> STR_LIT IDENT
%token <exp_op> EXP_MATH_OP EXP_MATH_MOD_OP EXP_LOGIC_OP EXP_BINARY_LOGIC_OP
%token <exp_left> EXP_PREPOSITION

/* %left 範例 — ValueStmt 實作時視衝突補充 */
%left INDEX

/* Nonterminal with return — 實作子規則時依需要自行補充 */
%type <val_data> CreateValueDataListStmt CallResultStmt
%type <obj_val> ValueOrExprStmt ExpressionChainStmt ExpressionStmt ValueStmt ValueLiteralStmt VariableStmt CondExprStmt

/* For Return — 用於已提供的 ReturnStmt，詳見 YACC_CHEATSHEET.md §優先序宣告 */
%nonassoc LOWER_THAN_EXPR
%nonassoc RETURN

/* Yacc will start at this nonterminal */
%start Program
%%
/* Grammar section */

/* Scope */
Program
    : GlobalScopeStmt
;

GlobalScopeStmt
    : BodyListStmt
;

/* Scope Body */
BodyListStmt
    : BodyListStmt BodyStmt
    |
;

BodyStmt
    : COMMENT STR_LIT
    | OperationStmt
    | ConditionStmt
    | FunctionStmt
    | BREAK { code_break(); }   /* 乃止 */
    | RETURN ValueOrExprStmt { code_return(&$<obj_val>2); }   /* 乃得「甲」 */
;

/* ===== Week 4：函式定義 =====
 * 吾有一術。名之曰「N」。欲行是術。必先得 K type。曰「p1」…。乃行是術曰。
 *   <body>  乃得 value。
 * 是謂「N」之術也。
 * 函式：func_define → func_defineAddParam* → func_defineBody → body → func_defineBodyEnd
 */
FunctionStmt
    : HERE_ARE NUMBER_LIT VAR_TYPE_FUNC NAME_IT IDENT
        { $<obj_val>$ = func_define(&$<n_var>2, $<s_var>5);
          if ($<obj_val>$.type == OBJECT_TYPE_UNDEFINED) YYABORT; }
      TO_PERFORM
      FuncParamDeclOpt
      FUNC_BEGIN { func_defineBody(); }
      BodyListStmt
      FUNC_END_FOR IDENT FUNC_END
        { func_defineBodyEnd(&$<obj_val>6, $<s_var>13); }
;

/* 必先得 K type。曰「p1」。曰「p2」…（type 由 VAR_TYPE 帶下，經 $0 傳給每個參數） */
FuncParamDeclOpt
    : /* empty：無參數 */
    | REQUIRE_ARGS NUMBER_LIT VAR_TYPE { $<var_type>$ = $<var_type>3; } FuncParamNameList
;
FuncParamNameList
    : SAID IDENT                   { if (func_defineAddParam($<var_type>0, $<s_var>2)) YYABORT; }
    | FuncParamNameList SAID IDENT { if (func_defineAddParam($<var_type>0, $<s_var>3)) YYABORT; }
;

/* Condition：if / 或若 / 若非、恆為是 while、為是…遍 for */
ConditionStmt
    : IfStmt
    | WhileStmt
    | ForStmt
;

IfStmt
    : IF CondExprStmt TOPIC { code_if(&$<obj_val>2); }
      BodyListStmt
      ElseIfListStmt
      ElseOptStmt
      END { code_ifEnd(); }
;

ElseIfListStmt
    : /* empty */
    | ElseIfListStmt ElseIfClauseStmt
;

ElseIfClauseStmt
    : ELSE_IF { code_elseIfLabel(); } CondExprStmt TOPIC { code_elseIf(&$<obj_val>3); } BodyListStmt
;

ElseOptStmt
    : /* empty */
    | ELSE { code_else(); } BodyListStmt
;

WhileStmt
    : WHILE_TRUE { code_whileLoopStart(); } BodyListStmt END { code_whileLoopEnd(NULL); }
;

ForStmt
    : FOR ValueStmt TIMES { code_forLoop(&$<obj_val>2); } BodyListStmt END { code_forLoopEnd(NULL); }
;

/* 條件運算式（產生布林暫存器）：中綴比較 / 夫 A B 二元邏輯 */
CondExprStmt
    : ValueStmt EXP_LOGIC_OP ValueStmt {
        $$ = code_expression($<exp_op>2, true, &$<obj_val>1, &$<obj_val>3, &@1, &@3);
        if ($$.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        ctx->last_result = $$;
      }
    | THOSE ValueStmt ValueStmt EXP_BINARY_LOGIC_OP {
        $$ = code_expression($<exp_op>4, true, &$<obj_val>2, &$<obj_val>3, &@2, &@3);
        if ($$.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        ctx->last_result = $$;
      }
;

/* TODO: 各種操作語句
 * 涵蓋變數宣告、命名、賦值、函式呼叫、陣列 push、印出、return。
 * 函式：object_ValueDataList*, code_createVariable, code_assign, code_stdoutPrint,
 *       code_arrayPush, code_return, code_returnValue,
 *       func_callInit, func_callArgAdd, func_call, func_takeAndCall
 * 注意：函式呼叫分前置（施）與後置（以施）兩種；mid-rule action 用 $0 傳遞中間值；
 *       呼叫結果後可接命名、return、print 或省略
 */
OperationStmt
    : CreateValueDataListStmt VariableDefineStmt {
        /* 宣告（單值/多值）+ 命名（單名/多名）；值與預設值已備於容器 */
        object_ValueDataListFree(&$<val_data>1);
      }
    | CreateValueDataListStmt PRINT {
        /* 宣告值列 + 書之：吾有兩言。曰「「…」」。曰「甲」。書之。 */
        code_stdoutPrint(&$<val_data>1, true);
        object_ValueDataListFree(&$<val_data>1);
      }
    | ExpressionChainStmt NAME_IT IDENT {
        /* 運算結果命名：加「甲」於「乙」。名之曰「和」。 */
        ValueData vd;
        object_ValueDataListCreate(object_getValueType(&ctx->last_result), NULL, &vd);
        object_ValueDataListAdd(&vd, &ctx->last_result, &@3);
        code_createVariable(&vd, $<s_var>3);
        object_ValueDataListFree(&vd);
      }
    | ExpressionChainStmt {
        /* 單獨運算式：結果留在 ctx->last_result，供其後「其」引用 */
      }
    | AssignStmt
    | PushStmt
    | ArrayDispStmt
    | CallResultStmt VariableDefineStmt {
        /* 施…。名之曰「x」 / 取K以施…。名之曰「x」 */
        object_ValueDataListFree(&$<val_data>1);
      }
    | CallResultStmt PRINT {
        /* 施…。書之 */
        code_stdoutPrint(&$<val_data>1, true);
        object_ValueDataListFree(&$<val_data>1);
      }
    | CallResultStmt RETURN {
        /* 取K以施…。乃得矣（回傳值列結果） */
        code_returnValue(&$<val_data>1);
      }
    | CallResultStmt {
        /* 獨立呼叫：設 last_result 供其後「其」引用 */
        if ($<val_data>1.valueList.length > 0)
            ctx->last_result = *(Object*)$<val_data>1.valueList.head->next->value;
      }
;

/* 函式呼叫結果（產生回傳值 ValueData）。前置 施「N」於v…；後置 取K以施「N」（取自前面的值列或運算式結果） */
CallResultStmt
    : CALL VariableStmt
        { $<func_call>$ = func_callInit(&$<obj_val>2); if (!$<func_call>$) YYABORT; }
      PrefixArgList {
        ValueData ret; memset(&ret, 0, sizeof(ret));
        func_call($<func_call>3, &$<obj_val>2, &ret, &@1);
        $<val_data>$ = ret;
      }
    | CreateValueDataListStmt TAKE NUMBER_LIT TO_CALL IDENT {
        Object fn = scope_findSymbol($<s_var>5);
        if (fn.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        ValueData vd = $<val_data>1;
        if (func_takeAndCall(&$<n_var>3, &fn, &vd, &@5)) YYABORT;
        $<val_data>$ = vd;
      }
    | ExpressionChainStmt TAKE NUMBER_LIT TO_CALL IDENT {
        Object fn = scope_findSymbol($<s_var>5);
        if (fn.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        /* 把運算式結果（last_result）包成值列再取用 */
        ValueData vd;
        object_ValueDataListCreate(object_getValueType(&ctx->last_result), &$<n_var>3, &vd);
        object_ValueDataListAdd(&vd, &ctx->last_result, &@1);
        if (func_takeAndCall(&$<n_var>3, &fn, &vd, &@5)) YYABORT;
        $<val_data>$ = vd;
      }
;

/* 前置呼叫引數：於 v 於 v…（$0 取得 func_callInit 之 FuncCallInfo） */
PrefixArgList
    : EXP_PREPOSITION ValueStmt
        { if (func_callArgAdd($<func_call>0, &$<obj_val>2, &@2)) YYABORT; }
    | PrefixArgList EXP_PREPOSITION ValueStmt
        { if (func_callArgAdd($<func_call>0, &$<obj_val>3, &@3)) YYABORT; }
;

/* 充「X」以 V 以 V…：對陣列 push 多值（$0 取得上游陣列符號） */
PushStmt
    : PUSH VariableStmt PushTailStmt
;
PushTailStmt
    : EXP_PREPOSITION ValueStmt {
        YYLTYPE save = yylloc; yylloc = @2;
        code_arrayPush(&$<obj_val>0, &$<obj_val>2, &@2);
        yylloc = save;
      }
    | PushTailStmt EXP_PREPOSITION ValueStmt {
        YYLTYPE save = yylloc; yylloc = @3;
        code_arrayPush(&$<obj_val>0, &$<obj_val>3, &@3);
        yylloc = save;
      }
;

/* 夫「X」之長 / 夫「X」之「N」 作為獨立語句，接 書之 或 名之曰 */
ArrayDispStmt
    : THOSE ValueStmt PRINT {
        ValueData vd;
        object_ValueDataListCreate(object_getValueType(&$<obj_val>2), NULL, &vd);
        object_ValueDataListAdd(&vd, &$<obj_val>2, &@2);
        code_stdoutPrint(&vd, true);
        object_ValueDataListFree(&vd);
      }
    | THOSE ValueStmt NAME_IT IDENT {
        ValueData vd;
        object_ValueDataListCreate(object_getValueType(&$<obj_val>2), NULL, &vd);
        object_ValueDataListAdd(&vd, &$<obj_val>2, &@2);
        code_createVariable(&vd, $<s_var>4);
        object_ValueDataListFree(&vd);
      }
;

AssignStmt
    : PAST IDENT TOPIC SET ValueStmt IS_THUS {
        /* 昔之「X」者。今 <value> 是矣。 */
        Object dest = scope_findSymbol($<s_var>2);
        if (dest.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        /* 值來自運算式結果（其）時，set 位置對齊「昔之『X』」的 IDENT；
           值為變數/字面值則沿用 IS_THUS 當前位置 */
        if ($<obj_val>5.type == OBJECT_TYPE_REGISTER) yylloc = @2;
        code_assign(&dest, &$<obj_val>5);
      }
;

CreateValueDataListStmt
    : HERE_ARE NUMBER_LIT VAR_TYPE
        { object_ValueDataListCreate($<var_type>3, &$<n_var>2, &$<val_data>$); }  /* 先建容器 */
      SaidValueListStmt
        { $$ = $<val_data>4; object_ValueDataListAddDefaults(&$$, &@1); }         /* 補足零值 */
    | HERE_IS_A VAR_TYPE
        { object_ValueDataListCreate($<var_type>2, NULL, &$<val_data>$); }
      OptValueStmt
        { $$ = $<val_data>3; object_ValueDataListAddDefaults(&$$, &@1); }
;

/* 吾有…曰 v 曰 v…（以 $0 取得上游容器逐一加入） */
SaidValueListStmt
    : /* empty */
    | SaidValueListStmt SAID ValueOrExprStmt { object_ValueDataListAdd(&$<val_data>0, &$<obj_val>3, &@3); }
;

/* 有 <type> [value]（單值，無 曰） */
OptValueStmt
    : /* empty */
    | ValueOrExprStmt { object_ValueDataListAdd(&$<val_data>0, &$<obj_val>1, &@1); }
;

/* 名之曰「甲」曰「乙」曰「丙」：每個名字從上游容器（$0）取一值建變數 */
VariableDefineStmt
    : NAME_IT IDENT                  { code_createVariable(&$<val_data>0, $<s_var>2); }
    | VariableDefineStmt SAID IDENT  { code_createVariable(&$<val_data>0, $<s_var>3); }
;

ValueOrExprStmt
    : ValueStmt      { $$ = $<obj_val>1; }
    | ExpressionStmt { $$ = $<obj_val>1; }
;

/* Expressions */
ExpressionChainStmt
    : ExpressionStmt                     { $$ = $<obj_val>1; }
    | ExpressionChainStmt ExpressionStmt { $$ = $<obj_val>2; }
;

ExpressionStmt
    : EXP_MATH_OP ValueStmt EXP_PREPOSITION ValueStmt {
        /* 加「甲」於「乙」：以=左 a，於=左 b */
        $$ = code_expression($<exp_op>1, $<exp_left>3, &$<obj_val>2, &$<obj_val>4, &@2, &@4);
        if ($$.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        ctx->last_result = $$;
      }
    | EXP_MATH_OP ValueStmt EXP_PREPOSITION ValueStmt EXP_MATH_MOD_OP {
        /* 除「甲」以「乙」。所餘幾何。 */
        $$ = code_expressionMod($<exp_op>1, $<exp_op>5, $<exp_left>3, &$<obj_val>2, &$<obj_val>4, &@1, &@5);
        if ($$.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        ctx->last_result = $$;
      }
;

/* Value */
ValueStmt
    : ValueLiteralStmt { $$ = $<obj_val>1; }
    | VariableStmt     { $$ = $<obj_val>1; }
    | ITS              { $$ = ctx->last_result; }   /* 其 */
    | ValueStmt LENGTH {
        /* 「X」之長 */
        $$ = code_getLength(&$<obj_val>1, &@2);
        if ($$.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        ctx->last_result = $$;
      }
    | ValueStmt INDEX ValueStmt {
        /* 「X」之「N」；index 之 verbose 位置取索引值 @3，呼叫後還原避免汙染後句 */
        YYLTYPE locSave = yylloc;
        yylloc = @3;
        $$ = object_getIndex(&$<obj_val>1, &$<obj_val>3, &@1, &@3);
        yylloc = locSave;
        if ($$.type == OBJECT_TYPE_UNDEFINED) YYABORT;
        ctx->last_result = $$;
      }
;

ValueLiteralStmt
    : NUMBER_LIT { $$ = object_createNumber(&$<n_var>1); }
    | STR_LIT    { $$ = object_createStr($<s_var>1); }
    | BOOL_LIT   { $$ = object_createBool($<b_var>1); }
;

VariableStmt
    : IDENT {
        $$ = scope_findSymbol($<s_var>1);
        if ($$.type == OBJECT_TYPE_UNDEFINED) YYABORT;
      }
;

%%

#include "compiler.h"
