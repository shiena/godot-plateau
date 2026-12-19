#include "plateau_basemap.h"
#include "plateau_platform.h"
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/classes/dir_access.hpp>
#include <godot_cpp/classes/project_settings.hpp>
#include <godot_cpp/classes/os.hpp>
#include <climits>
#include <unordered_map>
#include <vector>

using namespace godot;

// ============================================================================
// PLATEAUTileCoordinate
// ============================================================================

PLATEAUTileCoordinate::PLATEAUTileCoordinate()
    : column_(-1), row_(-1), zoom_level_(-1) {
}

PLATEAUTileCoordinate::~PLATEAUTileCoordinate() {
}

void PLATEAUTileCoordinate::set_column(int column) {
    column_ = column;
}

int PLATEAUTileCoordinate::get_column() const {
    return column_;
}

void PLATEAUTileCoordinate::set_row(int row) {
    row_ = row;
}

int PLATEAUTileCoordinate::get_row() const {
    return row_;
}

void PLATEAUTileCoordinate::set_zoom_level(int level) {
    zoom_level_ = level;
}

int PLATEAUTileCoordinate::get_zoom_level() const {
    return zoom_level_;
}

Dictionary PLATEAUTileCoordinate::get_extent() const {
    Dictionary result;

    if (column_ < 0 || row_ < 0 || zoom_level_ < 0) {
        return result;
    }

#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(result);
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    TileCoordinate coord(column_, row_, zoom_level_);
    auto extent = TileProjection::unproject(coord);

    result["min_lat"] = extent.min.latitude;
    result["min_lon"] = extent.min.longitude;
    result["max_lat"] = extent.max.latitude;
    result["max_lon"] = extent.max.longitude;
#endif

    return result;
}

void PLATEAUTileCoordinate::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_column", "column"), &PLATEAUTileCoordinate::set_column);
    ClassDB::bind_method(D_METHOD("get_column"), &PLATEAUTileCoordinate::get_column);
    ADD_PROPERTY(PropertyInfo(Variant::INT, "column"), "set_column", "get_column");

    ClassDB::bind_method(D_METHOD("set_row", "row"), &PLATEAUTileCoordinate::set_row);
    ClassDB::bind_method(D_METHOD("get_row"), &PLATEAUTileCoordinate::get_row);
    ADD_PROPERTY(PropertyInfo(Variant::INT, "row"), "set_row", "get_row");

    ClassDB::bind_method(D_METHOD("set_zoom_level", "level"), &PLATEAUTileCoordinate::set_zoom_level);
    ClassDB::bind_method(D_METHOD("get_zoom_level"), &PLATEAUTileCoordinate::get_zoom_level);
    ADD_PROPERTY(PropertyInfo(Variant::INT, "zoom_level"), "set_zoom_level", "get_zoom_level");

    ClassDB::bind_method(D_METHOD("get_extent"), &PLATEAUTileCoordinate::get_extent);
}

// ============================================================================
// PLATEAUVectorTile
// ============================================================================

PLATEAUVectorTile::PLATEAUVectorTile()
    : success_(false) {
}

PLATEAUVectorTile::~PLATEAUVectorTile() {
}

void PLATEAUVectorTile::set_coordinate(const Ref<PLATEAUTileCoordinate> &coord) {
    coordinate_ = coord;
}

Ref<PLATEAUTileCoordinate> PLATEAUVectorTile::get_coordinate() const {
    return coordinate_;
}

void PLATEAUVectorTile::set_image_path(const String &path) {
    image_path_ = path;
}

String PLATEAUVectorTile::get_image_path() const {
    return image_path_;
}

void PLATEAUVectorTile::set_success(bool success) {
    success_ = success;
}

bool PLATEAUVectorTile::is_success() const {
    return success_;
}

