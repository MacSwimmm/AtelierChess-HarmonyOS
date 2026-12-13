/**
 * @file stockfish_napi.cpp
 * @brief HarmonyOS NAPI 原生桥接模块：封装 Stockfish 11 国际象棋引擎
 *
 * 架构设计（嵌入式并发与低延迟最佳实践）：
 * 1. 单队列串行调度器（Single-In-Flight Async Work Pump）：
 *    全应用同时最多仅占用 1 个 libuv 工作线程执行引擎计算，杜绝 AI/提示/赛后分析并发排队占满线程池。
 * 2. 零主线程阻塞（Zero Main-Thread Blocking）：
 *    initEngineAsync / newGame / stopSearch 均不在 ArkTS 主线程上等待引擎计算锁；
 *    通过代次计数器（g_cancelGeneration）与超短临界区（g_stopMutex）原子中止旧任务，
 *    防止排队搜索将 Threads.stop 重置回 false 或卡死 UI。
 * 3. 全量 NAPI 状态码校验与 napi_cancelled 生命周期清理，确保零崩溃、零内存泄漏。
 */

#include <napi/native_api.h>
#include <hilog/log.h>

#include <algorithm>
#include <atomic>
#include <cstdint>
#include <deque>
#include <mutex>
#include <string>
#include <vector>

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

// 引擎计算互斥锁（仅在后台 Worker 线程持有，严禁在 ArkTS 主线程加锁）
std::mutex g_engineWorkerMutex;
// 队列调度互斥锁（仅在微秒级入队/出队操作持有）
std::mutex g_taskQueueMutex;
// 中止信号与代次协同超短锁（仅保护一次原子读写与 Threads.stop，耗时纳秒级，杜绝竞态）
std::mutex g_stopSignalMutex;

std::atomic<bool> g_isEngineInitialized(false);
std::atomic<uint64_t> g_cancelGeneration(0);

// 默认置换表大小（单位：MB），兼顾手机内存占用与棋力
constexpr int DEFAULT_HASH_SIZE_MB = 16;
// 移动端默认单工作线程，确保功耗与响应均衡
constexpr int DEFAULT_ENGINE_THREADS = 1;

enum class EngineTaskType {
    INIT_ENGINE,
    NEW_GAME,
    SEARCH_MOVE
};

/**
 * 异步引擎任务上下文：封装初始化、新局重置与深度搜索三类后台任务
 */
struct EngineTaskContext {
    EngineTaskType taskType = EngineTaskType::SEARCH_MOVE;
    uint64_t taskGeneration = 0;

    napi_async_work asyncWork = nullptr;
    napi_deferred deferred = nullptr;

    // 搜索输入参数
    std::string inputFen;
    int targetSkillLevel = 10;
    int moveTimeLimitMs = 600;
    int maxSearchDepth = 12;

    // 输出结果
    bool initSucceeded = false;
    std::string bestMoveUci;
    int evaluationCentipawns = 0;
    bool isMateScore = false;
    int mateInMoves = 0;
    int completedSearchDepth = 0;
    bool searchSucceeded = false;
    std::string errorMessage;
};

// 全局串行任务队列与在途调度标志（由 g_taskQueueMutex 保护）
std::deque<EngineTaskContext*> g_pendingTasks;
bool g_isWorkScheduled = false;

/**
 * 初始化 Stockfish 底层查找表、位棋盘与原生线程池硬件资源
 * 注意：耗时操作（Bitbases/Magic/16MB 置换表分配与清零），必须仅在后台 Worker 线程调用。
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

    // 第六步：先设置原生搜索工作线程数（Options 赋值回调 on_threads 会自动启动线程池），再配置置换表大小
    Options["Threads"] = std::to_string(DEFAULT_ENGINE_THREADS);
    Options["Hash"] = std::to_string(DEFAULT_HASH_SIZE_MB);

    // 第七步：清空历史启发与置换表，完成引擎冷启动
    Search::clear();

    g_isEngineInitialized.store(true);
    OH_LOG_INFO(LOG_APP, "Stockfish 11 原生引擎后台初始化完成 (Hash=%{public}dMB, Threads=%{public}d)",
                DEFAULT_HASH_SIZE_MB, DEFAULT_ENGINE_THREADS);
}

/**
 * 构造搜索结果 ArkTS 对象（全量校验 NAPI 返回状态）
 */
