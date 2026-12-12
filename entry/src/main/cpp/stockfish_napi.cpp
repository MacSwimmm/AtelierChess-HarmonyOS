/**
 * @file stockfish_napi.cpp
 * @brief HarmonyOS NAPI 原生桥接模块：封装 Stockfish 11 国际象棋引擎
 *
 * 遵循异步工作线程模式（napi_create_async_work），避免阻塞 ArkUI 主渲染线程。
 * 支持 arm64-v8a（真机）与 x86_64（模拟器）双架构本地编译运行。
 */

#include <napi/native_api.h>
#include <hilog/log.h>

#include <algorithm>
#include <atomic>
#include <deque>
#include <mutex>
#include <string>

#include "bitboard.h"
#include "endgame.h"
#include "misc.h"
#include "position.h"
#include "search.h"
#include "thread.h"
#include "tt.h"
#include "uci.h"

#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x3200
#define LOG_TAG "AtelierStockfish"

namespace PSQT {
void init();
}

namespace {

// 引擎全局互斥锁，确保单次仅执行一个搜索任务，避免线程竞争
std::mutex g_engineMutex;
std::atomic<bool> g_isEngineInitialized(false);

// 默认置换表大小（单位：MB），兼顾手机内存占用与棋力
constexpr int DEFAULT_HASH_SIZE_MB = 16;
// 移动端默认单工作线程，确保功耗与响应均衡
constexpr int DEFAULT_ENGINE_THREADS = 1;

/**
 * 初始化 Stockfish 底层查找表、位棋盘与原生线程池硬件资源
 */
void InitializeStockfishHardwareAndTables() {
    if (g_isEngineInitialized.load()) {
        return;
    }

    // 第一步：初始化 UCI 引擎参数配置表（Skill Level、Hash、Threads 等）
    UCI::init(Options);

    // 第二步：初始化棋子位置价值表（Piece-Square Tables）
    PSQT::init();

    // 第三步：初始化 64 位 Magic Bitboards 攻击查找表
    Bitboards::init();

    // 第四步：初始化 Zobrist 哈希随机数表与局面校验结构
    Position::init();

    // 第五步：初始化基础残局位库（KPK）与特化残局评估表
    Bitbases::init();
    Endgames::init();

    // 第六步：先启动原生搜索工作线程，再配置置换表大小（避免 TranspositionTable::resize 访问空主线程指针）
    Options["Threads"] = std::to_string(DEFAULT_ENGINE_THREADS);
    Threads.set(Options["Threads"]);
    Options["Hash"] = std::to_string(DEFAULT_HASH_SIZE_MB);

    // 第七步：清空历史启发与置换表，完成引擎冷启动
    Search::clear();

    g_isEngineInitialized.store(true);
    OH_LOG_INFO(LOG_APP, "Stockfish 11 原生引擎初始化完成 (Hash=%{public}dMB, Threads=%{public}d)",
                DEFAULT_HASH_SIZE_MB, DEFAULT_ENGINE_THREADS);
}

/**
 * 异步搜索上下文结构体，用于主线程与 NAPI Worker 线程间传递数据
 */
struct SearchAsyncContext {
    napi_async_work asyncWork = nullptr;
    napi_deferred deferred = nullptr;

    // 输入参数
    std::string inputFen;
    int targetSkillLevel = 10;
    int moveTimeLimitMs = 600;
    int maxSearchDepth = 12;

