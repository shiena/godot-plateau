#include "plateau_granularity_converter.h"
#include "plateau_platform.h"

using namespace godot;

PLATEAUGranularityConverter::PLATEAUGranularityConverter()
    : grid_count_(1) {
}

PLATEAUGranularityConverter::~PLATEAUGranularityConverter() {
}

void PLATEAUGranularityConverter::set_grid_count(int count) {
    grid_count_ = CLAMP(count, 1, 100);
}

int PLATEAUGranularityConverter::get_grid_count() const {
    return grid_count_;
}

TypedArray<PLATEAUMeshData> PLATEAUGranularityConverter::convert(
        const Ref<PLATEAUCityModel> &model, const Ref<PLATEAUMeshExtractOptions> &options,
        int target_granularity) const {
    TypedArray<PLATEAUMeshData> empty;
#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(empty);
#endif
    ERR_FAIL_COND_V(model.is_null() || options.is_null(), empty);
    ERR_FAIL_COND_V(target_granularity < CONVERT_GRANULARITY_ATOMIC ||
            target_granularity > CONVERT_GRANULARITY_MATERIAL_IN_PRIMARY, empty);
    auto native = options->get_native();
    const bool by_material = target_granularity == CONVERT_GRANULARITY_MATERIAL_IN_PRIMARY;
    native.mesh_granularity = by_material ? plateau::polygonMesh::MeshGranularity::PerPrimaryFeatureObject
                                         : static_cast<plateau::polygonMesh::MeshGranularity>(target_granularity);
    native.grid_count_of_side = grid_count_;
    return model->extract_native(native, by_material);
}

void PLATEAUGranularityConverter::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_grid_count", "count"), &PLATEAUGranularityConverter::set_grid_count);
    ClassDB::bind_method(D_METHOD("get_grid_count"), &PLATEAUGranularityConverter::get_grid_count);
    ADD_PROPERTY(PropertyInfo(Variant::INT, "grid_count"), "set_grid_count", "get_grid_count");

    ClassDB::bind_method(D_METHOD("convert", "model", "options", "target_granularity"),
                         &PLATEAUGranularityConverter::convert);

    // Granularity enum
    BIND_ENUM_CONSTANT(CONVERT_GRANULARITY_ATOMIC);
    BIND_ENUM_CONSTANT(CONVERT_GRANULARITY_PRIMARY);
    BIND_ENUM_CONSTANT(CONVERT_GRANULARITY_AREA);
    BIND_ENUM_CONSTANT(CONVERT_GRANULARITY_MATERIAL_IN_PRIMARY);
}