bool BuildSearchResultObject(napi_env env, const EngineTaskContext& task, napi_value* outObject) {
    if (outObject == nullptr) {
        return false;
    }

    napi_value resultObject = nullptr;
    if (napi_create_object(env, &resultObject) != napi_ok || resultObject == nullptr) {
        return false;
    }

    napi_value bestMoveVal = nullptr;
    if (napi_create_string_utf8(env, task.bestMoveUci.c_str(), NAPI_AUTO_LENGTH, &bestMoveVal) != napi_ok ||
        napi_set_named_property(env, resultObject, "bestMove", bestMoveVal) != napi_ok) {
        return false;
    }

    napi_value evalCpVal = nullptr;
    if (napi_create_int32(env, task.evaluationCentipawns, &evalCpVal) != napi_ok ||
        napi_set_named_property(env, resultObject, "evalCp", evalCpVal) != napi_ok) {
        return false;
    }

    napi_value isMateVal = nullptr;
    if (napi_get_boolean(env, task.isMateScore, &isMateVal) != napi_ok ||
        napi_set_named_property(env, resultObject, "isMate", isMateVal) != napi_ok) {
        return false;
    }

    napi_value mateInVal = nullptr;
    if (napi_create_int32(env, task.mateInMoves, &mateInVal) != napi_ok ||
        napi_set_named_property(env, resultObject, "mateIn", mateInVal) != napi_ok) {
        return false;
    }

    napi_value depthVal = nullptr;
    if (napi_create_int32(env, task.completedSearchDepth, &depthVal) != napi_ok ||
        napi_set_named_property(env, resultObject, "depth", depthVal) != napi_ok) {
        return false;
    }

    napi_value okVal = nullptr;
    if (napi_get_boolean(env, task.searchSucceeded, &okVal) != napi_ok ||
        napi_set_named_property(env, resultObject, "ok", okVal) != napi_ok) {
        return false;
    }

    napi_value errVal = nullptr;
    if (napi_create_string_utf8(env, task.errorMessage.c_str(), NAPI_AUTO_LENGTH, &errVal) != napi_ok ||
        napi_set_named_property(env, resultObject, "error", errVal) != napi_ok) {
        return false;
    }

    *outObject = resultObject;
    return true;
}

/**
 * 在主线程上安全兑现并释放单个任务上下文（不持有任何锁）
 */
void ResolveAndFreeTask(napi_env env, EngineTaskContext* task, bool forceCancelled) {
    if (task == nullptr) {
        return;
    }

    if (task->deferred != nullptr && env != nullptr) {
        if (task->taskType == EngineTaskType::INIT_ENGINE) {
            napi_value boolVal = nullptr;
            bool ok = !forceCancelled && task->initSucceeded;
            if (napi_get_boolean(env, ok, &boolVal) == napi_ok && boolVal != nullptr) {
                napi_resolve_deferred(env, task->deferred, boolVal);
            }
        } else if (task->taskType == EngineTaskType::NEW_GAME) {
            napi_value undefVal = nullptr;
            if (napi_get_undefined(env, &undefVal) == napi_ok && undefVal != nullptr) {
                napi_resolve_deferred(env, task->deferred, undefVal);
            }
        } else {
            if (forceCancelled) {
                task->searchSucceeded = false;
                task->bestMoveUci.clear();
                if (task->errorMessage.empty()) {
                    task->errorMessage = "搜索已取消";
                }
            }
            napi_value resultObj = nullptr;
            if (BuildSearchResultObject(env, *task, &resultObj)) {
                napi_resolve_deferred(env, task->deferred, resultObj);
            } else {
                napi_value undefVal = nullptr;
                if (napi_get_undefined(env, &undefVal) == napi_ok && undefVal != nullptr) {
                    napi_reject_deferred(env, task->deferred, undefVal);
                }
            }
        }
        task->deferred = nullptr;
    }

    delete task;
}

/**
 * 校验 FEN 字符串基础结构（至少包含棋盘与行棋方字段），防止非法输入触发引擎断言
 */
bool IsBasicFenPlausible(const std::string& fen) {
    if (fen.size() < 10 || fen.size() > 128) {
        return false;
    }
    int slashCount = 0;
    int spaceCount = 0;
    for (char ch : fen) {
        if (ch == '/') {
            slashCount++;
        } else if (ch == ' ') {
            spaceCount++;
        }
    }
    return slashCount == 7 && spaceCount >= 1;
}