    // 输出结果
    std::string bestMoveUci;
    int evaluationCentipawns = 0;
    bool isMateScore = false;
    int mateInMoves = 0;
    int completedSearchDepth = 0;
    bool searchSucceeded = false;
    std::string errorMessage;
};

/**
 * 后台 Worker 线程执行回调：运行 Stockfish 深度搜索
 */
void ExecuteStockfishSearch(napi_env /*env*/, void* rawContext) {
    auto* searchContext = static_cast<SearchAsyncContext*>(rawContext);
    if (searchContext == nullptr) {
        return;
    }

    std::lock_guard<std::mutex> engineLock(g_engineMutex);
    InitializeStockfishHardwareAndTables();

    // 限制参数合法范围（最低 15ms 以支持赛后逐手高速全盘分析），防止异常输入导致引擎崩溃
    int clampedSkillLevel = std::max(0, std::min(20, searchContext->targetSkillLevel));
    int clampedMoveTimeMs = std::max(15, std::min(8000, searchContext->moveTimeLimitMs));
    int clampedDepth = std::max(1, std::min(22, searchContext->maxSearchDepth));

    // 动态调整棋力等级（0=入门新手，20=最强宗师）
    Options["Skill Level"] = std::to_string(clampedSkillLevel);

    // 构造局面与状态栈
    Position boardPosition;
    StateListPtr stateHistory(new std::deque<StateInfo>(1));
    boardPosition.set(searchContext->inputFen, false, &stateHistory->back(), Threads.main());

    // 配置时间与深度搜索上限
    Search::LimitsType searchLimits;
    searchLimits.startTime = now();
    searchLimits.movetime = clampedMoveTimeMs;
    searchLimits.depth = clampedDepth;

    // 启动 Stockfish 主线程搜索并阻塞等待当前 Worker 完成
    Threads.stop = false;
    Threads.start_thinking(boardPosition, stateHistory, searchLimits, false);
    Threads.main()->wait_for_search_finished();

    MainThread* mainSearchThread = Threads.main();
    if (mainSearchThread == nullptr || mainSearchThread->rootMoves.empty()) {
        searchContext->searchSucceeded = false;
        searchContext->errorMessage = "当前局面无合法着法";
        return;
    }

    const Search::RootMove& bestRootMove = mainSearchThread->rootMoves[0];
    Move chosenMove = bestRootMove.pv.empty() ? MOVE_NONE : bestRootMove.pv[0];
    if (chosenMove == MOVE_NONE) {
        searchContext->searchSucceeded = false;
        searchContext->errorMessage = "引擎未返回有效着法";
        return;
    }

    searchContext->bestMoveUci = UCI::move(chosenMove, false);
    searchContext->completedSearchDepth = static_cast<int>(mainSearchThread->completedDepth);

    // 解析局面评估值（区分常规分值与杀棋步数，统一转换为白方视角）
    Value rawScore = bestRootMove.score;
    int sideMultiplier = (boardPosition.side_to_move() == WHITE) ? 1 : -1;

    if (std::abs(rawScore) >= VALUE_MATE_IN_MAX_PLY) {
        searchContext->isMateScore = true;
        int matePlies = (rawScore > 0) ? (VALUE_MATE - rawScore + 1) / 2
                                       : -(VALUE_MATE + rawScore) / 2;
        searchContext->mateInMoves = matePlies * sideMultiplier;
        searchContext->evaluationCentipawns = (searchContext->mateInMoves > 0) ? 10000 : -10000;
    } else {
        searchContext->isMateScore = false;
        searchContext->mateInMoves = 0;
        // 将 Stockfish 内部 PawnValueEg 尺度换算为标准厘兵（centipawn）
        searchContext->evaluationCentipawns = (static_cast<int>(rawScore) * 100 / PawnValueEg) * sideMultiplier;
    }

    searchContext->searchSucceeded = true;
    OH_LOG_INFO(LOG_APP, "Stockfish 着法=%{public}s, 深度=%{public}d, 评分=%{public}d",
                searchContext->bestMoveUci.c_str(),
                searchContext->completedSearchDepth,
                searchContext->evaluationCentipawns);
}

/**
 * 主线程完成回调：封装结果对象并兑现 ArkTS Promise
 */
void CompleteStockfishSearch(napi_env env, napi_status /*status*/, void* rawContext) {
    auto* searchContext = static_cast<SearchAsyncContext*>(rawContext);
    if (searchContext == nullptr) {
        return;
    }

    napi_value resultObject = nullptr;
    napi_create_object(env, &resultObject);

    napi_value bestMoveVal = nullptr;
    napi_create_string_utf8(env, searchContext->bestMoveUci.c_str(), NAPI_AUTO_LENGTH, &bestMoveVal);
    napi_set_named_property(env, resultObject, "bestMove", bestMoveVal);

    napi_value evalCpVal = nullptr;
    napi_create_int32(env, searchContext->evaluationCentipawns, &evalCpVal);
    napi_set_named_property(env, resultObject, "evalCp", evalCpVal);

    napi_value isMateVal = nullptr;
    napi_get_boolean(env, searchContext->isMateScore, &isMateVal);
    napi_set_named_property(env, resultObject, "isMate", isMateVal);

    napi_value mateInVal = nullptr;
    napi_create_int32(env, searchContext->mateInMoves, &mateInVal);
    napi_set_named_property(env, resultObject, "mateIn", mateInVal);

    napi_value depthVal = nullptr;
    napi_create_int32(env, searchContext->completedSearchDepth, &depthVal);
    napi_set_named_property(env, resultObject, "depth", depthVal);

    napi_value okVal = nullptr;
    napi_get_boolean(env, searchContext->searchSucceeded, &okVal);
    napi_set_named_property(env, resultObject, "ok", okVal);

    napi_value errVal = nullptr;
    napi_create_string_utf8(env, searchContext->errorMessage.c_str(), NAPI_AUTO_LENGTH, &errVal);
    napi_set_named_property(env, resultObject, "error", errVal);

    napi_resolve_deferred(env, searchContext->deferred, resultObject);
    napi_delete_async_work(env, searchContext->asyncWork);
    delete searchContext;
}

/**
 * NAPI 导出函数：initEngine() -> boolean
 */
napi_value NapiInitEngine(napi_env env, napi_callback_info /*info*/) {
    std::lock_guard<std::mutex> engineLock(g_engineMutex);
    InitializeStockfishHardwareAndTables();

    napi_value returnValue = nullptr;
    napi_get_boolean(env, g_isEngineInitialized.load(), &returnValue);
    return returnValue;
}

/**
 * NAPI 导出函数：newGame() -> void（重置置换表与历史表）
 */
napi_value NapiNewGame(napi_env env, napi_callback_info /*info*/) {
    Threads.stop = true;
    std::lock_guard<std::mutex> engineLock(g_engineMutex);
    InitializeStockfishHardwareAndTables();
    Search::clear();

    napi_value undefinedVal = nullptr;
    napi_get_undefined(env, &undefinedVal);
    return undefinedVal;
}

/**
 * NAPI 导出函数：stopSearch() -> void（立即中止正在进行的搜索）
 */
napi_value NapiStopSearch(napi_env env, napi_callback_info /*info*/) {
    if (g_isEngineInitialized.load()) {
        Threads.stop = true;
    }
    napi_value undefinedVal = nullptr;
    napi_get_undefined(env, &undefinedVal);
    return undefinedVal;
}

/**
 * NAPI 导出函数：getEngineVersion() -> string
 */
napi_value NapiGetEngineVersion(napi_env env, napi_callback_info /*info*/) {
    std::string versionText = "Stockfish 11 Native";
    napi_value resultString = nullptr;
    napi_create_string_utf8(env, versionText.c_str(), NAPI_AUTO_LENGTH, &resultString);
    return resultString;
}

/**
 * NAPI 导出函数：getBestMoveAsync(fen, skillLevel, moveTimeMs, depth) -> Promise<StockfishMoveResult>
 */
napi_value NapiGetBestMoveAsync(napi_env env, napi_callback_info info) {
    size_t argumentCount = 4;
    napi_value arguments[4] = {nullptr};
    napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr);

