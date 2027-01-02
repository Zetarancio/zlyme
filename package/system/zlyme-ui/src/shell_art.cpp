#include "shell_art.h"

#include <RmlUi/Core/Element.h>
#include <RmlUi/Core/Property.h>

#ifdef ZLYME_UI_HAS_SDL_IMAGE
#include <SDL3_image/SDL_image.h>
#endif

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

bool jpeg_size(const std::string& path, int& w, int& h) {
    const int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0)
        return false;
    unsigned char mag[2];
    if (read(fd, mag, sizeof mag) != sizeof mag || mag[0] != 0xff || mag[1] != 0xd8) {
        close(fd);
        return false;
    }
    for (;;) {
        unsigned char marker[2];
        if (read(fd, marker, sizeof marker) != sizeof marker || marker[0] != 0xff) {
            close(fd);
            return false;
        }
        while (marker[1] == 0xff) {
            if (read(fd, marker + 1, 1) != 1) {
                close(fd);
                return false;
            }
        }
        const unsigned char kind = marker[1];
        if (kind == 0xd9 || kind == 0xda) {
            close(fd);
            return false;
        }
        if (kind == 0x01 || (kind >= 0xd0 && kind <= 0xd8))
            continue;
        unsigned char lenb[2];
        if (read(fd, lenb, sizeof lenb) != sizeof lenb) {
            close(fd);
            return false;
        }
        const int seglen = (lenb[0] << 8) | lenb[1];
        if (seglen < 2) {
            close(fd);
            return false;
        }
        const bool sof = (kind >= 0xc0 && kind <= 0xc3) || (kind >= 0xc5 && kind <= 0xc7) ||
                         (kind >= 0xc9 && kind <= 0xcb) || (kind >= 0xcd && kind <= 0xcf);
        if (sof) {
            unsigned char frame[5];
            if (seglen < 7 || read(fd, frame, sizeof frame) != sizeof frame) {
                close(fd);
                return false;
            }
            const int height = (frame[1] << 8) | frame[2];
            const int width = (frame[3] << 8) | frame[4];
            close(fd);
            if (width <= 0 || height <= 0 || width > 4096 || height > 4096)
                return false;
            w = width;
            h = height;
            return true;
        }
        if (lseek(fd, seglen - 2, SEEK_CUR) < 0) {
            close(fd);
            return false;
        }
    }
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
    return png_size(path, w, h) || bmp_size(path, w, h) || jpeg_size(path, w, h);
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
    int pane_w, pane_h, pane_x, pane_y, width = 0, height = 0;
    auto hide_unfitted = [&]() {
        art->SetClass("hidden", true);
        art->SetProperty("width", "0px");
        art->SetProperty("height", "0px");
    };
    // Previous fits and a failed hide write inline sizes. Read the pane
    // from the stylesheet after those properties are cleared.
    for (const char* property : {"left", "top", "width", "height"})
        art->RemoveProperty(property);
    if (!style_px(*art, "width", pane_w) || !style_px(*art, "height", pane_h) ||
        !style_px(*art, "left", pane_x) || !style_px(*art, "top", pane_y) ||
        !pane_w || !pane_h) {
        hide_unfitted();
        return;
    }
    {
        Rml::Vector2f intrinsic;
        float ratio = 0.f;
        if (art->GetIntrinsicDimensions(intrinsic, ratio) &&
            intrinsic.x >= 1.f && intrinsic.y >= 1.f &&
            intrinsic.x <= 4096.f && intrinsic.y <= 4096.f) {
            width = static_cast<int>(intrinsic.x + 0.5f);
            height = static_cast<int>(intrinsic.y + 0.5f);
        }
    }
    if (width <= 0 || height <= 0) {
        if (!image_size(path, width, height)) {
#ifdef ZLYME_UI_HAS_SDL_IMAGE
            // Header parsers already rejected PNG, BMP and JPEG. Decode only
            // when those formats are absent, and refuse a file larger than
            // 32 MiB before the synchronous load.
            const int fd = open(path.c_str(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
            if (fd < 0) {
                hide_unfitted();
                return;
            }
            const off_t bytes = lseek(fd, 0, SEEK_END);
            close(fd);
            if (bytes < 0 || bytes > 32 * 1024 * 1024) {
                hide_unfitted();
                return;
            }
            SDL_Surface* surface = IMG_Load(path.c_str());
            if (surface == nullptr || surface->w <= 0 || surface->h <= 0 ||
                surface->w > 4096 || surface->h > 4096) {
                if (surface != nullptr)
                    SDL_DestroySurface(surface);
                hide_unfitted();
                return;
            }
            width = surface->w;
            height = surface->h;
            SDL_DestroySurface(surface);
#else
            hide_unfitted();
            return;
#endif
        }
    }
    for (const char* property : {"left", "top", "width", "height"})
        art->RemoveProperty(property);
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