void CompleteEngineTask(napi_env env, napi_status status, void* rawContext);

/**
 * 后台 Worker 线程执行回调：按任务类型串行执行引擎初始化、重置或深度搜索
 */
void ExecuteEngineTask(napi_env /*env*/, void* rawContext) {
    auto* task = static_cast<EngineTaskContext*>(rawContext);
    if (task == nullptr) {
        return;
    }

    std::lock_guard<std::mutex> workerLock(g_engineWorkerMutex);

    if (task->taskType == EngineTaskType::INIT_ENGINE) {
        InitializeStockfishHardwareAndTables();
        task->initSucceeded = g_isEngineInitialized.load();
        return;
    }

    if (task->taskType == EngineTaskType::NEW_GAME) {
        InitializeStockfishHardwareAndTables();
        Search::clear();
        OH_LOG_INFO(LOG_APP, "Stockfish 置换表与历史启发已在后台清空");
        return;
    }

    // SEARCH_MOVE：先在初始化前检查是否已被更新的代次取消，避免无效冷启动或覆盖 stop 标志
    if (task->taskGeneration < g_cancelGeneration.load()) {
        task->searchSucceeded = false;
        task->errorMessage = "搜索已取消";
        return;
    }

    InitializeStockfishHardwareAndTables();

    if (!IsBasicFenPlausible(task->inputFen)) {
        task->searchSucceeded = false;
        task->errorMessage = "FEN 局面格式无效";
        return;
    }

    // 限制参数合法范围（最低 15ms 以支持赛后逐手高速全盘分析），防止异常输入导致引擎崩溃
    int clampedSkillLevel = std::max(0, std::min(20, task->targetSkillLevel));
    int clampedMoveTimeMs = std::max(15, std::min(8000, task->moveTimeLimitMs));
    int clampedDepth = std::max(1, std::min(22, task->maxSearchDepth));

    Options["Skill Level"] = std::to_string(clampedSkillLevel);

    // 构造局面与状态栈，并校验双方均存在唯一王，防止异常 FEN 触发底层位棋盘断言或空指针解引用
    Position boardPosition;
    StateListPtr stateHistory(new std::deque<StateInfo>(1));
    boardPosition.set(task->inputFen, false, &stateHistory->back(), Threads.main());
    if (boardPosition.count<KING>(WHITE) != 1 || boardPosition.count<KING>(BLACK) != 1) {
        task->searchSucceeded = false;
        task->errorMessage = "FEN 局面缺少合法双方王棋";
        return;
    }

    // 配置时间与深度搜索上限
    Search::LimitsType searchLimits;
    searchLimits.startTime = now();
    searchLimits.movetime = clampedMoveTimeMs;
    searchLimits.depth = clampedDepth;

    // 原子检查代次并清除 stop 标志：若此刻主线程已触发新局/停止，则直接放弃本次搜索，绝不把 stop 重置为 false
    {
        std::lock_guard<std::mutex> stopLock(g_stopSignalMutex);
        if (task->taskGeneration < g_cancelGeneration.load()) {
            task->searchSucceeded = false;
            task->errorMessage = "搜索已取消";
            return;
        }
        Threads.stop = false;
    }

    // 启动 Stockfish 搜索并等待当前任务完成
    Threads.start_thinking(boardPosition, stateHistory, searchLimits, false);
    Threads.main()->wait_for_search_finished();

    // 若搜索过程中被新局/停止中止，丢弃残缺结果
    if (task->taskGeneration < g_cancelGeneration.load()) {
        task->searchSucceeded = false;
        task->errorMessage = "搜索已取消";
        return;
    }

    MainThread* mainSearchThread = Threads.main();
    if (mainSearchThread == nullptr || mainSearchThread->rootMoves.empty()) {
        task->searchSucceeded = false;
        task->errorMessage = "当前局面无合法着法";
        return;
    }

    const Search::RootMove& bestRootMove = mainSearchThread->rootMoves[0];
    Move chosenMove = bestRootMove.pv.empty() ? MOVE_NONE : bestRootMove.pv[0];
    if (chosenMove == MOVE_NONE) {
        task->searchSucceeded = false;
        task->errorMessage = "引擎未返回有效着法";
        return;
    }

    task->bestMoveUci = UCI::move(chosenMove, false);
    task->completedSearchDepth = static_cast<int>(mainSearchThread->completedDepth);

    // 解析局面评估值（区分无效哨兵值、杀棋步数与常规厘兵分值，统一转换为白方视角）
    Value rawScore = bestRootMove.score;
    if (rawScore == -VALUE_INFINITE || rawScore == VALUE_INFINITE || rawScore == VALUE_NONE) {
        Value fallbackScore = bestRootMove.previousScore;
        if (fallbackScore != -VALUE_INFINITE && fallbackScore != VALUE_INFINITE && fallbackScore != VALUE_NONE) {
            rawScore = fallbackScore;
        } else {
            rawScore = VALUE_ZERO;
        }
    }

    int sideMultiplier = (boardPosition.side_to_move() == WHITE) ? 1 : -1;

    if (std::abs(static_cast<int>(rawScore)) >= static_cast<int>(VALUE_MATE_IN_MAX_PLY) &&
        std::abs(static_cast<int>(rawScore)) <= static_cast<int>(VALUE_MATE)) {
        task->isMateScore = true;
        int matePlies = (rawScore > 0)
            ? std::max(1, static_cast<int>(VALUE_MATE - rawScore + 1) / 2)
            : -std::max(1, static_cast<int>(VALUE_MATE + rawScore) / 2);
        task->mateInMoves = matePlies * sideMultiplier;
        task->evaluationCentipawns = (task->mateInMoves > 0) ? 10000 : -10000;
    } else {
        task->isMateScore = false;
        task->mateInMoves = 0;
        // 将 Stockfish 内部 PawnValueEg 尺度换算为标准厘兵（centipawn）
        task->evaluationCentipawns = (static_cast<int>(rawScore) * 100 / PawnValueEg) * sideMultiplier;
    }

    task->searchSucceeded = true;
    OH_LOG_INFO(LOG_APP, "Stockfish 着法=%{public}s, 深度=%{public}d, 评分=%{public}d",
                task->bestMoveUci.c_str(),
                task->completedSearchDepth,
                task->evaluationCentipawns);
}

