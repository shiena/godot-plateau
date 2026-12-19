#include "plateau_road_network.h"

#include <set>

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
// Bound allocations before turning a user-supplied count into geometry and tracks.
constexpr int MAX_LANES = 64;

bool valid_line(const Way &way) {
    if (!usable(way)) return false;
    const auto length = way->calc_length();
    return Math::is_finite(length) && length > CMP_EPSILON;
}

Way make_way(const PackedVector3Array &points) {
    return PLATEAURnWay::create(PLATEAURnLineString::create(points));
}

// Keep original vertices inside each slice of a polyline.
Way slice(const Way &way, float start, float end) {
    const float length = way->calc_length();
    float distance = 0;
    PackedVector3Array points;
    points.append(way->get_lerp_point(start));
    for (int i = 1; i + 1 < way->get_point_count(); ++i) {
        distance += way->get_point(i - 1).distance_to(way->get_point(i));
        if (distance > start * length && distance < end * length) points.append(way->get_point(i));
    }
    points.append(way->get_lerp_point(end));
    return make_way(points);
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

TypedArray<PLATEAURnLane> PLATEAURnLane::split(int split_num) const {
    if (split_num < 2 || split_num > MAX_LANES || !valid_line(left_way_) || !valid_line(right_way_) ||
            !valid_line(prev_border_) || !valid_line(next_border_)) return {};

    auto start = oriented(prev_border_, end_point(left_way_, false), end_point(right_way_, false));
    auto finish = oriented(next_border_, end_point(left_way_, true), end_point(right_way_, true));
    std::set<float> stations;
    for (const auto &side : {left_way_, right_way_}) {
        const bool right = side == right_way_;
        if (!end_point(side, false).is_equal_approx(end_point(start, right)) ||
                !end_point(side, true).is_equal_approx(end_point(finish, right))) return {};
        const float length = side->calc_length();
        float distance = 0;
        for (int i = 1; i + 1 < side->get_point_count(); ++i) {
            distance += side->get_point(i - 1).distance_to(side->get_point(i));
            if (distance > 0 && distance < length) stations.insert(distance / length);
        }
    }
    TypedArray<PLATEAURnLane> result;
    auto left = left_way_;
    for (int i = 0; i < split_num; ++i) {
        float a = float(i) / split_num, b = float(i + 1) / split_num;
        auto right = right_way_;
        if (i + 1 < split_num) {
            PackedVector3Array points;
            points.append(start->get_lerp_point(b));
            for (float t : stations) {
                points.append(left_way_->get_lerp_point(t).lerp(right_way_->get_lerp_point(t), b));
            }
            points.append(finish->get_lerp_point(b));
            right = make_way(points);
            if (!valid_line(right)) return {};
        }
        Lane part;
        part.instantiate();
        part->set_left_way(left);
        part->set_right_way(right);
        part->set_prev_border(slice(start, a, b));
        part->set_next_border(slice(finish, a, b));
        part->set_is_reversed(is_reversed_);
        part->set_attributes(attributes_);
        result.append(part);
        left = right;
    }
    return result;
}

} // namespace godot