Ref<Image> PLATEAUVectorTile::load_image() const {
    if (!success_ || image_path_.is_empty()) {
        return Ref<Image>();
    }

    // Return cached image if available
    if (cached_image_.is_valid()) {
        return cached_image_;
    }

    Ref<Image> image;
    image.instantiate();

    Error err = image->load(image_path_);
    if (err != OK) {
        UtilityFunctions::printerr("PLATEAUVectorTile: Failed to load image: ", image_path_);
        return Ref<Image>();
    }

    // Cache the loaded image for subsequent calls
    cached_image_ = image;
    return image;
}

void PLATEAUVectorTile::clear_image_cache() {
    cached_image_ = Ref<Image>();
}

Ref<ImageTexture> PLATEAUVectorTile::load_texture() const {
    Ref<Image> image = load_image();
    if (image.is_null()) {
        return Ref<ImageTexture>();
    }

    Ref<ImageTexture> texture = ImageTexture::create_from_image(image);
    return texture;
}

void PLATEAUVectorTile::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_coordinate", "coord"), &PLATEAUVectorTile::set_coordinate);
    ClassDB::bind_method(D_METHOD("get_coordinate"), &PLATEAUVectorTile::get_coordinate);

    ClassDB::bind_method(D_METHOD("set_image_path", "path"), &PLATEAUVectorTile::set_image_path);
    ClassDB::bind_method(D_METHOD("get_image_path"), &PLATEAUVectorTile::get_image_path);
    ADD_PROPERTY(PropertyInfo(Variant::STRING, "image_path"), "set_image_path", "get_image_path");

    ClassDB::bind_method(D_METHOD("set_success", "success"), &PLATEAUVectorTile::set_success);
    ClassDB::bind_method(D_METHOD("is_success"), &PLATEAUVectorTile::is_success);

    ClassDB::bind_method(D_METHOD("load_image"), &PLATEAUVectorTile::load_image);
    ClassDB::bind_method(D_METHOD("load_texture"), &PLATEAUVectorTile::load_texture);
    ClassDB::bind_method(D_METHOD("clear_image_cache"), &PLATEAUVectorTile::clear_image_cache);
}

// ============================================================================
// PLATEAUVectorTileDownloader
// ============================================================================

PLATEAUVectorTileDownloader::PLATEAUVectorTileDownloader()
    : zoom_level_(15),
      tile_source_(TILE_SOURCE_GSI_PHOTO)
#ifndef PLATEAU_MOBILE_PLATFORM
    , extent_(plateau::geometry::GeoCoordinate(0, 0, 0),
              plateau::geometry::GeoCoordinate(0, 0, 0))
#endif
{
#ifndef PLATEAU_MOBILE_PLATFORM
    url_template_ = String(VectorTileDownloader::getDefaultUrl().c_str());
#else
    url_template_ = "https://cyberjapandata.gsi.go.jp/xyz/seamlessphoto/{z}/{x}/{y}.jpg";
#endif
}

PLATEAUVectorTileDownloader::~PLATEAUVectorTileDownloader() {
}

void PLATEAUVectorTileDownloader::set_destination(const String &path) {
    destination_ = path;
#ifndef PLATEAU_MOBILE_PLATFORM
    invalidate_downloader();
#endif
}

String PLATEAUVectorTileDownloader::get_destination() const {
    return destination_;
}

void PLATEAUVectorTileDownloader::set_zoom_level(int level) {
    zoom_level_ = Math::clamp(level, 1, 18);
#ifndef PLATEAU_MOBILE_PLATFORM
    invalidate_downloader();
#endif
}

int PLATEAUVectorTileDownloader::get_zoom_level() const {
    return zoom_level_;
}

void PLATEAUVectorTileDownloader::set_tile_source(int source) {
    tile_source_ = source;
    update_url_from_source();
#ifndef PLATEAU_MOBILE_PLATFORM
    invalidate_downloader();
#endif
}

int PLATEAUVectorTileDownloader::get_tile_source() const {
    return tile_source_;
}