/**
 * 单在途调度泵：在 ArkTS 主线程上从队列取出下一个有效任务并提交唯一一个 napi_async_work
 */
void PumpNextTaskOnMainThread(napi_env env) {
    while (true) {
        EngineTaskContext* nextTask = nullptr;
        std::vector<EngineTaskContext*> staleTasks;

        {
            std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
            if (g_isWorkScheduled) {
                return;
            }
            const uint64_t currentGen = g_cancelGeneration.load();
            while (!g_pendingTasks.empty()) {
                EngineTaskContext* candidate = g_pendingTasks.front();
                g_pendingTasks.pop_front();
                if (candidate == nullptr) {
                    continue;
                }
                if (candidate->taskType == EngineTaskType::SEARCH_MOVE &&
                    candidate->taskGeneration < currentGen) {
                    staleTasks.push_back(candidate);
                    continue;
                }
                nextTask = candidate;
                g_isWorkScheduled = true;
                break;
            }
        }

        // 先在锁外快速兑现已过期的搜索任务
        for (EngineTaskContext* stale : staleTasks) {
            ResolveAndFreeTask(env, stale, true);
        }

        if (nextTask == nullptr) {
            return;
        }

        napi_value workResourceName = nullptr;
        napi_status nameStatus = napi_create_string_utf8(
            env, "StockfishSerialEngineWork", NAPI_AUTO_LENGTH, &workResourceName);
        if (nameStatus != napi_ok || workResourceName == nullptr) {
            {
                std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
                g_isWorkScheduled = false;
            }
            nextTask->errorMessage = "创建异步任务名失败";
            ResolveAndFreeTask(env, nextTask, true);
            continue;
        }

        napi_status createStatus = napi_create_async_work(
            env,
            nullptr,
            workResourceName,
            ExecuteEngineTask,
            CompleteEngineTask,
            nextTask,
            &nextTask->asyncWork
        );
        if (createStatus != napi_ok || nextTask->asyncWork == nullptr) {
            {
                std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
                g_isWorkScheduled = false;
            }
            nextTask->errorMessage = "创建 NAPI 异步任务失败";
            ResolveAndFreeTask(env, nextTask, true);
            continue;
        }

        napi_status queueStatus = napi_queue_async_work(env, nextTask->asyncWork);
        if (queueStatus != napi_ok) {
            napi_delete_async_work(env, nextTask->asyncWork);
            nextTask->asyncWork = nullptr;
            {
                std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
                g_isWorkScheduled = false;
            }
            nextTask->errorMessage = "调度 NAPI 异步任务失败";
            ResolveAndFreeTask(env, nextTask, true);
            continue;
        }

        return;
    }
}