    auto* searchContext = new SearchAsyncContext();

    // 参数 0：FEN 局面字符串
    if (argumentCount >= 1) {
        size_t fenLength = 0;
        napi_get_value_string_utf8(env, arguments[0], nullptr, 0, &fenLength);
        std::string fenBuffer(fenLength, '\0');
        napi_get_value_string_utf8(env, arguments[0], &fenBuffer[0], fenLength + 1, &fenLength);
        searchContext->inputFen = fenBuffer;
    }

    // 参数 1：棋力等级 (0~20)
    if (argumentCount >= 2) {
        int32_t skillValue = 10;
        napi_get_value_int32(env, arguments[1], &skillValue);
        searchContext->targetSkillLevel = skillValue;
    }

    // 参数 2：思考时间上限 (ms)
    if (argumentCount >= 3) {
        int32_t timeMsValue = 600;
        napi_get_value_int32(env, arguments[2], &timeMsValue);
        searchContext->moveTimeLimitMs = timeMsValue;
    }

    // 参数 3：搜索深度上限
    if (argumentCount >= 4) {
        int32_t depthValue = 12;
        napi_get_value_int32(env, arguments[3], &depthValue);
        searchContext->maxSearchDepth = depthValue;
    }

    napi_value promiseObject = nullptr;
    napi_create_promise(env, &searchContext->deferred, &promiseObject);

    napi_value workResourceName = nullptr;
    napi_create_string_utf8(env, "StockfishSearchWork", NAPI_AUTO_LENGTH, &workResourceName);

    napi_create_async_work(
        env,
        nullptr,
        workResourceName,
        ExecuteStockfishSearch,
        CompleteStockfishSearch,
        searchContext,
        &searchContext->asyncWork
    );
    napi_queue_async_work(env, searchContext->asyncWork);

    return promiseObject;
}

} // namespace

EXTERN_C_START
static napi_value InitStockfishModule(napi_env env, napi_value exports) {
    napi_property_descriptor exportedProperties[] = {
        {"initEngine", nullptr, NapiInitEngine, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"newGame", nullptr, NapiNewGame, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stopSearch", nullptr, NapiStopSearch, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getEngineVersion", nullptr, NapiGetEngineVersion, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getBestMoveAsync", nullptr, NapiGetBestMoveAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(exportedProperties) / sizeof(exportedProperties[0]), exportedProperties);
    return exports;
}
EXTERN_C_END

static napi_module g_stockfishNapiModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = InitStockfishModule,
    .nm_modname = "stockfish_napi",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterStockfishNapiModule(void) {
    napi_module_register(&g_stockfishNapiModule);
}