void PLATEAUVectorTileDownloader::update_url_from_source() {
    switch (tile_source_) {
        case TILE_SOURCE_GSI_PHOTO:
            url_template_ = "https://cyberjapandata.gsi.go.jp/xyz/seamlessphoto/{z}/{x}/{y}.jpg";
            break;
        case TILE_SOURCE_GSI_STD:
            url_template_ = "https://cyberjapandata.gsi.go.jp/xyz/std/{z}/{x}/{y}.png";
            break;
        case TILE_SOURCE_GSI_PALE:
            url_template_ = "https://cyberjapandata.gsi.go.jp/xyz/pale/{z}/{x}/{y}.png";
            break;
        case TILE_SOURCE_OSM:
            url_template_ = "https://tile.openstreetmap.org/{z}/{x}/{y}.png";
            break;
        case TILE_SOURCE_CUSTOM:
            // Keep current url_template_
            break;
        default:
            break;
    }
}

void PLATEAUVectorTileDownloader::set_url_template(const String &url) {
    url_template_ = url;
#ifndef PLATEAU_MOBILE_PLATFORM
    if (downloader_) {
        downloader_->setUrl(url.utf8().get_data());
    }
#endif
}

String PLATEAUVectorTileDownloader::get_url_template() const {
    return url_template_;
}

void PLATEAUVectorTileDownloader::set_extent(double min_lat, double min_lon, double max_lat, double max_lon) {
#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED();
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    extent_ = plateau::geometry::Extent(
        plateau::geometry::GeoCoordinate(min_lat, min_lon, -10000),
        plateau::geometry::GeoCoordinate(max_lat, max_lon, 10000)
    );
    invalidate_downloader();
#endif
}

void PLATEAUVectorTileDownloader::set_extent_from_center(double center_lat, double center_lon, double radius_deg) {
    set_extent(
        center_lat - radius_deg,
        center_lon - radius_deg,
        center_lat + radius_deg,
        center_lon + radius_deg
    );
}

Dictionary PLATEAUVectorTileDownloader::get_extent() const {
    Dictionary result;

#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(result);
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    result["min_lat"] = extent_.min.latitude;
    result["min_lon"] = extent_.min.longitude;
    result["max_lat"] = extent_.max.latitude;
    result["max_lon"] = extent_.max.longitude;
#endif

    return result;
}

int PLATEAUVectorTileDownloader::get_tile_count() const {
#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(0);
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    const_cast<PLATEAUVectorTileDownloader*>(this)->ensure_downloader();
    if (!downloader_) {
        return 0;
    }
    return downloader_->getTileCount();
#endif
}

Ref<PLATEAUTileCoordinate> PLATEAUVectorTileDownloader::get_tile_coordinate(int index) const {
#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(Ref<PLATEAUTileCoordinate>());
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    const_cast<PLATEAUVectorTileDownloader*>(this)->ensure_downloader();
    if (!downloader_ || index < 0 || index >= downloader_->getTileCount()) {
        return Ref<PLATEAUTileCoordinate>();
    }

    TileCoordinate coord = downloader_->getTile(index);

    Ref<PLATEAUTileCoordinate> result;
    result.instantiate();
    result->set_column(coord.column);
    result->set_row(coord.row);
    result->set_zoom_level(coord.zoom_level);

    return result;
#endif
}

Ref<PLATEAUVectorTile> PLATEAUVectorTileDownloader::download(int index) {
    Ref<PLATEAUVectorTile> result;
    result.instantiate();

#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(result);
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    ensure_downloader();

    ERR_FAIL_COND_V_MSG(!downloader_ || index < 0 || index >= downloader_->getTileCount(), result,
        "PLATEAUVectorTileDownloader: Invalid index: " + String::num_int64(index));

    try {
        VectorTile tile;
        bool success = downloader_->download(index, tile);

        Ref<PLATEAUTileCoordinate> coord;
        coord.instantiate();
        coord->set_column(tile.coordinate.column);
        coord->set_row(tile.coordinate.row);
        coord->set_zoom_level(tile.coordinate.zoom_level);

        result->set_coordinate(coord);
        result->set_image_path(String::utf8(tile.image_path.c_str()));
        result->set_success(success && tile.result == HttpResult::Success);

        if (result->is_success()) {
            UtilityFunctions::print("PLATEAUVectorTileDownloader: Downloaded tile ",
                                   coord->get_column(), "/", coord->get_row());
        }

    } catch (const std::exception &e) {
        UtilityFunctions::printerr("PLATEAUVectorTileDownloader exception: ", String(e.what()));
    }
#endif

    return result;
}

