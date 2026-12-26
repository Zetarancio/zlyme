#include "shell_art.h"

#include <RmlUi/Core/Element.h>
#include <RmlUi/Core/Property.h>

#include <cstdint>
#include <climits>
#include <fcntl.h>
#include <unistd.h>

namespace zlyme {
namespace {

bool png_size(const std::string& path, int& w, int& h) {
    unsigned char hdr[24];
    const int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0)
        return false;
    const auto n = read(fd, hdr, sizeof hdr);
    close(fd);
    if (n != sizeof hdr || hdr[0] != 0x89 || hdr[1] != 'P' || hdr[2] != 'N' || hdr[3] != 'G')
        return false;
    const auto u32 = [](const unsigned char* b) {
        return (std::uint32_t(b[0]) << 24) | (std::uint32_t(b[1]) << 16) |
               (std::uint32_t(b[2]) << 8) | b[3];
    };
    const auto width = u32(hdr + 16), height = u32(hdr + 20);
    if (!width || !height || width > 4096 || height > 4096)
        return false;
    w = static_cast<int>(width);
    h = static_cast<int>(height);
    return true;
}

bool bmp_size(const std::string& path, int& w, int& h) {
    unsigned char hdr[26];
    const int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0)
        return false;
    const auto n = read(fd, hdr, sizeof hdr);
    close(fd);
    if (n != sizeof hdr || hdr[0] != 'B' || hdr[1] != 'M')
        return false;
    const auto i32 = [](const unsigned char* b) {
        return static_cast<std::int32_t>(std::uint32_t(b[0]) | (std::uint32_t(b[1]) << 8) |
                                         (std::uint32_t(b[2]) << 16) | (std::uint32_t(b[3]) << 24));
    };
    const int width = i32(hdr + 18);
    const std::int32_t signed_height = i32(hdr + 22);
    if (width <= 0 || width > 4096)
        return false;
    if (signed_height == 0 || signed_height == INT32_MIN)
        return false;
    const int height = signed_height < 0 ? -signed_height : signed_height;
    if (height <= 0 || height > 4096)
        return false;
    w = width;
    h = height;
    return true;
}

} // namespace

bool image_size(const std::string& path, int& w, int& h) {
    return png_size(path, w, h) || bmp_size(path, w, h);
}

namespace {

bool style_px(Rml::Element& element, const char* name, int& out) {
    const auto* property = element.GetProperty(name);
    if (!property)
        return false;
    const float number = property->GetNumericValue().number;
    if (!(number >= 0.f && number <= 4096.f))
        return false;
    out = static_cast<int>(number + 0.5f);
    return true;
}

} // namespace

#ifdef ZLYME_UI_HOST_TEST
bool host_image_size(const std::string& path, int& w, int& h) {
    return image_size(path, w, h);
}
#endif

void fit_game_art(Rml::Element* art, const std::string& path) {
    if (!art)
        return;
    for (const char* property : {"left", "top", "width", "height"})
        art->RemoveProperty(property);
    int pane_w, pane_h, pane_x, pane_y, width, height;
    if (!style_px(*art, "width", pane_w) || !style_px(*art, "height", pane_h) ||
        !style_px(*art, "left", pane_x) || !style_px(*art, "top", pane_y) ||
        !pane_w || !pane_h || !image_size(path, width, height))
        return;
    int draw_w = pane_w;
    int draw_h = height * pane_w / width;
    if (draw_h > pane_h) {
        draw_h = pane_h;
        draw_w = width * pane_h / height;
    }
    art->SetProperty("width", std::to_string(draw_w) + "px");
    art->SetProperty("height", std::to_string(draw_h) + "px");
    art->SetProperty("left", std::to_string(pane_x + (pane_w - draw_w) / 2) + "px");
    art->SetProperty("top", std::to_string(pane_y + (pane_h - draw_h) / 2) + "px");
}

} // namespace zlyme
