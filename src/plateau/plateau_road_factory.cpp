#include "plateau_road_network.h"
#include "plateau_city_model.h"

#include <algorithm>
#include <cmath>
#include <map>
#include <set>
#include <tuple>
#include <vector>

namespace godot {
namespace {
using Key = std::tuple<int64_t, int64_t, int64_t>;
Key key(Vector3 v, double scale) {
    return {std::llround(v.x * scale), std::llround(v.y * scale), std::llround(v.z * scale)};
}

Ref<PLATEAURnWay> way(const std::vector<Vector3> &points) {
    Ref<PLATEAURnLineString> line;
    line.instantiate();
    for (auto point : points) line->add_point_or_skip(point);
    return PLATEAURnWay::create(line);
}

struct End {
    Ref<PLATEAURnRoad> road;
    Ref<PLATEAURnWay> border;
    bool next;

    void connect(const Ref<PLATEAURnRoadBase> &neighbor) const {
        if (next) road->set_next(neighbor);
        else road->set_prev(neighbor);
    }
};

using Endpoints = std::map<Key, std::vector<End>>;

// Remove internal triangle edges, welding coincident texture seam vertices.
struct Footprint {
    std::map<Key, int> welded;
    std::vector<Vector3> vertices;
    std::map<std::pair<int,int>, int> edges;

    int vertex(Vector3 p) {
        const auto entry = welded.emplace(key(p, 1000), static_cast<int>(vertices.size()));
        if (entry.second) vertices.push_back(p);
        return entry.first->second;
    }

    void triangle(const Vector3 *p) {
        for (int i = 0; i < 3; ++i) {
            int a = vertex(p[i]), b = vertex(p[(i + 1) % 3]);
            if (a != b) ++edges[std::minmax(a, b)];
        }
    }