String PLATEAUVectorTileDownloader::get_tile_url(const Ref<PLATEAUTileCoordinate> &coord) const {
    if (coord.is_null()) {
        return "";
    }

    String url = url_template_;
    url = url.replace("{z}", String::num_int64(coord->get_zoom_level()));
    url = url.replace("{x}", String::num_int64(coord->get_column()));
    url = url.replace("{y}", String::num_int64(coord->get_row()));
    return url;
}

String PLATEAUVectorTileDownloader::get_tile_file_path(const Ref<PLATEAUTileCoordinate> &coord) const {
    if (coord.is_null() || destination_.is_empty()) {
        return "";
    }

    // Convert Godot path to absolute filesystem path
    String abs_dest = destination_;
    if (destination_.begins_with("user://") || destination_.begins_with("res://")) {
        abs_dest = ProjectSettings::get_singleton()->globalize_path(destination_);
    }

    // Get file extension from URL
    String ext = ".png";
    if (url_template_.ends_with(".jpg") || url_template_.ends_with(".jpeg")) {
        ext = ".jpg";
    }

    // Build path: destination/zoom/column/row.ext
    String path = abs_dest + "/" + String::num_int64(coord->get_zoom_level())
                  + "/" + String::num_int64(coord->get_column())
                  + "/" + String::num_int64(coord->get_row()) + ext;
    return path;
}

Ref<PLATEAUVectorTile> PLATEAUVectorTileDownloader::download_tile(const Ref<PLATEAUTileCoordinate> &coord) {
    Ref<PLATEAUVectorTile> result;
    result.instantiate();

    if (coord.is_null()) {
        UtilityFunctions::printerr("PLATEAUVectorTileDownloader: Invalid coordinate");
        return result;
    }

    // NOTE: libplateau's HTTP client (cpp-httplib with OpenSSL) crashes on Windows.
    // Use get_tile_url() and get_tile_file_path() with Godot's HTTPRequest instead.
    // See basemap_sample.gd for GDScript-based download implementation.

    result->set_coordinate(coord);
    result->set_image_path("");
    result->set_success(false);

    UtilityFunctions::printerr("PLATEAUVectorTileDownloader::download_tile - C++ HTTP disabled. Use GDScript HTTPRequest instead.");
    UtilityFunctions::print("  URL: ", get_tile_url(coord));
    UtilityFunctions::print("  File: ", get_tile_file_path(coord));

    return result;
}

TypedArray<PLATEAUVectorTile> PLATEAUVectorTileDownloader::download_all() {
    TypedArray<PLATEAUVectorTile> result;

#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(result);
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    ensure_downloader();
    ERR_FAIL_COND_V_MSG(!downloader_, result, "PLATEAUVectorTileDownloader: Downloader not initialized.");

    try {
        VectorTiles tiles = downloader_->downloadAll();

        int success_count = 0;
        for (auto &tile : tiles.tiles()) {
            Ref<PLATEAUVectorTile> gd_tile;
            gd_tile.instantiate();

            Ref<PLATEAUTileCoordinate> coord;
            coord.instantiate();
            coord->set_column(tile.coordinate.column);
            coord->set_row(tile.coordinate.row);
            coord->set_zoom_level(tile.coordinate.zoom_level);

            gd_tile->set_coordinate(coord);
            gd_tile->set_image_path(String::utf8(tile.image_path.c_str()));
            gd_tile->set_success(tile.result == HttpResult::Success);

            if (gd_tile->is_success()) {
                success_count++;
            }

            result.push_back(gd_tile);
        }

        UtilityFunctions::print("PLATEAUVectorTileDownloader: Downloaded ", success_count,
                               "/", result.size(), " tiles");

    } catch (const std::exception &e) {
        UtilityFunctions::printerr("PLATEAUVectorTileDownloader exception: ", String(e.what()));
    }
#endif

    return result;
}

