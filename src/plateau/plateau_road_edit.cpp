#include "plateau_road_network.h"

#include <algorithm>
#include <set>
#include <vector>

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

bool coincident(const Vector3 &a, const Vector3 &b) {
    return a.distance_squared_to(b) <= 0.001f * 0.001f;
}

Way join_ways(const Way &a, const Way &b) {
    PackedVector3Array points;
    for (int i = 0; i < a->get_point_count(); ++i) points.append(a->get_point(i));
    for (int i = 1; i < b->get_point_count(); ++i) points.append(b->get_point(i));
    auto result = make_way(points);
    result->set_is_reverse_normal(a->get_is_reverse_normal());
    return result;
}

bool touches(const Way &edge, const Vector3 &point) {
    return usable(edge) && (coincident(end_point(edge, false), point) || coincident(end_point(edge, true), point));
}

struct WalkOutline {
    Way inside, outside, start, end;

    explicit WalkOutline(const PLATEAURnSideWalk &walk) :
            inside(walk.get_inside_way()), outside(walk.get_outside_way()),
            start(walk.get_start_edge_way()), end(walk.get_end_edge_way()) {}

    bool align() {
        if (!valid_line(inside) || !valid_line(outside)) return false;
        for (auto *side : {&inside, &outside}) {
            if (touches(start, end_point(*side, true)) || touches(end, end_point(*side, false))) {
                *side = (*side)->reversed_way();
            }
            if ((start.is_valid() && !touches(start, end_point(*side, false))) ||
                    (end.is_valid() && !touches(end, end_point(*side, true)))) return false;
        }
        return !coincident(end_point(inside, false), end_point(outside, false)) &&
                !coincident(end_point(inside, true), end_point(outside, true));
    }

    bool matches(const WalkOutline &other, bool a, bool b) const {
        return coincident(end_point(inside, a), end_point(other.inside, b)) &&
                coincident(end_point(outside, a), end_point(other.outside, b));
    }

    void reverse() {
        if (inside.is_valid()) inside = inside->reversed_way();
        if (outside.is_valid()) outside = outside->reversed_way();
        std::swap(start, end);
    }

    void apply(PLATEAURnSideWalk &walk) const {
        walk.set_inside_way(inside);
        walk.set_outside_way(outside);
        walk.set_start_edge_way(start);
        walk.set_end_edge_way(end);
    }
};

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

Way side_in_direction(const Lane &lane, bool left, bool backwards) {
    auto side = (left != backwards) ? lane->get_left_way() : lane->get_right_way();
    return backwards && side.is_valid() ? side->reversed_way() : side;
}

bool append_side(PackedVector3Array &points, const Way &side) {
    if (!valid_line(side)) return false;
    if (!points.is_empty() && !coincident(points[points.size() - 1], end_point(side, false))) return false;
    for (int i = points.is_empty() ? 0 : 1; i < side->get_point_count(); ++i) points.append(side->get_point(i));
    return true;
}

Lane merge_lane(const Group &group, int index, const Way &shared_right) {
    PackedVector3Array left, right;
    Way start, finish;
    int64_t attributes = 0;
    bool reversed = false;
    for (const auto &section : group) {
        auto lane = index < 0 ? section.road->get_median_lane() : section.lane(index);
        if (lane.is_null() || !lane->has_both_border()) return {};
        const bool backwards = section.flipped != lane->get_is_reversed();
        if (start.is_null()) {
            start = road_border(lane, section.flipped);
            attributes = lane->get_attributes();
            reversed = backwards;
        }
        if (attributes != lane->get_attributes() ||
                (backwards != reversed && section.road->get_main_lane_count() > 1 && index >= 0)) return {};
        if (!append_side(left, side_in_direction(lane, true, backwards)) ||
                !append_side(right, side_in_direction(lane, false, backwards))) return {};
        finish = road_border(lane, !section.flipped);
    }
    Lane merged;
    merged.instantiate();
    auto inner = make_way(left);
    if (shared_right.is_valid() && shared_right->get_point_count() == left.size()) {
        bool same = true;
        for (int i = 0; i < left.size(); ++i) same &= coincident(shared_right->get_point(i), left[i]);
        if (same) inner = shared_right;
    }
    merged->set_left_way(inner);
    merged->set_right_way(make_way(right));
    merged->set_prev_border(oriented(start, left[0], right[0]));
    merged->set_next_border(oriented(finish, left[left.size() - 1], right[right.size() - 1]));
    merged->set_attributes(attributes);
    if (reversed) merged->reverse();
    return merged;
}

using Walk = Ref<PLATEAURnSideWalk>;

