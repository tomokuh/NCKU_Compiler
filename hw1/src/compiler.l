/* Definition section */
%option yymore
%option yylineno
%option noyywrap

%{
    #include <utf8.c/utf8.h>
    #include "chinese_number.h"
    #include "compiler_util.h"

    extern double sciToDouble(const ScientificNotation* sci);
    extern bool chineseToArabic(const char* utf8, ScientificNotation* sciOut);

    #define YY_NO_UNPUT
    #define YY_NO_INPUT

    int yycolumnUtf8   = 1;
    int yytokenLine    = 1;
    int tokenStartLine = 1;    /* line where current token began            */
    int tokenStartCol  = 1;    /* column where current token began          */
    static int prevYyleng = 0; /* tracks yyleng growth across yymore() calls */

    static inline void updateNewline() {
        yytokenLine++;
        yycolumnUtf8 = 1;
        /* Do NOT reset prevYyleng: yymore() chains span newlines.
           Resetting here would cause processUtf8Char to re-snap
           tokenStartCol to the closing bracket line instead of
           the opening bracket line. */
    }

    /*
     * YY_USER_ACTION runs before every rule body.
     * On the *first* piece of a fresh token (prevYyleng == 0) we snapshot
     * the current column.  We do NOT advance yycolumnUtf8 here — that
     * happens only in PRINT_TOKEN / PRINT_NOVAL / SKIP_TOKEN so that
     * intermediate yymore() calls never corrupt the running column.
     */
    static inline void processUtf8Char() {
        if (prevYyleng == 0) {
            tokenStartLine = yytokenLine;
            tokenStartCol  = yycolumnUtf8;
        }
        prevYyleng = yyleng;
    }

    #define RESET_YYMORE() do { prevYyleng = 0; } while(0)

    #define YY_USER_ACTION processUtf8Char();

    /* UTF-8 character count for the full matched token */
    static inline int utf8len_yytext(void) {
        utf8_string u = make_utf8_string(yytext);
        return u.str ? (int)utf8_char_count(u) : (int)strlen(yytext);
    }

    /*
     * PRINT_TOKEN  – "line:col: TYPE value\n"
     * PRINT_NOVAL  – "line:col: TYPE\n"          (used only for -> and <-)
     * SKIP_TOKEN   – advance column, no output
     */
    #define PRINT_TOKEN(type, val) do { \
        int _len = utf8len_yytext(); \
        printf("%d:%d: %s %s\n", tokenStartLine, tokenStartCol, (type), (val)); \
        yycolumnUtf8 = tokenStartCol + _len; \
        RESET_YYMORE(); \
    } while(0)

    #define PRINT_NOVAL(type) do { \
        int _len = utf8len_yytext(); \
        printf("%d:%d: %s\n", tokenStartLine, tokenStartCol, (type)); \
        yycolumnUtf8 = tokenStartCol + _len; \
        RESET_YYMORE(); \
    } while(0)

    #define SKIP_TOKEN() do { \
        int _len = utf8len_yytext(); \
        yycolumnUtf8 += _len; \
        RESET_YYMORE(); \
    } while(0)

    /* IDENT value: wrap trimmed inner text in single quotes */
    static char identBuf[1024];
    static char* makeIdentVal(int paddBytes) {
        int byteLen  = (int)strlen(yytext);
        int innerLen = byteLen - paddBytes * 2;
        if (innerLen < 0) innerLen = 0;
        identBuf[0] = '\'';
        strncpy(identBuf + 1, yytext + paddBytes, (size_t)innerLen);
        identBuf[1 + innerLen] = '\'';
        identBuf[2 + innerLen] = '\0';
        return identBuf;
    }

    /* STR_LIT value: wrap trimmed inner text in double quotes */
    static char strBuf[8192];
    static char* makeStrVal(int paddBytes) {
        int byteLen  = (int)strlen(yytext);
        int innerLen = byteLen - paddBytes * 2;
        if (innerLen < 0) innerLen = 0;
        strBuf[0] = '"';
        strncpy(strBuf + 1, yytext + paddBytes, (size_t)innerLen);
        strBuf[1 + innerLen] = '"';
        strBuf[2 + innerLen] = '\0';
        return strBuf;
    }
%}