namespace {

struct TileImage {
    Ref<PLATEAUVectorTile> tile;
    Vector2i position;
    Ref<Image> image;

    static void load(void *data, uint32_t index) {
        auto &item = static_cast<TileImage *>(data)[index];
        item.image = item.tile->load_image();
    }
};

void load_tile_images(std::vector<TileImage> &images) {
    auto *pool = WorkerThreadPool::get_singleton();
    if (images.size() > 1 && pool) {
        auto group = pool->add_native_group_task(TileImage::load, images.data(),
                static_cast<int>(images.size()), -1, false, "PLATEAU map images");
        if (group != WorkerThreadPool::INVALID_TASK_ID) {
            pool->wait_for_group_task_completion(group);
            return;
        }
    }
    for (auto &item : images) {
        item.image = item.tile->load_image();
    }
}

} // namespace

Ref<ImageTexture> PLATEAUVectorTileDownloader::create_combined_texture(const TypedArray<PLATEAUVectorTile> &tiles) {
    int min_col = INT_MAX, max_col = INT_MIN;
    int min_row = INT_MAX, max_row = INT_MIN;
    std::vector<TileImage> images;
    std::unordered_map<PLATEAUVectorTile *, size_t> indices;
    std::vector<size_t> order;

    // Read the Godot array and coordinates on the caller thread. Missing
    // downloads still contribute to the bounds of the gray background.
    for (int i = 0; i < tiles.size(); ++i) {
        Ref<PLATEAUVectorTile> tile = tiles[i];
        if (tile.is_null()) continue;
        auto coord = tile->get_coordinate();
        if (coord.is_null()) continue;
        Vector2i pos(coord->get_column(), coord->get_row());
        min_col = Math::min(min_col, pos.x);
        max_col = Math::max(max_col, pos.x);
        min_row = Math::min(min_row, pos.y);
        max_row = Math::max(max_row, pos.y);
        if (!tile->is_success()) continue;

        // Repeated references share a mutable image cache. Load once but
        // preserve every placement, including overlaps, in the input order.
        auto entry = indices.emplace(tile.ptr(), images.size());
        if (entry.second) {
            images.push_back({tile, pos, Ref<Image>()});
        }
        order.push_back(entry.first->second);
    }
    if (min_col > max_col || min_row > max_row) return {};

    load_tile_images(images);
    Vector2i size(256, 256);
    Image::Format format = Image::FORMAT_RGBA8;
    for (const auto &item : images) {
        if (item.image.is_valid()) {
            size = item.image->get_size();
            format = item.image->get_format();
            break;
        }
    }

    const int64_t width = (int64_t(max_col) - min_col + 1) * size.x;
    const int64_t height = (int64_t(max_row) - min_row + 1) * size.y;
    if (width > Image::MAX_WIDTH || height > Image::MAX_HEIGHT) return {};
    auto combined = Image::create_empty(static_cast<int>(width), static_cast<int>(height), false, format);
    if (combined.is_null() || combined->is_empty()) return {};
    combined->fill(Color(0.5, 0.5, 0.5, 1.0));

    // Convert private copies and blit only after all loads have completed.
    for (size_t index : order) {
        auto &item = images[index];
        if (item.image.is_null()) continue;
        if (item.image->get_format() != format) {
            item.image = item.image->duplicate();
            item.image->convert(format);
        }
        const auto offset = (item.position - Vector2i(min_col, min_row)) * size;
        combined->blit_rect(item.image, Rect2i(Vector2i(), size), offset);
    }
    return ImageTexture::create_from_image(combined);
}