void collect_walks(const Section &section, std::vector<Walk> &walks) {
    auto source = section.road->get_sidewalks();
    for (int i = 0; i < source.size(); ++i) {
        Walk walk = source[i];
        if (walk.is_null()) continue;
        Walk copy;
        copy.instantiate();
        WalkOutline(*walk.ptr()).apply(*copy.ptr());
        auto type = walk->get_lane_type();
        if (section.flipped && type != SIDEWALK_UNDEFINED) {
            type = type == SIDEWALK_LEFT_LANE ? SIDEWALK_RIGHT_LANE : SIDEWALK_LEFT_LANE;
        }
        copy->set_lane_type(type);
        auto merged = std::any_of(walks.begin(), walks.end(), [&](const Walk &other) {
            return other->try_merge_neighbor(copy);
        });
        if (!merged) walks.push_back(copy);
    }
}

bool merge_group(const Group &group) {
    if (group.size() < 2) return false;
    const auto first = group.front().road;
    const auto prev = group.front().neighbor(false), next = group.back().neighbor(true);
    if (prev.is_valid() && prev == next) return false;
    const int count = first->get_main_lane_count();
    const bool has_median = first->get_median_lane().is_valid();
    if (count < 1) return false;
    for (const auto &section : group) {
        if (section.road->get_main_lane_count() != count ||
                section.road->get_median_lane().is_valid() != has_median) return false;
    }
    Lane median;
    if (has_median) {
        median = merge_lane(group, -1, {});
        if (median.is_null()) return false;
    }
    Lanes lanes;
    Way shared;
    for (int i = 0; i < count; ++i) {
        auto lane = merge_lane(group, i, shared);
        if (lane.is_null()) return false;
        shared = side_in_direction(lane, false, lane->get_is_reversed());
        lanes.append(lane);
    }
    PackedStringArray ids;
    std::vector<Walk> walks;
    for (const auto &section : group) {
        const auto sources = section.road->get_gml_ids();
        for (int i = 0; i < sources.size(); ++i) {
            const auto &id = sources[section.flipped ? sources.size() - i - 1 : i];
            if (!ids.has(id)) ids.append(id);
        }
        collect_walks(section, walks);
    }

    // Publish only after every seam has been checked. The outer border lines
    // stay alive, so custom intersection tracks remain valid.
    first->set_gml_ids(ids);
    first->set_prev(prev);
    first->set_next(next);
    first->set_median_lane(median);
    auto old = first->get_main_lanes().duplicate();
    for (int i = 0; i < count; ++i) first->remove_main_lane(old[i]);
    for (int i = 0; i < count; ++i) first->add_main_lane(lanes[i]);
    first->get_sidewalks().clear();
    for (const auto &walk : walks) first->add_sidewalk(walk);
    Junction junction = next;
    if (junction.is_valid()) {
        auto edges = junction->get_edges();
        for (int i = 0; i < edges.size(); ++i) {
            Edge edge = edges[i];
            if (edge->get_road() == group.back().road) edge->set_road(first);
        }
    }
    return true;
}

bool connected_end(const Road &arm, const NodeRef &center, bool &next) {
    if (arm.is_null()) return false;
    next = arm->get_next() == center;
    return (arm->get_prev() == center) != next;
}

void connect_arm(const Road &arm, bool next, const NodeRef &center) {
    if (next) arm->set_next(center);
    else arm->set_prev(center);
}

bool complete(const Road &road) {
    if (road.is_null() || road->get_main_lane_count() == 0) return false;
    auto lanes = road->get_main_lanes();
    for (int i = 0; i <= lanes.size(); ++i) {
        Lane lane = i == lanes.size() ? road->get_median_lane() : Lane(lanes[i]);
        if (i == lanes.size() && lane.is_null()) break;
        if (lane.is_null() || !valid_line(lane->get_left_way()) || !valid_line(lane->get_right_way()) ||
                !valid_line(lane->get_prev_border()) || !valid_line(lane->get_next_border())) return false;
    }
    return true;
}

// Check that every arm has exactly one edge for each of its lane ends.
bool check_arm(const Road &arm, const Junction &junction, bool &at_end) {
    if (!complete(arm) || !connected_end(arm, junction, at_end)) return false;
    std::set<PLATEAURnLineString *> ends;
    auto lanes = arm->get_main_lanes();
    for (int i = 0; i <= lanes.size(); ++i) {
        Lane lane = i == lanes.size() ? arm->get_median_lane() : Lane(lanes[i]);
        if (lane.is_valid()) ends.insert(road_border(lane, at_end)->get_line_string().ptr());
    }
    auto edges = junction->get_borders();
    for (int i = 0; i < edges.size(); ++i) {
        Edge edge = edges[i];
        if (edge->get_road() != arm) continue;
        if (!valid_line(edge->get_border()) || !ends.erase(edge->get_border()->get_line_string().ptr())) return false;
    }
    return ends.empty();
}