/**
 * 主线程完成回调：处理 napi_cancelled、兑现当前 Promise 并驱动队列中的下一个任务
 */
void CompleteEngineTask(napi_env env, napi_status status, void* rawContext) {
    auto* task = static_cast<EngineTaskContext*>(rawContext);
    if (task != nullptr && task->asyncWork != nullptr) {
        napi_delete_async_work(env, task->asyncWork);
        task->asyncWork = nullptr;
    }

    bool wasCancelled = (status == napi_cancelled || status != napi_ok);
    if (task != nullptr) {
        ResolveAndFreeTask(env, task, wasCancelled);
    }

    if (status == napi_cancelled) {
        // 环境取消或退出时安全清理全部残留任务，避免悬空指针或泄漏
        std::vector<EngineTaskContext*> remainingTasks;
        {
            std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
            g_isWorkScheduled = false;
            while (!g_pendingTasks.empty()) {
                remainingTasks.push_back(g_pendingTasks.front());
                g_pendingTasks.pop_front();
            }
        }
        for (EngineTaskContext* pending : remainingTasks) {
            ResolveAndFreeTask(env, pending, true);
        }
        return;
    }

    {
        std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
        g_isWorkScheduled = false;
    }
    PumpNextTaskOnMainThread(env);
}

/**
 * 公共辅助：递增取消代次、触发引擎中止，并立即剥离队列中已过期的旧搜索任务
 */
uint64_t CancelPendingSearchesAndAdvanceGeneration(
    napi_env env,
    bool enqueueNewGameTask,
    EngineTaskContext* optionalNewGameTask
) {
    uint64_t newGen = 0;
    {
        std::lock_guard<std::mutex> stopLock(g_stopSignalMutex);
        newGen = g_cancelGeneration.fetch_add(1) + 1;
        if (g_isEngineInitialized.load()) {
            Threads.stop = true;
        }
    }

    std::vector<EngineTaskContext*> cancelledSearches;
    {
        std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
        std::deque<EngineTaskContext*> keptTasks;
        while (!g_pendingTasks.empty()) {
            EngineTaskContext* item = g_pendingTasks.front();
            g_pendingTasks.pop_front();
            if (item == nullptr) {
                continue;
            }
            if (item->taskType == EngineTaskType::SEARCH_MOVE && item->taskGeneration < newGen) {
                cancelledSearches.push_back(item);
            } else {
                keptTasks.push_back(item);
            }
        }
        g_pendingTasks.swap(keptTasks);

        if (enqueueNewGameTask) {
            if (optionalNewGameTask != nullptr) {
                optionalNewGameTask->taskGeneration = newGen;
                g_pendingTasks.push_back(optionalNewGameTask);
            } else {
                // 若队尾已存在无回调的 NEW_GAME 重置任务，则合并去重
                bool tailIsFireAndForgetNewGame =
                    !g_pendingTasks.empty() &&
                    g_pendingTasks.back() != nullptr &&
                    g_pendingTasks.back()->taskType == EngineTaskType::NEW_GAME &&
                    g_pendingTasks.back()->deferred == nullptr;
                if (!tailIsFireAndForgetNewGame) {
                    auto* resetTask = new EngineTaskContext();
                    resetTask->taskType = EngineTaskType::NEW_GAME;
                    resetTask->taskGeneration = newGen;
                    g_pendingTasks.push_back(resetTask);
                }
            }
        }
    }

    for (EngineTaskContext* stale : cancelledSearches) {
        ResolveAndFreeTask(env, stale, true);
    }

    if (enqueueNewGameTask) {
        PumpNextTaskOnMainThread(env);
    }
    return newGen;
}

/**
 * 辅助：构造已兑现的错误 Promise<StockfishMoveResult>
 */