String PLATEAUVectorTileDownloader::get_tile_path(int index) const {
#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(String());
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    const_cast<PLATEAUVectorTileDownloader*>(this)->ensure_downloader();
    if (!downloader_ || index < 0 || index >= downloader_->getTileCount()) {
        return String();
    }

    auto path = downloader_->calcDestinationPath(index);
    return String(path.u8string().c_str());
#endif
}

String PLATEAUVectorTileDownloader::get_default_url() {
#ifdef PLATEAU_MOBILE_PLATFORM
    return "https://cyberjapandata.gsi.go.jp/xyz/seamlessphoto/{z}/{x}/{y}.jpg";
#else
    return String(VectorTileDownloader::getDefaultUrl().c_str());
#endif
}

Ref<PLATEAUTileCoordinate> PLATEAUVectorTileDownloader::project(double latitude, double longitude, int zoom_level) {
#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(Ref<PLATEAUTileCoordinate>());
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    plateau::geometry::GeoCoordinate geo(latitude, longitude, 0);
    TileCoordinate coord = TileProjection::project(geo, zoom_level);

    Ref<PLATEAUTileCoordinate> result;
    result.instantiate();
    result->set_column(coord.column);
    result->set_row(coord.row);
    result->set_zoom_level(coord.zoom_level);

    return result;
#endif
}

Dictionary PLATEAUVectorTileDownloader::unproject(const Ref<PLATEAUTileCoordinate> &coord) {
    Dictionary result;

    if (coord.is_null()) {
        return result;
    }

#ifdef PLATEAU_MOBILE_PLATFORM
    PLATEAU_MOBILE_UNSUPPORTED_V(result);
#endif

#ifndef PLATEAU_MOBILE_PLATFORM
    TileCoordinate native_coord(coord->get_column(), coord->get_row(), coord->get_zoom_level());
    auto extent = TileProjection::unproject(native_coord);

    result["min_lat"] = extent.min.latitude;
    result["min_lon"] = extent.min.longitude;
    result["max_lat"] = extent.max.latitude;
    result["max_lon"] = extent.max.longitude;
#endif

    return result;
}

#ifndef PLATEAU_MOBILE_PLATFORM
void PLATEAUVectorTileDownloader::ensure_downloader() {
    if (downloader_) {
        return;
    }

    ERR_FAIL_COND_MSG(destination_.is_empty(), "PLATEAUVectorTileDownloader: destination is empty.");

    try {
        // Convert Godot path to absolute filesystem path
        String abs_dest = destination_;
        if (destination_.begins_with("user://") || destination_.begins_with("res://")) {
            abs_dest = ProjectSettings::get_singleton()->globalize_path(destination_);
        }

        // Ensure directory exists
        Ref<DirAccess> dir = DirAccess::open("user://");
        if (dir.is_valid()) {
            if (destination_.begins_with("user://")) {
                String relative_path = destination_.substr(7); // Remove "user://"
                dir->make_dir_recursive(relative_path);
            }
        }

        std::string dest = abs_dest.utf8().get_data();
        UtilityFunctions::print("PLATEAUVectorTileDownloader: Using path: ", abs_dest);

        downloader_ = std::make_unique<VectorTileDownloader>(dest, extent_, zoom_level_);

        if (!url_template_.is_empty()) {
            downloader_->setUrl(url_template_.utf8().get_data());
        }

    } catch (const std::exception &e) {
        UtilityFunctions::printerr("PLATEAUVectorTileDownloader: Failed to create downloader: ", String(e.what()));
    }
}

void PLATEAUVectorTileDownloader::invalidate_downloader() {
    downloader_.reset();
}
#endif