Way straight_side(const Vector3 &start, const Vector3 &end) {
    PackedVector3Array points;
    points.append(start);
    points.append(end);
    return make_way(points);
}

// Both sections are viewed along the axis of the new road.
Road bridge_arms(const Section &a, const Section &b) {
    const int count = a.road->get_main_lane_count();
    if (count != b.road->get_main_lane_count() || a.road->get_median_lane().is_valid() ||
            b.road->get_median_lane().is_valid()) return {};
    Road road;
    road.instantiate();
    Way shared;
    for (int i = 0; i < count; ++i) {
        auto first = a.lane(i), second = b.lane(i);
        const bool reverse_a = a.flipped != first->get_is_reversed();
        const bool reverse_b = b.flipped != second->get_is_reversed();
        if (count > 1 && reverse_a != reverse_b) return {};
        auto start = road_border(first, !a.flipped), end = road_border(second, b.flipped);
        if (reverse_a) start = start->reversed_way();
        if (reverse_b) end = end->reversed_way();
        const Vector3 l0 = end_point(start, false), r0 = end_point(start, true);
        const Vector3 l1 = end_point(end, false), r1 = end_point(end, true);
        if (coincident(l0, l1) || coincident(r0, r1) || (r0 - l0).dot(r1 - l1) <= 0) return {};
        if (shared.is_valid() && (!coincident(end_point(shared, false), l0) ||
                !coincident(end_point(shared, true), l1))) return {};
        Lane lane;
        lane.instantiate();
        lane->set_left_way(shared.is_valid() ? shared : straight_side(l0, l1));
        shared = straight_side(r0, r1);
        lane->set_right_way(shared);
        lane->set_prev_border(start);
        lane->set_next_border(end);
        lane->set_attributes(first->get_attributes() & second->get_attributes());
        if (reverse_a && count > 1) lane->reverse();
        road->add_main_lane(lane);
    }
    return road;
}

