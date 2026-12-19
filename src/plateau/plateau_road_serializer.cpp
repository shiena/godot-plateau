#include "plateau_road_network.h"

namespace godot {
namespace {
// Store point lists once even when borders are shared by roads and junctions.
struct RoadWriter {
    Dictionary lines, ways, walks;
    Dictionary line_ids, way_ids, walk_ids;

    int way(Ref<PLATEAURnWay> value) {
        if (value.is_null() || value->get_line_string().is_null()) return 0;
        if (way_ids.has(value)) return way_ids[value];
        auto line = value->get_line_string();
        if (!line_ids.has(line)) {
            int id = lines.size() + 1;
            lines[id] = line->get_points();
            line_ids[line] = id;
        }
        Dictionary item;
        item["line"] = line_ids[line];
        item["reversed"] = value->get_is_reversed();
        item["normal"] = value->get_is_reverse_normal();
        int id = ways.size() + 1;
        ways[id] = item;
        way_ids[value] = id;
        return id;
    }

    Array sidewalks(const TypedArray<PLATEAURnSideWalk> &list) {
        Array result;
        for (int i = 0; i < list.size(); ++i) {
            Ref<PLATEAURnSideWalk> walk = list[i];
            if (walk.is_null()) continue;
            if (!walk_ids.has(walk)) {
                Dictionary item;
                item["inside"] = way(walk->get_inside_way());
                item["outside"] = way(walk->get_outside_way());
                item["start"] = way(walk->get_start_edge_way());
                item["end"] = way(walk->get_end_edge_way());
                item["type"] = static_cast<int>(walk->get_lane_type());
                int id = walks.size() + 1;
                walks[id] = item;
                walk_ids[walk] = id;
            }
            result.append(walk_ids[walk]);
        }
        return result;
    }
};

Dictionary dict(Variant value) {
    return value.get_type() == Variant::DICTIONARY ? Dictionary(value) : Dictionary();
}
Array list(Variant value) {
    return value.get_type() == Variant::ARRAY ? Array(value) : Array();
}
void restore_ids(const Ref<PLATEAURnRoadBase> &item, const Dictionary &data) {
    Variant ids = data.get("gml_ids", {});
    if (ids.get_type() == Variant::PACKED_STRING_ARRAY) item->set_gml_ids(ids);
    else item->set_gml_id(data.get("gml_id", ""));
}
int64_t number(Variant value) {
    return value.get_type() == Variant::INT ? static_cast<int64_t>(value) : 0;
}
}

Dictionary PLATEAURnModel::serialize() const {
    RoadWriter writer;
    Dictionary result, roads, junctions;
    result["factory_version"] = factory_version_;
    result["schema"] = 1;
    auto write_road = [&](const Ref<PLATEAURnRoad> &road) {
        Dictionary data;
        data["gml_id"] = road->get_gml_id();
        data["gml_ids"] = road->get_gml_ids();
        data["prev"] = road->get_prev().is_valid() ? road->get_prev()->get_id() : 0;
        data["next"] = road->get_next().is_valid() ? road->get_next()->get_id() : 0;
        data["sidewalks"] = writer.sidewalks(road->get_sidewalks());
        Array rows;
        auto lanes = road->get_main_lanes();
        for (int j = 0; j <= lanes.size(); ++j) {
            Ref<PLATEAURnLane> lane = j == lanes.size() ? road->get_median_lane() : Ref<PLATEAURnLane>(lanes[j]);
            if (lane.is_null()) continue;
            Dictionary row;
            row["left"] = writer.way(lane->get_left_way());
            row["right"] = writer.way(lane->get_right_way());
            row["start"] = writer.way(lane->get_prev_border());
            row["end"] = writer.way(lane->get_next_border());
            row["reversed"] = lane->get_is_reversed();
            row["attributes"] = lane->get_attributes();
            row["median"] = j == lanes.size();
            rows.append(row);
        }
        data["lanes"] = rows;
        return data;
    };
    for (int i = 0; i < roads_.size(); ++i) {
        Ref<PLATEAURnRoad> road = roads_[i];
        if (road.is_valid()) roads[road->get_id()] = write_road(road);
    }
    for (int i = 0; i < intersections_.size(); ++i) {
        Ref<PLATEAURnIntersection> junction = intersections_[i];
        if (junction.is_null()) continue;
        Dictionary data;
        data["gml_id"] = junction->get_gml_id();
        data["gml_ids"] = junction->get_gml_ids();
        if (junction->source_road_.is_valid()) data["source"] = write_road(junction->source_road_);
        Array rows;
        auto edges = junction->get_edges();
        for (int j = 0; j < edges.size(); ++j) {
            Ref<PLATEAURnIntersectionEdge> edge = edges[j];
            if (edge.is_null()) continue;
            Dictionary row;
            row["road"] = edge->get_road().is_valid() ? edge->get_road()->get_id() : 0;
            row["border"] = writer.way(edge->get_border());
            rows.append(row);
        }
        data["edges"] = rows;
        Array turns;
        auto tracks = junction->get_tracks();
        for (int j = 0; j < tracks.size(); ++j) {
            Ref<PLATEAURnTrack> track = tracks[j];
            if (track.is_null()) continue;
            Dictionary row;
            row["from"] = writer.way(track->get_from_border());
            row["to"] = writer.way(track->get_to_border());
            row["turn"] = static_cast<int>(track->get_turn_type());
            row["manual"] = track->is_manual();
            auto curve = track->get_spline();
            PackedVector3Array points;
            if (curve.is_valid()) {
                for (int k = 0; k < curve->get_point_count(); ++k) {
                    points.append(curve->get_point_position(k));
                    points.append(curve->get_point_in(k));
                    points.append(curve->get_point_out(k));
                }
            }
            row["curve"] = points;
            turns.append(row);
        }
        for (int j = 0; j < junction->blocked_.size(); ++j) {
            Ref<PLATEAURnTrack> track = junction->blocked_[j];
            Dictionary row;
            row["from"] = writer.way(track->get_from_border());
            row["to"] = writer.way(track->get_to_border());
            row["blocked"] = true;
            turns.append(row);
        }
        data["tracks"] = turns;
        junctions[junction->get_id()] = data;
    }
    result["roads"] = roads;
    result["junctions"] = junctions;
    result["sidewalks"] = writer.sidewalks(sidewalks_);
    result["walks"] = writer.walks;
    result["ways"] = writer.ways;
    result["lines"] = writer.lines;
    return result;
}

Ref<PLATEAURnModel> PLATEAURnModel::deserialize(const Dictionary &data) {
    Ref<PLATEAURnModel> model;
    model.instantiate();
    if (data.has("factory_version")) model->set_factory_version(data["factory_version"]);
    if (number(data.get("schema", 0)) != 1) return model;
    Dictionary lines, ways, walks, nodes;
    auto each = [](Dictionary table, auto read) {
        Array keys = table.keys();
        for (int i = 0; i < keys.size(); ++i) {
            int64_t id = number(keys[i]);
            if (id > 0 && id < INT64_MAX) read(id, table[keys[i]]);
        }
    };
    each(dict(data.get("lines", {})), [&](int64_t id, Variant value) {
        if (value.get_type() != Variant::PACKED_VECTOR3_ARRAY) return;
        PackedVector3Array points = value;
        if (points.size() < 2) return;
        for (int i = 0; i < points.size(); ++i) if (!points[i].is_finite()) return;
        lines[id] = PLATEAURnLineString::create(points);
    });
    each(dict(data.get("ways", {})), [&](int64_t id, Variant value) {
        Dictionary row = dict(value);
        Ref<PLATEAURnLineString> line = lines.get(number(row.get("line", 0)), {});
        if (line.is_valid()) ways[id] = PLATEAURnWay::create(line, row.get("reversed", false), row.get("normal", false));
    });
    auto way = [&](const Dictionary &row, const String &key) -> Ref<PLATEAURnWay> {
        return ways.get(number(row.get(key, 0)), {});
    };
    each(dict(data.get("walks", {})), [&](int64_t id, Variant value) {
        Dictionary row = dict(value);
        Ref<PLATEAURnSideWalk> walk;
        walk.instantiate();
        walk->set_inside_way(way(row, "inside"));
        walk->set_outside_way(way(row, "outside"));
        walk->set_start_edge_way(way(row, "start"));
        walk->set_end_edge_way(way(row, "end"));
        walk->set_lane_type(static_cast<PLATEAURnSideWalkLaneType>(number(row.get("type",0))));
        walks[id] = walk;
    });
    auto add_walks = [&](auto target, Array refs) {
        for (int i = 0; i < refs.size(); ++i) {
            Ref<PLATEAURnSideWalk> walk = walks.get(number(refs[i]), {});
            if (walk.is_valid()) target->add_sidewalk(walk);
        }
    };
    add_walks(model, list(data.get("sidewalks", {})));
    auto roads = dict(data.get("roads", {}));
    auto junctions = dict(data.get("junctions", {}));
    each(roads, [&](int64_t id, Variant value) {
        if (value.get_type() != Variant::DICTIONARY) return;
        Ref<PLATEAURnRoad> road;
        road.instantiate();
        road->set_id(id);
        model->roads_.append(road);
        nodes[id] = road;
        model->next_id_ = MAX(model->next_id_, id+1);
    });
    auto read_road = [&](const Ref<PLATEAURnRoad> &road, const Dictionary &data) {
        restore_ids(road, data);
        road->set_prev(nodes.get(number(data.get("prev",0)), {}));
        road->set_next(nodes.get(number(data.get("next",0)), {}));
        add_walks(road, list(data.get("sidewalks", {})));
        Array lanes = list(data.get("lanes", {}));
        for (int i = 0; i < lanes.size(); ++i) {
            Dictionary row = dict(lanes[i]);
            auto left = way(row,"left"), right = way(row,"right");
            if (left.is_null() || right.is_null()) continue;
            Ref<PLATEAURnLane> lane;
            lane.instantiate();
            lane->set_left_way(left);
            lane->set_right_way(right);
            lane->set_prev_border(way(row,"start"));
            lane->set_next_border(way(row,"end"));
            lane->set_is_reversed(row.get("reversed",false));
            lane->set_attributes(number(row.get("attributes",0)));
            if (row.get("median",false)) road->set_median_lane(lane);
            else road->add_main_lane(lane);
        }
    };
    each(junctions, [&](int64_t id, Variant value) {
        if (nodes.has(id) || value.get_type() != Variant::DICTIONARY) return;
        Dictionary data = value;
        Ref<PLATEAURnIntersection> junction;
        junction.instantiate();
        junction->set_id(id);
        restore_ids(junction, data);
        auto source = dict(data.get("source", {}));
        if (!source.is_empty()) {
            junction->source_road_.instantiate();
            junction->source_road_->set_id(id);
            read_road(junction->source_road_, source);
        }
        model->intersections_.append(junction);
        nodes[id] = junction;
        model->next_id_ = MAX(model->next_id_, id+1);
        Array edges = list(data.get("edges", {}));
        for (int i = 0; i < edges.size(); ++i) {
            Dictionary row = dict(edges[i]);
            Ref<PLATEAURnRoad> road = nodes.get(number(row.get("road",0)), {});
            auto border = way(row, "border");
            if ((road.is_null() && number(row.get("road", 0)) != 0) || border.is_null()) continue;
            Ref<PLATEAURnIntersectionEdge> edge;
            edge.instantiate();
            edge->set_road(road);
            edge->set_border(border);
            junction->add_edge(edge);
        }
        Array tracks = list(data.get("tracks", {}));
        for (int i = 0; i < tracks.size(); ++i) {
            Dictionary row = dict(tracks[i]);
            auto from = way(row,"from"), to = way(row,"to");
            if (from.is_null() || to.is_null()) continue;
            Ref<PLATEAURnTrack> track;
            track.instantiate();
            track->set_from_border(from);
            track->set_to_border(to);
            track->set_turn_type(static_cast<PLATEAURnTurnType>(number(row.get("turn", 0))));
            Variant raw = row.get("curve", {});
            if (raw.get_type() == Variant::PACKED_VECTOR3_ARRAY) {
                PackedVector3Array points = raw;
                Ref<Curve3D> curve;
                curve.instantiate();
                for (int k = 0; k+2 < points.size(); k += 3) curve->add_point(points[k], points[k+1], points[k+2]);
                track->set_spline(curve);
            }
            if (row.get("blocked", false)) {
                junction->blocked_.append(track);
            } else {
                if (!bool(row.get("manual", true)) && track->get_spline().is_valid() &&
                        track->get_spline()->get_point_count() == 2) track->mark_generated();
                junction->add_track(track);
            }
        }
    });
    each(roads, [&](int64_t id, Variant value) {
        Ref<PLATEAURnRoad> road = nodes.get(id, {});
        if (road.is_null()) return;
        Dictionary data = dict(value);
        read_road(road, data);
    });
    return model;
}
} // namespace godot