void PLATEAUVectorTileDownloader::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_destination", "path"), &PLATEAUVectorTileDownloader::set_destination);
    ClassDB::bind_method(D_METHOD("get_destination"), &PLATEAUVectorTileDownloader::get_destination);
    ADD_PROPERTY(PropertyInfo(Variant::STRING, "destination"), "set_destination", "get_destination");

    ClassDB::bind_method(D_METHOD("set_zoom_level", "level"), &PLATEAUVectorTileDownloader::set_zoom_level);
    ClassDB::bind_method(D_METHOD("get_zoom_level"), &PLATEAUVectorTileDownloader::get_zoom_level);
    ADD_PROPERTY(PropertyInfo(Variant::INT, "zoom_level"), "set_zoom_level", "get_zoom_level");

    ClassDB::bind_method(D_METHOD("set_tile_source", "source"), &PLATEAUVectorTileDownloader::set_tile_source);
    ClassDB::bind_method(D_METHOD("get_tile_source"), &PLATEAUVectorTileDownloader::get_tile_source);
    ADD_PROPERTY(PropertyInfo(Variant::INT, "tile_source"), "set_tile_source", "get_tile_source");

    ClassDB::bind_method(D_METHOD("set_url_template", "url"), &PLATEAUVectorTileDownloader::set_url_template);
    ClassDB::bind_method(D_METHOD("get_url_template"), &PLATEAUVectorTileDownloader::get_url_template);
    ADD_PROPERTY(PropertyInfo(Variant::STRING, "url_template"), "set_url_template", "get_url_template");

    ClassDB::bind_method(D_METHOD("set_extent", "min_lat", "min_lon", "max_lat", "max_lon"),
                         &PLATEAUVectorTileDownloader::set_extent);
    ClassDB::bind_method(D_METHOD("set_extent_from_center", "center_lat", "center_lon", "radius_deg"),
                         &PLATEAUVectorTileDownloader::set_extent_from_center);
    ClassDB::bind_method(D_METHOD("get_extent"), &PLATEAUVectorTileDownloader::get_extent);

    ClassDB::bind_method(D_METHOD("get_tile_count"), &PLATEAUVectorTileDownloader::get_tile_count);
    ClassDB::bind_method(D_METHOD("get_tile_coordinate", "index"), &PLATEAUVectorTileDownloader::get_tile_coordinate);
    ClassDB::bind_method(D_METHOD("download", "index"), &PLATEAUVectorTileDownloader::download);
    ClassDB::bind_method(D_METHOD("download_tile", "coord"), &PLATEAUVectorTileDownloader::download_tile);
    ClassDB::bind_method(D_METHOD("get_tile_url", "coord"), &PLATEAUVectorTileDownloader::get_tile_url);
    ClassDB::bind_method(D_METHOD("get_tile_file_path", "coord"), &PLATEAUVectorTileDownloader::get_tile_file_path);
    ClassDB::bind_method(D_METHOD("download_all"), &PLATEAUVectorTileDownloader::download_all);
    ClassDB::bind_method(D_METHOD("create_combined_texture", "tiles"),
                         &PLATEAUVectorTileDownloader::create_combined_texture);
    ClassDB::bind_method(D_METHOD("get_tile_path", "index"), &PLATEAUVectorTileDownloader::get_tile_path);

    ClassDB::bind_static_method("PLATEAUVectorTileDownloader", D_METHOD("get_default_url"),
                                &PLATEAUVectorTileDownloader::get_default_url);
    ClassDB::bind_static_method("PLATEAUVectorTileDownloader",
                                D_METHOD("project", "latitude", "longitude", "zoom_level"),
                                &PLATEAUVectorTileDownloader::project);
    ClassDB::bind_static_method("PLATEAUVectorTileDownloader", D_METHOD("unproject", "coord"),
                                &PLATEAUVectorTileDownloader::unproject);

    // Tile source enum constants
    BIND_ENUM_CONSTANT(TILE_SOURCE_GSI_PHOTO);
    BIND_ENUM_CONSTANT(TILE_SOURCE_GSI_STD);
    BIND_ENUM_CONSTANT(TILE_SOURCE_GSI_PALE);
    BIND_ENUM_CONSTANT(TILE_SOURCE_OSM);
    BIND_ENUM_CONSTANT(TILE_SOURCE_CUSTOM);
}
