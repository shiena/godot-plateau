#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/typed_array.hpp>

#include <plateau/granularity_convert/granularity_converter.h>
#include <plateau/polygon_mesh/model.h>

#include "plateau_city_model.h"

namespace godot {

// Granularity types for conversion
enum PLATEAUConvertGranularity : int {
    // Atomic feature (LOD2/3 components)
    CONVERT_GRANULARITY_ATOMIC = 0,
    // Primary feature (building, road, etc.)
    CONVERT_GRANULARITY_PRIMARY = 1,
    // City model area (entire GML file)
    CONVERT_GRANULARITY_AREA = 2,
    // Material-based within primary feature
    CONVERT_GRANULARITY_MATERIAL_IN_PRIMARY = 3,
};

// Re-extract from source geometry before creating any rendering resources.
class PLATEAUGranularityConverter : public RefCounted {
    GDCLASS(PLATEAUGranularityConverter, RefCounted)

public:
    PLATEAUGranularityConverter();
    ~PLATEAUGranularityConverter();

    // Grid count for area granularity (creates NxN grid)
    void set_grid_count(int count);
    int get_grid_count() const;

    TypedArray<PLATEAUMeshData> convert(const Ref<PLATEAUCityModel> &model,
            const Ref<PLATEAUMeshExtractOptions> &options, int target_granularity) const;

protected:
    static void _bind_methods();

private:
    int grid_count_;

};

} // namespace godot

VARIANT_ENUM_CAST(godot::PLATEAUConvertGranularity);
