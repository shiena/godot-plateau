#pragma once

#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <godot_cpp/variant/callable.hpp>

#include <atomic>

namespace godot {

// One outstanding operation per SDK resource. The main thread submits and
// finalizes the work. Only the processing flag is read across threads.
class PLATEAUAsyncJob {
    std::atomic<bool> busy_{false};
    WorkerThreadPool::TaskID task_ = WorkerThreadPool::INVALID_TASK_ID;

public:
    bool busy() const { return busy_.load(); }

    bool start(const Callable &work, const String &description) {
        busy_.store(true);
        task_ = WorkerThreadPool::get_singleton()->add_task(work, false, description);
        if (task_ == WorkerThreadPool::INVALID_TASK_ID) {
            busy_.store(false);
            return false;
        }
        return true;
    }

    // Wait before consuming worker output. Release the slot after applying
    // results so a completion handler can start the next operation immediately.
    template <typename Apply>
    void finish(Apply apply) {
        WorkerThreadPool::get_singleton()->wait_for_task_completion(task_);
        task_ = WorkerThreadPool::INVALID_TASK_ID;
        apply();
        busy_.store(false);
    }
};

} // namespace godot