napi_value CreateResolvedErrorSearchPromise(napi_env env, const std::string& message) {
    napi_deferred deferred = nullptr;
    napi_value promiseObj = nullptr;
    if (napi_create_promise(env, &deferred, &promiseObj) != napi_ok || promiseObj == nullptr) {
        napi_value undefVal = nullptr;
        napi_get_undefined(env, &undefVal);
        return undefVal;
    }

    EngineTaskContext errTask;
    errTask.searchSucceeded = false;
    errTask.errorMessage = message;
    napi_value resultObj = nullptr;
    if (BuildSearchResultObject(env, errTask, &resultObj)) {
        napi_resolve_deferred(env, deferred, resultObj);
    } else {
        napi_value undefVal = nullptr;
        if (napi_get_undefined(env, &undefVal) == napi_ok && undefVal != nullptr) {
            napi_reject_deferred(env, deferred, undefVal);
        }
    }
    return promiseObj;
}

/**
 * NAPI 导出函数：initEngineAsync() -> Promise<boolean>（后台异步预热，绝不阻塞冷启动主线程）
 */
napi_value NapiInitEngineAsync(napi_env env, napi_callback_info /*info*/) {
    napi_deferred deferred = nullptr;
    napi_value promiseObj = nullptr;
    if (napi_create_promise(env, &deferred, &promiseObj) != napi_ok || promiseObj == nullptr) {
        napi_value undefVal = nullptr;
        napi_get_undefined(env, &undefVal);
        return undefVal;
    }

    if (g_isEngineInitialized.load()) {
        napi_value trueVal = nullptr;
        if (napi_get_boolean(env, true, &trueVal) == napi_ok && trueVal != nullptr) {
            napi_resolve_deferred(env, deferred, trueVal);
        }
        return promiseObj;
    }

    auto* initTask = new EngineTaskContext();
    initTask->taskType = EngineTaskType::INIT_ENGINE;
    initTask->taskGeneration = g_cancelGeneration.load();
    initTask->deferred = deferred;

    {
        std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
        g_pendingTasks.push_back(initTask);
    }
    PumpNextTaskOnMainThread(env);
    return promiseObj;
}

/**
 * NAPI 导出函数：initEngine() -> boolean（兼容保留，非阻塞触发后台预热）
 */
napi_value NapiInitEngine(napi_env env, napi_callback_info /*info*/) {
    if (!g_isEngineInitialized.load()) {
        auto* initTask = new EngineTaskContext();
        initTask->taskType = EngineTaskType::INIT_ENGINE;
        initTask->taskGeneration = g_cancelGeneration.load();
        {
            std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
            g_pendingTasks.push_back(initTask);
        }
        PumpNextTaskOnMainThread(env);
    }

    napi_value returnValue = nullptr;
    if (napi_get_boolean(env, g_isEngineInitialized.load(), &returnValue) != napi_ok) {
        napi_get_undefined(env, &returnValue);
    }
    return returnValue;
}

/**
 * NAPI 导出函数：newGame() -> void（完全异步非阻塞：立即中止旧搜索并在后台清空置换表）
 */
napi_value NapiNewGame(napi_env env, napi_callback_info /*info*/) {
    CancelPendingSearchesAndAdvanceGeneration(env, true, nullptr);

    napi_value undefinedVal = nullptr;
    napi_get_undefined(env, &undefinedVal);
    return undefinedVal;
}

/**
 * NAPI 导出函数：stopSearch() -> void（立即中止正在进行的搜索并取消排队旧搜索）
 */
napi_value NapiStopSearch(napi_env env, napi_callback_info /*info*/) {
    CancelPendingSearchesAndAdvanceGeneration(env, false, nullptr);

    napi_value undefinedVal = nullptr;
    napi_get_undefined(env, &undefinedVal);
    return undefinedVal;
}

/**
 * NAPI 导出函数：getEngineVersion() -> string
 */
napi_value NapiGetEngineVersion(napi_env env, napi_callback_info /*info*/) {
    const std::string versionText = "Stockfish 11 Native";
    napi_value resultString = nullptr;
    if (napi_create_string_utf8(env, versionText.c_str(), NAPI_AUTO_LENGTH, &resultString) != napi_ok) {
        napi_get_undefined(env, &resultString);
    }
    return resultString;
}

/**
 * NAPI 导出函数：getBestMoveAsync(fen, skillLevel, moveTimeMs, depth) -> Promise<StockfishMoveResult>
 */