digit       ("零"|"一"|"二"|"兩"|"三"|"四"|"五"|"六"|"七"|"八"|"九"|"十"|"百"|"千"|"萬"|"億")
UTF8_BOM    "\357\273\277"
U           [\x80-\xbf]
B2          [\xC2-\xDF]{U}
B3_1        \xE0[\xA0-\xBF]{U}
B3_2        [\xE1-\xEC]{U}{U}
B3_3        \xED[\x80-\x9F]{U}
B3_4        [\xEE-\xEF]{U}{U}
B4_1        \xF0[\x90-\xBF]{U}{U}
B4_2        [\xF1-\xF3]{U}{U}{U}
B4_3        \xF4[\x80-\x8F]{U}{U}

B3_2_EXCLUDE_QUO ([\xE1-\xE2]{U}{U})|(\xE3\x80[\x80-\x8C\x8E-\xBF])|(\xE3[\x81-\xBF]{U})|([\xE4-\xEC]{U}{U})
EXCLUDE_QUO [\x20-\x7E]|{B2}|{B3_1}|{B3_2_EXCLUDE_QUO}|{B3_3}|{B3_4}|{B4_1}|{B4_2}|{B4_3}

%x IDENT_CON
%x STR_CON

%%

    /* ── 1. 裝飾用標點與全形空白（不輸出）── */
"。"|"，"|"、"|" "   { SKIP_TOKEN(); }

    /* ── 2. 型別關鍵字 → VAR_TYPE <中文字> ── */
"長"                { PRINT_TOKEN("VAR_TYPE", yytext); }
"數"                { PRINT_TOKEN("VAR_TYPE", yytext); }
"言"                { PRINT_TOKEN("VAR_TYPE", yytext); }
"爻"                { PRINT_TOKEN("VAR_TYPE", yytext); }
"元"                { PRINT_TOKEN("VAR_TYPE", yytext); }
"列"                { PRINT_TOKEN("VAR_TYPE", yytext); }
"術"                { PRINT_TOKEN("VAR_TYPE_FUNC", yytext); }

    /* ── 3. 布林字面值 ── */
"陽"                { PRINT_TOKEN("BOOL_LIT", "true"); }
"陰"                { PRINT_TOKEN("BOOL_LIT", "false"); }

    /* ── 4. 數學運算 → EXP_MATH <符號> ── */
"加"                { PRINT_TOKEN("EXP_MATH", "+"); }
"減"                { PRINT_TOKEN("EXP_MATH", "-"); }
"乘"                { PRINT_TOKEN("EXP_MATH", "*"); }
"除"                { PRINT_TOKEN("EXP_MATH", "/"); }
"所餘幾何"          { PRINT_TOKEN("EXP_MATH_OP", "%"); }

    /* ── 5. 前置詞 → 只印符號（無值欄位）── */
"以"                { PRINT_NOVAL("->"); }
"於"                { PRINT_NOVAL("<-"); }

    /* ── 6. 邏輯比較 → EXP_LOGIC <符號>
            長詞必須排在短詞之前（最長匹配）── */
"中有陽乎"          { PRINT_TOKEN("EXP_LOGIC", "||"); }
"中無陰乎"          { PRINT_TOKEN("EXP_LOGIC", "&&"); }
"不大於"            { PRINT_TOKEN("EXP_LOGIC", "<="); }
"不小於"            { PRINT_TOKEN("EXP_LOGIC", ">="); }
"不等於"            { PRINT_TOKEN("EXP_LOGIC", "!="); }
"大於"              { PRINT_TOKEN("EXP_LOGIC", ">"); }
"小於"              { PRINT_TOKEN("EXP_LOGIC", "<"); }
"等於"              { PRINT_TOKEN("EXP_LOGIC", "=="); }

    /* ── 7. 變數宣告與賦值（印中文原文）── */
"吾有"|"今有"        { PRINT_TOKEN("HERE_ARE",  yytext); }
"有"                { PRINT_TOKEN("HERE_IS_A",  yytext); }
"名之曰"            { PRINT_TOKEN("NAME_IT",    yytext); }
"曰"                { PRINT_TOKEN("SAID",       yytext); }
"昔之"              { PRINT_TOKEN("PAST",       yytext); }
"者"                { PRINT_TOKEN("TOPIC",      yytext); }
"今"                { PRINT_TOKEN("SET",        yytext); }
"其"                { PRINT_TOKEN("ITS",        yytext); }
"是矣"              { PRINT_TOKEN("IS_THUS",    yytext); }

    /* ── 8. 流程控制（印中文原文）── */