    std::vector<Vector3> outline() const {
        std::map<int,std::vector<int>> neighbors;
        for (const auto &edge : edges) {
            if (edge.second != 1) continue;
            auto a = edge.first.first, b = edge.first.second;
            neighbors[a].push_back(b);
            neighbors[b].push_back(a);
        }
        std::vector<Vector3> result;
        double largest = 0;
        while (!neighbors.empty()) {
            int start = neighbors.begin()->first, current = start, previous = -1;
            std::vector<Vector3> points;
            double area = 0;
            do {
                auto item = neighbors.find(current);
                if (item == neighbors.end()) break;
                const auto &adj = item->second;
                const int next = adj.size() == 2 ? (adj[0] == previous ? adj[1] : adj[0]) : -1;
                neighbors.erase(item);
                if (next < 0) break;
                points.push_back(vertices[current]);
                area += vertices[current].cross(vertices[next]).y;
                previous = current;
                current = next;
            } while (current != start);
            if (current == start && std::abs(area) > largest) {
                largest = std::abs(area);
                result = points;
            }
        }
        return result;
    }
};

void build_road(const Footprint &surface, const String &id, PLATEAURnModel &model, Endpoints &endpoints) {
    auto ring = surface.outline();
    const int n = static_cast<int>(ring.size());
    if (n < 4) return;
    // Estimate the longitudinal axis of the LOD1 strip, then trace both actual side boundaries.
    Vector3 center;
    for (auto p : ring) center += p;
    center /= n;
    double xy = 0, diff = 0;
    for (auto point : ring) {
        const auto p = point - center;
        xy += p.x * p.z;
        diff += p.x * p.x - p.z * p.z;
    }
    double angle = std::atan2(2 * xy, diff) / 2;
    Vector3 axis(std::cos(angle), 0, std::sin(angle));
    int start = 0, end = 0;
    auto mid = [&](int i) { return (ring[i] + ring[(i + 1) % n]) * 0.5f; };
    for (int i = 1; i < n; ++i) {
        if (mid(i).dot(axis) < mid(start).dot(axis)) start = i;
        if (mid(i).dot(axis) > mid(end).dot(axis)) end = i;
    }
    if (start == end || (start+1)%n == end || (end+1)%n == start) return;
    std::vector<Vector3> left, right;
    for (int i = (start + 1) % n; i != (end + 1) % n; i = (i+1)%n) left.push_back(ring[i]);
    for (int i = start; i != end; i = (i+n-1)%n) right.push_back(ring[i]);
    if ((right.front() - left.front()).dot(axis.cross(Vector3(0,1,0))) < 0) left.swap(right);
    Ref<PLATEAURnRoad> road;
    road.instantiate();
    road->set_gml_id(id);
    Ref<PLATEAURnLane> lane;
    lane.instantiate();
    lane->set_left_way(way(left));
    lane->set_right_way(way(right));
    lane->set_prev_border(way({left.front(), right.front()}));
    lane->set_next_border(way({left.back(), right.back()}));
    road->add_main_lane(lane);
    model.add_road(road);
    for (bool next : {false, true}) {
        auto border = next ? lane->get_next_border() : lane->get_prev_border();
        endpoints[key(border->get_lerp_point(0.5f), 10)].push_back({road, border, next});
    }
}

void collect(const Ref<PLATEAUMeshData> &item, Transform3D transform, PLATEAURnModel &model, Endpoints &ends) {
    if (item.is_null() || (item->get_name().begins_with("LOD") && item->get_name() != "LOD1")) return;
    transform = transform * item->get_transform();
    Ref<ArrayMesh> mesh = item->get_mesh();
    if (mesh.is_valid() && (!item->get_city_object_type() || (item->get_city_object_type() & COT_Road))) {
        const Dictionary ids = item->get_city_object_index_map();
        std::map<String, Footprint> surfaces;
        for (int s = 0; s < mesh->get_surface_count(); ++s) {
            if (mesh->surface_get_primitive_type(s) != Mesh::PRIMITIVE_TRIANGLES) continue;
            Array arrays = mesh->surface_get_arrays(s);
            const PackedVector3Array points = arrays[Mesh::ARRAY_VERTEX];
            const PackedInt32Array indices = arrays[Mesh::ARRAY_INDEX];
            const PackedVector2Array uv = arrays[Mesh::ARRAY_TEX_UV2];
            const int count = indices.is_empty() ? points.size() : indices.size();
            for (int f = 0; f+2 < count; f += 3) {
                Vector3 face[3];
                for (int j = 0; j < 3; ++j) face[j] = transform.xform(points[indices.is_empty() ? f+j : indices[f+j]]);
                String id = item->get_gml_id();
                if (!uv.is_empty()) {
                    Vector2i index(Math::round(uv[indices.is_empty() ? f : indices[f]].x), -1);
                    if (ids.has(index)) id = ids[index];
                }
                surfaces[id.is_empty() ? item->get_name() : id].triangle(face);
            }
        }
        for (const auto &pair : surfaces) build_road(pair.second, pair.first, model, ends);
    }
    for (int i = 0; i < item->get_child_count(); ++i) collect(item->get_child(i), transform, model, ends);
}
}

Ref<PLATEAURnModel> PLATEAURnModel::create_from_mesh_data(const TypedArray<PLATEAUMeshData> &data) {
    Ref<PLATEAURnModel> model;
    model.instantiate();
    Endpoints endpoints;
    for (int i = 0; i < data.size(); ++i) collect(data[i], Transform3D(), *model.ptr(), endpoints);
    // CityGML can represent a junction as its own polygon. Match incoming end caps
    // against all of its boundary edges, including the two estimated side ways.
    const auto roads = model->get_roads().duplicate();
    std::set<int64_t> removed;
    for (int i = 0; i < roads.size(); ++i) {
        Ref<PLATEAURnRoad> road = roads[i];
        if (road->get_prev().is_valid() || road->get_next().is_valid()) continue;
        Ref<PLATEAURnLane> lane = road->get_main_lanes()[0];
        std::map<int64_t,End> arms;
        for (auto side : {lane->get_prev_border(), lane->get_next_border(), lane->get_left_way(), lane->get_right_way()}) {
            for (int j = 1; j < side->get_point_count(); ++j) {
                const auto a = side->get_point(j-1), b = side->get_point(j);
                auto found = endpoints.find(key((a+b)*0.5f, 10));
                if (found == endpoints.end()) continue;
                for (const auto &end : found->second) {
                    if (end.road == road || removed.count(end.road->get_id())) continue;
                    if ((end.next ? end.road->get_next() : end.road->get_prev()).is_valid()) continue;
                    auto p = end.border->get_point(0), q = end.border->get_point(1);
                    if ((a.distance_to(p) < 0.1 && b.distance_to(q) < 0.1) ||
                        (a.distance_to(q) < 0.1 && b.distance_to(p) < 0.1)) {
                        arms.emplace(end.road->get_id(), end);
                    }
                }
            }
        }
        if (arms.size() < 3) continue;
        Ref<PLATEAURnIntersection> junction;
        junction.instantiate();
        junction->set_gml_id(road->get_gml_id());
        model->add_intersection(junction);
        for (const auto &arm : arms) {
            arm.second.connect(junction);
            Ref<PLATEAURnIntersectionEdge> edge;
            edge.instantiate();
            edge->set_road(arm.second.road);
            edge->set_border(arm.second.border);
            junction->add_edge(edge);
        }
        junction->build_tracks();
        removed.insert(road->get_id());
        model->remove_road(road);
    }
    for (const auto &pair : endpoints) {
        std::vector<End> ends;
        for (const auto &end : pair.second) {
            if (!removed.count(end.road->get_id()) && !(end.next ? end.road->get_next() : end.road->get_prev()).is_valid()) {
                ends.push_back(end);
            }
        }
        if (ends.size() == 2 && ends[0].road != ends[1].road) {
            ends[0].connect(ends[1].road);
            ends[1].connect(ends[0].road);
        } else if (ends.size() > 2) {
            Ref<PLATEAURnIntersection> junction;
            junction.instantiate();
            model->add_intersection(junction);
            for (const auto &end : ends) {
                end.connect(junction);
                Ref<PLATEAURnIntersectionEdge> edge;
                edge.instantiate();
                edge->set_road(end.road);
                edge->set_border(end.border);
                junction->add_edge(edge);
            }
            junction->build_tracks();
        }
    }
    return model;
}
} // namespace godot
