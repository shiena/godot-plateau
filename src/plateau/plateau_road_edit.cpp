#include "plateau_road_network.h"

namespace godot {
namespace {
using Way = Ref<PLATEAURnWay>;
using Lane = Ref<PLATEAURnLane>;
using Road = Ref<PLATEAURnRoad>;

bool usable(const Way &way) {
    return way.is_valid() && way->get_point_count() >= 2;
}

Vector3 end_point(const Way &way, bool last) {
    return way->get_point(last ? way->get_point_count() - 1 : 0);
}

Way oriented(const Way &way, const Vector3 &start, const Vector3 &end) {
    if (!usable(way)) return way;
    const auto a = end_point(way, false), b = end_point(way, true);
    return (b - a).dot(end - start) < 0 ? way->reversed_way() : way;
}
} // namespace

void PLATEAURnRoad::align_lane_borders() {
    for (int i = 0; i <= main_lanes_.size(); ++i) {
        Lane lane = i == main_lanes_.size() ? median_lane_ : Lane(main_lanes_[i]);
        if (lane.is_null()) continue;
        auto left = lane->get_left_way(), right = lane->get_right_way();
        if (!usable(left) || !usable(right)) continue;
        lane->set_prev_border(oriented(lane->get_prev_border(), end_point(left, false), end_point(right, false)));
        lane->set_next_border(oriented(lane->get_next_border(), end_point(left, true), end_point(right, true)));
    }
}

} // namespace godot
