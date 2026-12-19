#include "plateau_road_network.h"

#include <algorithm>
#include <map>
#include <vector>
#include <set>

namespace godot {
namespace {
using Way = Ref<PLATEAURnWay>;
using Lane = Ref<PLATEAURnLane>;
using Road = Ref<PLATEAURnRoad>;
using Junction = Ref<PLATEAURnIntersection>;
using Edge = Ref<PLATEAURnIntersectionEdge>;
using NodeRef = Ref<PLATEAURnRoadBase>;
using Lanes = TypedArray<PLATEAURnLane>;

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

struct Section {
    Road road;
    bool flipped;

    NodeRef neighbor(bool next) const {
        return next != flipped ? road->get_next() : road->get_prev();
    }

    Lane lane(int index) const {
        return road->get_main_lanes()[flipped ? road->get_main_lane_count() - 1 - index : index];
    }
};

using Group = std::vector<Section>;

// Start at a free end or junction. Do not edit loops or non-reciprocal links.
std::vector<Group> road_groups(const TypedArray<PLATEAURnRoad> &roads) {
    std::set<PLATEAURnRoad *> members, visited;
    for (int i = 0; i < roads.size(); ++i) members.insert(Road(roads[i]).ptr());
    std::vector<Group> groups;
    for (int i = 0; i < roads.size(); ++i) {
        Road road = roads[i];
        if (road.is_null() || visited.count(road.ptr())) continue;
        Road prev = road->get_prev(), next = road->get_next();
        if (prev.is_valid() && next.is_valid()) continue;
        Group group;
        bool flipped = prev.is_valid();
        while (road.is_valid()) {
            if (!members.count(road.ptr()) || !visited.insert(road.ptr()).second) {
                group.clear();
                break;
            }
            group.push_back({road, flipped});
            Road other = group.back().neighbor(true);
            if (other.is_null()) break;
            flipped = other->get_next() == road;
            if (flipped == (other->get_prev() == road)) {
                group.clear();
                break;
            }
            road = other;
        }
        if (!group.empty()) groups.push_back(group);
    }
    return groups;
}

Way road_border(const Lane &lane, bool next) {
    return next != lane->get_is_reversed() ? lane->get_next_border() : lane->get_prev_border();
}

void add_edge_to(const Junction &junction, const Road &road, const Way &border) {
    Edge edge;
    edge.instantiate();
    edge->set_road(road);
    edge->set_border(border);
    junction->add_edge(edge);
}

bool plan_split(const Group &group, float width, std::vector<Lanes> &plan) {
    const int count = group.front().road->get_main_lane_count();
    if (count < 1 || count > MAX_LANES) return false;
    std::vector<int> counts(count, MAX_LANES + 1);
    for (const auto &section : group) {
        if (section.road->get_main_lane_count() != count) return false;
        for (int i = 0; i < count; ++i) {
            auto lane = section.lane(i);
            if (lane.is_null() || !lane->has_both_border() || lane->is_median_lane()) return false;
            const float ratio = lane->calc_min_width() / width;
            if (!Math::is_finite(ratio) || ratio <= 0) return false;
            if (ratio < counts[i]) counts[i] = MAX(1, int(ratio));
        }
    }
    int total = 0;
    for (int n : counts) total += n;
    if (total == count || total > MAX_LANES) return false;

    for (const auto &section : group) {
        Lanes lanes;
        for (int i = 0; i < count; ++i) {
            auto lane = section.lane(i);
            if (counts[i] == 1) {
                lanes.append(lane);
                continue;
            }
            auto parts = lane->split(counts[i]);
            if (parts.is_empty()) return false;
            const bool backwards = lane->get_is_reversed() != section.flipped;
            if (backwards) parts.reverse();
            for (int j = 0; j < parts.size(); ++j) {
                Lane part = parts[j];
                if (count == 1 && section.road->get_median_lane().is_null() &&
                        backwards != (j >= (total + 1) / 2)) part->reverse();
                lanes.append(part);
            }
        }
        if (section.flipped) lanes.reverse();
        plan.push_back(lanes);
    }
    return true;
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

int PLATEAURnModel::split_lanes_by_width(float width, bool rebuild_tracks) {
    if (!Math::is_finite(width) || width <= 0) return 0;
    int changed = 0;
    std::set<PLATEAURnIntersection *> affected;
    for (const auto &group : road_groups(roads_)) {
        std::vector<Lanes> plan;
        if (!plan_split(group, width, plan)) continue;
        for (size_t i = 0; i < group.size(); ++i) {
            auto road = group[i].road;
            auto old = road->get_main_lanes().duplicate();
            for (int j = 0; j < old.size(); ++j) road->remove_main_lane(old[j]);
            for (int j = 0; j < plan[i].size(); ++j) road->add_main_lane(plan[i][j]);
            ++changed;
        }
        for (bool next : {false, true}) {
            const auto &section = next ? group.back() : group.front();
            Junction junction = section.neighbor(next);
            if (junction.is_null()) continue;
            affected.insert(junction.ptr());
            auto edges = junction->get_edges();
            for (int i = edges.size() - 1; i >= 0; --i) {
                Edge edge = edges[i];
                if (edge->get_road() == section.road && !edge->is_median_border()) junction->remove_edge(edge);
            }
            for (int i = 0; i < section.road->get_main_lane_count(); ++i) {
                add_edge_to(junction, section.road, road_border(section.lane(i), next != section.flipped));
            }
        }
    }
    for (auto *junction : affected) {
        if (rebuild_tracks) junction->build_tracks();
        else junction->get_tracks().clear();
    }
    return changed;
}

} // namespace godot