napi_value NapiGetBestMoveAsync(napi_env env, napi_callback_info info) {
    size_t argumentCount = 4;
    napi_value arguments[4] = {nullptr, nullptr, nullptr, nullptr};
    if (napi_get_cb_info(env, info, &argumentCount, arguments, nullptr, nullptr) != napi_ok) {
        return CreateResolvedErrorSearchPromise(env, "读取调用参数失败");
    }

    if (argumentCount < 1 || arguments[0] == nullptr) {
        return CreateResolvedErrorSearchPromise(env, "缺少 FEN 局面参数");
    }

    napi_valuetype fenType = napi_undefined;
    if (napi_typeof(env, arguments[0], &fenType) != napi_ok || fenType != napi_string) {
        return CreateResolvedErrorSearchPromise(env, "FEN 参数必须为字符串");
    }

    size_t fenLength = 0;
    if (napi_get_value_string_utf8(env, arguments[0], nullptr, 0, &fenLength) != napi_ok ||
        fenLength == 0 || fenLength > 256) {
        return CreateResolvedErrorSearchPromise(env, "FEN 字符串长度无效");
    }

    std::string fenBuffer(fenLength, '\0');
    size_t copiedLength = 0;
    if (napi_get_value_string_utf8(env, arguments[0], &fenBuffer[0], fenLength + 1, &copiedLength) != napi_ok) {
        return CreateResolvedErrorSearchPromise(env, "读取 FEN 字符串失败");
    }
    fenBuffer.resize(copiedLength);

    int32_t skillValue = 10;
    if (argumentCount >= 2 && arguments[1] != nullptr) {
        napi_valuetype argType = napi_undefined;
        if (napi_typeof(env, arguments[1], &argType) == napi_ok && argType == napi_number) {
            int32_t parsedSkill = 10;
            if (napi_get_value_int32(env, arguments[1], &parsedSkill) == napi_ok) {
                skillValue = parsedSkill;
            }
        }
    }

    int32_t timeMsValue = 600;
    if (argumentCount >= 3 && arguments[2] != nullptr) {
        napi_valuetype argType = napi_undefined;
        if (napi_typeof(env, arguments[2], &argType) == napi_ok && argType == napi_number) {
            int32_t parsedTime = 600;
            if (napi_get_value_int32(env, arguments[2], &parsedTime) == napi_ok) {
                timeMsValue = parsedTime;
            }
        }
    }

    int32_t depthValue = 12;
    if (argumentCount >= 4 && arguments[3] != nullptr) {
        napi_valuetype argType = napi_undefined;
        if (napi_typeof(env, arguments[3], &argType) == napi_ok && argType == napi_number) {
            int32_t parsedDepth = 12;
            if (napi_get_value_int32(env, arguments[3], &parsedDepth) == napi_ok) {
                depthValue = parsedDepth;
            }
        }
    }

    napi_deferred deferred = nullptr;
    napi_value promiseObject = nullptr;
    if (napi_create_promise(env, &deferred, &promiseObject) != napi_ok ||
        deferred == nullptr || promiseObject == nullptr) {
        napi_value undefVal = nullptr;
        napi_get_undefined(env, &undefVal);
        return undefVal;
    }

    auto* searchTask = new EngineTaskContext();
    searchTask->taskType = EngineTaskType::SEARCH_MOVE;
    searchTask->taskGeneration = g_cancelGeneration.load();
    searchTask->deferred = deferred;
    searchTask->inputFen = std::move(fenBuffer);
    searchTask->targetSkillLevel = skillValue;
    searchTask->moveTimeLimitMs = timeMsValue;
    searchTask->maxSearchDepth = depthValue;

    {
        std::lock_guard<std::mutex> queueLock(g_taskQueueMutex);
        g_pendingTasks.push_back(searchTask);
    }

    PumpNextTaskOnMainThread(env);
    return promiseObject;
}

} // namespace

EXTERN_C_START
static napi_value InitStockfishModule(napi_env env, napi_value exports) {
    napi_property_descriptor exportedProperties[] = {
        {"initEngine", nullptr, NapiInitEngine, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"initEngineAsync", nullptr, NapiInitEngineAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"newGame", nullptr, NapiNewGame, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stopSearch", nullptr, NapiStopSearch, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getEngineVersion", nullptr, NapiGetEngineVersion, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"getBestMoveAsync", nullptr, NapiGetBestMoveAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_status status = napi_define_properties(
        env,
        exports,
        sizeof(exportedProperties) / sizeof(exportedProperties[0]),
        exportedProperties
    );
    if (status != napi_ok) {
        OH_LOG_ERROR(LOG_APP, "注册 Stockfish NAPI 导出属性失败, status=%{public}d", static_cast<int>(status));
    }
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