"若非"              { PRINT_TOKEN("ELSE",       yytext); }
"或若"              { PRINT_TOKEN("ELSE_IF",    yytext); }
"若"                { PRINT_TOKEN("IF",         yytext); }
"恆為是"            { PRINT_TOKEN("WHILE_TRUE", yytext); }
"為是"              { PRINT_TOKEN("FOR",        yytext); }
"遍"                { PRINT_TOKEN("TIMES",      yytext); }
"乃止"              { PRINT_TOKEN("BREAK",      yytext); }
"乃得"              { PRINT_TOKEN("RETURN",     yytext); }
"云云"|"也"|"矣"     { PRINT_TOKEN("END",        yytext); }

    /* ── 9. 函數（印中文原文）── */
"欲行是術"          { PRINT_TOKEN("TO_PERFORM_FUNC", yytext); }
"必先得"            { PRINT_TOKEN("REQUIRE_ARGS",    yytext); }
"乃行是術曰"|"乃是術曰" { PRINT_TOKEN("FUNC_BEGIN", yytext); }
"是謂"              { PRINT_TOKEN("FUNC_END_FOR",    yytext); }
"之術也"            { PRINT_TOKEN("FUNC_END",        yytext); }
"施"                { PRINT_TOKEN("CALL",            yytext); }

    /* ── 10. 陣列與輸出（印中文原文）
            「之長」必須排在「之」之前 ── */
"之長"              { PRINT_TOKEN("LENGTH", yytext); }
"之"                { PRINT_TOKEN("INDEX",        yytext); }
"充"                { PRINT_TOKEN("PUSH",         yytext); }
"書之"              { PRINT_TOKEN("PRINT",        yytext); }
"夫"                { PRINT_TOKEN("THOSE",        yytext); }
"取"                { PRINT_TOKEN("TAKE",         yytext); }

    /* ── 11. 註解（印中文原文）── */
"注曰"|"疏曰"|"批曰" { PRINT_TOKEN("COMMENT", yytext); }

    /* ── 12. 識別碼 「...」 → IDENT '内容' ── */
"「"                { BEGIN(IDENT_CON); yymore(); }
<IDENT_CON>"」"     {
    BEGIN(INITIAL);
    /* 「 = 3 bytes, 」 = 3 bytes */
    PRINT_TOKEN("IDENT", makeIdentVal(3));
}
<IDENT_CON>{EXCLUDE_QUO}+ { yymore(); }
<IDENT_CON>\r?\n    { updateNewline(); yymore(); }

    /* ── 13. 字串 「「...」」 → STR_LIT "内容" ── */
"「「"              { BEGIN(STR_CON); yymore(); }
<STR_CON>"」」"     {
    BEGIN(INITIAL);
    /* 「「 = 6 bytes, 」」 = 6 bytes */
    PRINT_TOKEN("STR_LIT", makeStrVal(6));
}
<STR_CON>({EXCLUDE_QUO}|"」") { yymore(); }
<STR_CON>\r?\n      { updateNewline(); yymore(); }

    /* ── 14. 中文數字 ── */
({digit}|"·")+ {
    ScientificNotation sci;
    if (!chineseToArabic(yytext, &sci)) {
        double val = sciToDouble(&sci);
        char buf[64];
        if (val == (long long)val) sprintf(buf, "%g",   val);
        else                       sprintf(buf, "%.1f", val);
        PRINT_TOKEN("NUMBER_LIT", buf);
    } else {
        /* parse failed: still advance column */
        int _len = utf8len_yytext();
        yycolumnUtf8 = tokenStartCol + _len;
        RESET_YYMORE();
    }
}

    /* ── 15. 空白、換行、BOM ── */
[ \t\r]+            { SKIP_TOKEN(); }
\n                  { RESET_YYMORE(); updateNewline(); }
{UTF8_BOM}          { RESET_YYMORE(); /* skip BOM */ }

<<EOF>>             { yyterminate(); }

    /* ── 16. 未知字元 ── */
.                   { PRINT_TOKEN("UNKNOWN CHAR", yytext); }

%%
