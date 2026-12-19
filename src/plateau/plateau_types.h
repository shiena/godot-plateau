#pragma once

#include "plateau_platform.h"

#include <plateau/polygon_mesh/model.h>
#include <plateau/polygon_mesh/mesh.h>

namespace godot {

// Shared mesh code also compiles on mobile, where some operations are disabled at runtime.
using PlateauModel = plateau::polygonMesh::Model;
using PlateauNode = plateau::polygonMesh::Node;
using PlateauMesh = plateau::polygonMesh::Mesh;

} // namespace godot
