//
// Created by WavJaby on 2026/3/2.
//

#include "value_data.h"

#include <string.h>

#include "compiler_util.h"

// linkedList_init / linkedList_addp / linkedList_deleteNode / linkedList_freeA / cloneStruct 用法：見 README.md §工具函式速查
bool object_ValueDataListCreate(ObjectType valueType, const ScientificNotation* count, ValueData* valueData) {
    linkedList_init(&valueData->valueList);
    valueData->valueType = valueType;
    valueData->count = (count != NULL) ? sciToInt32(count) : 1;
    // TODO 完成：驗證 count > 0，負數/零應報錯
    if (valueData->count <= 0) {
        yyerrorf("立數當為正，今得『%d』\n", valueData->count);
        return true;
    }
    return false;
}

bool object_ValueDataListAdd(ValueData* valueData, const Object* obj, const YYLTYPE* tokenLoc) {
    // 超過宣告數量
    if ((int)valueData->valueList.length >= valueData->count) {
        yyerrorf("所賦之值多於所立之數\n");
        return true;
    }
    Object* clone = cloneStruct(Object, obj);
    if (obj->type == OBJECT_TYPE_STR && obj->value.str)
        clone->value.str = strdup(obj->value.str);
    linkedList_addp(&valueData->valueList, 0, clone); // freeFlag=0：由 freeA(free) 統一釋放
    return false;
}

bool object_ValueDataListAddDefaults(ValueData* valueData, const YYLTYPE* tokenLoc) {
    // 為剩餘空位（count - 已有元素數）補上各型別零值
    for (int i = (int)valueData->valueList.length; i < valueData->count; i++) {
        Object def;
        switch (valueData->valueType) {
        case OBJECT_TYPE_BOOL:
            def = object_createBool(false);
            break;
        case OBJECT_TYPE_STR:
            def = object_createStrConst("");
            break;
        case OBJECT_TYPE_ARRAY:
            def = object_createArray(); // 空列：呼叫 @wy_rt_array_new，回傳 reg<列>
            break;
        default: {
            // 數值型別（數/全數/長數/浮數/元）→ 零
            ScientificNotation zero;
            chineseToArabic("零", &zero);
            def = object_createNumber(&zero);
            break;
        }
        }
        if (object_ValueDataListAdd(valueData, &def, tokenLoc)) {
            object_free(&def);
            return true;
        }
        /* Add 已接管 def 的 heap（數值為淺拷貝共用指標）：成功時不可再 free */
    }
    return false;
}

Object* object_ValueDataListPop(ValueData* valueData) {
    if (valueData->valueList.length == 0)
        return NULL;
    LinkedListNode* node = valueData->valueList.head->next;
    Object* obj = node->value;
    linkedList_deleteNode(&valueData->valueList, node);
    return obj;
}

bool object_ValueDataListFree(ValueData* valueData) {
    linkedList_freeA(&valueData->valueList, free);
    return false;
}