bool plan_split(const Group &group, float width, std::vector<Lanes> &plan) {
    const auto prev = group.front().neighbor(false);
    if (prev.is_valid() && prev == group.back().neighbor(true)) return false;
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

void PLATEAURnSideWalk::align() {
    WalkOutline outline(*this);
    if (outline.align()) outline.apply(*this);
}

void PLATEAURnSideWalk::reverse() {
    WalkOutline outline(*this);
    outline.reverse();
    outline.apply(*this);
}

bool PLATEAURnSideWalk::try_merge_neighbor(const Ref<PLATEAURnSideWalk> &other) {
    if (other.is_null() || other.ptr() == this) return false;
    if (lane_type_ != SIDEWALK_UNDEFINED && other->lane_type_ != SIDEWALK_UNDEFINED &&
            lane_type_ != other->lane_type_) return false;
    WalkOutline a(*this), b(*other.ptr());
    if (!a.align() || !b.align()) return false;
    for (bool tail : {true, false}) {
        for (bool other_tail : {false, true}) {
            if (!a.matches(b, tail, other_tail)) continue;
            if (a.matches(b, !tail, !other_tail)) return false;
            if (tail == other_tail) b.reverse();
            if (!tail) std::swap(a, b);
            inside_way_ = join_ways(a.inside, b.inside);
            outside_way_ = join_ways(a.outside, b.outside);
            start_edge_way_ = a.start;
            end_edge_way_ = b.end;
            if (lane_type_ == SIDEWALK_UNDEFINED) lane_type_ = other->lane_type_;
            return true;
        }
    }
    return false;
}

int PLATEAURnModel::merge_road_groups() {
    int removed = 0;
    for (const auto &group : road_groups(roads_)) {
        if (!merge_group(group)) continue;
        Junction junction = group.back().neighbor(true);
        if (junction.is_valid() && junction->source_road_.is_valid()) {
            auto source = junction->source_road_;
            if (source->get_prev() == group.back().road) source->set_prev(group.front().road);
            if (source->get_next() == group.back().road) source->set_next(group.front().road);
        }
        for (size_t i = 1; i < group.size(); ++i) {
            auto road = group[i].road;
            road->set_prev({});
            road->set_next({});
            remove_road(road);
            ++removed;
        }
    }
    return removed;
}

Ref<PLATEAURnIntersection> PLATEAURnModel::convert_road_to_intersection(const Road &road, bool build_tracks) {
    if (!roads_.has(road) || !complete(road)) return {};
    if (road->get_prev().is_valid() && road->get_prev() == road->get_next()) return {};
    Junction junction;
    junction.instantiate();
    junction->set_id(road->get_id());
    junction->set_gml_ids(road->get_gml_ids());

    bool arm_ends[2] = {};
    for (bool next : {false, true}) {
        NodeRef neighbor = next ? road->get_next() : road->get_prev();
        Road arm = neighbor;
        if (neighbor.is_valid() && (arm == road || !roads_.has(arm) || !complete(arm) ||
                !connected_end(arm, road, arm_ends[next]))) return {};
        // A terminal cap is part of the outline but cannot carry traffic.
        auto side = arm.is_valid() ? arm : road;
        auto lanes = side->get_main_lanes();
        for (int i = 0; i <= lanes.size(); ++i) {
            Lane lane = i == lanes.size() ? side->get_median_lane() : Lane(lanes[i]);
            if (lane.is_valid()) add_edge_to(junction, arm, road_border(lane, arm.is_valid() ? arm_ends[next] : next));
        }
    }
    add_edge_to(junction, {}, road->get_merged_side_way(true));
    add_edge_to(junction, {}, road->get_merged_side_way(false)->reversed_way());

    // Preserve geometry separately from the active road list and its connections.
    auto &source = junction->source_road_;
    source.instantiate();
    source->set_id(road->get_id());
    source->set_gml_ids(road->get_gml_ids());
    source->set_prev(road->get_prev());
    source->set_next(road->get_next());
    auto lanes = road->get_main_lanes();
    for (int i = 0; i <= lanes.size(); ++i) {
        Lane lane = i == lanes.size() ? road->get_median_lane() : Lane(lanes[i]);
        if (lane.is_null()) continue;
        Lane copy;
        copy.instantiate();
        copy->set_left_way(lane->get_left_way());
        copy->set_right_way(lane->get_right_way());
        copy->set_prev_border(lane->get_prev_border());
        copy->set_next_border(lane->get_next_border());
        copy->set_is_reversed(lane->get_is_reversed());
        copy->set_attributes(lane->get_attributes());
        if (i == lanes.size()) source->set_median_lane(copy);
        else source->add_main_lane(copy);
    }
    auto walks = road->get_sidewalks();
    for (int i = 0; i < walks.size(); ++i) source->add_sidewalk(walks[i]);

    for (bool next : {false, true}) {
        Road arm = next ? road->get_next() : road->get_prev();
        if (arm.is_valid()) connect_arm(arm, arm_ends[next], junction);
    }
    road->set_prev({});
    road->set_next({});
    remove_road(road);
    intersections_.append(junction);
    if (build_tracks) junction->build_tracks();
    return junction;
}

Ref<PLATEAURnRoad> PLATEAURnModel::convert_intersection_to_road(const Junction &junction) {
    if (junction.is_null() || !intersections_.has(junction)) return {};
    std::vector<Road> arms;
    for (int i = 0; i < roads_.size(); ++i) {
        Road arm = roads_[i];
        if (arm.is_valid() && (arm->get_next() == junction || arm->get_prev() == junction)) arms.push_back(arm);
    }
    if (arms.size() > 2) return {};
    const auto edges = junction->get_borders();
    for (int i = 0; i < edges.size(); ++i) {
        Edge edge = edges[i];
        if (std::find(arms.begin(), arms.end(), edge->get_road()) == arms.end()) return {};
    }

    Road road = junction->source_road_;
    Road prev, next;
    if (road.is_valid()) {
        if (!complete(road)) return {};
        prev = road->get_prev();
        next = road->get_next();
        if (arms.size() != size_t(prev.is_valid()) + size_t(next.is_valid())) return {};
        for (const auto &arm : arms) {
            if ((arm != prev && arm != next) || arm->get_main_lane_count() != road->get_main_lane_count()) return {};
        }
    } else {
        if (arms.size() != 2) return {};
        prev = arms[0];
        next = arms[1];
        if (prev->get_prev() == junction && next->get_next() == junction) std::swap(prev, next);
    }

    bool prev_end = false, next_end = false;
    if (prev.is_valid() && !check_arm(prev, junction, prev_end)) return {};
    if (next.is_valid() && !check_arm(next, junction, next_end)) return {};
    if (road.is_null()) {
        road = bridge_arms({prev, !prev_end}, {next, next_end});
        if (road.is_null()) return {};
    }

    road->set_id(junction->get_id());
    road->set_gml_ids(junction->get_gml_ids());
    road->set_prev(prev);
    road->set_next(next);
    if (prev.is_valid()) connect_arm(prev, prev_end, road);
    if (next.is_valid()) connect_arm(next, next_end, road);
    junction->source_road_.unref();
    junction->get_tracks().clear();
    junction->get_edges().clear();
    remove_intersection(junction);
    roads_.append(road);
    return road;
}

} // namespace godot
